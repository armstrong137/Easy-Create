#version 460 core
precision highp float;
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTile;
uniform vec4 uLeft;
uniform vec4 uRear;
uniform vec4 uRight;
uniform vec2 uLeftRadii;
uniform vec2 uRearRadii;
uniform vec2 uRightRadii;
uniform vec3 uAngles;
uniform vec3 uFold;
uniform float uTips;
uniform float uAge;
uniform float uWoodHeight;
uniform sampler2D uSource;
uniform sampler2D uAtlas;
uniform sampler2D uWood;
out vec4 fragColor;

// 网格局部坐标等于母稿 UV。图集三行，逐行保存活动叶、后景、前景和补绘。
vec4 sampleTile(vec2 p, float col, float row) {
  vec2 uv = clamp(p, vec2(0.5), vec2(uTile - 0.5)) / uTile;
  return texture(uAtlas, (uv + vec2(col, row)) / vec2(4.0, 3.0));
}

bool containsPoint(vec2 p) {
  return min(p.x,p.y) >= 0.0 && max(p.x,p.y) < uTile;
}

vec4 canopy(vec2 p) {
  vec4 rest = texture(uSource, p / uSize);
  vec4 slot = uLeft;
  vec2 radii = uLeftRadii;
  float angle = uAngles.x;
  float row = 0.0;
  if (containsPoint(p-uRear.xy)) {
    slot=uRear; radii=uRearRadii; angle=uAngles.y; row=1.0;
  } else if (containsPoint(p-uRight.xy)) {
    slot=uRight; radii=uRightRadii; angle=uAngles.z; row=2.0;
  }
  vec2 local = p-slot.xy;
  float fold = row < 0.5 ? uFold.x : (row < 1.5 ? uFold.y : uFold.z);
  if ((angle == 0.0 && fold == 0.0) || !containsPoint(local)) {
    return rest;
  }
  vec2 d = p-slot.zw;
  float theta = angle * smoothstep(radii.x, radii.y, length(d));
  vec2 back = cos(theta)*d + sin(theta)*vec2(d.y,-d.x);
  // 反算展叶前的纹素，沿枝轴和横向使用不同的伸展速度。
  vec2 axis = row < 0.5 ? vec2(-0.8,-0.6) : (row < 1.5 ? vec2(0.0,-1.0) : vec2(0.8,-0.6));
  vec2 along = dot(back,axis)*axis;
  back += along*(fold/(1.0-fold)) + (back-along)*(0.6*fold/(1.0-0.6*fold));
  vec2 at = back + slot.zw-slot.xy;
  vec4 activeLeaf = containsPoint(at) ? sampleTile(at,0.0,row) : vec4(0.0);
  // 活动叶移出和移入范围以外保留母稿采样，避免整块方形区域变软。
  if (activeLeaf.a == 0.0 && sampleTile(local,0.0,row).a == 0.0) {
    return rest;
  }
  vec4 fixedBack = sampleTile(local,1.0,row);
  vec4 front = sampleTile(local,2.0,row);
  vec4 moved = activeLeaf + fixedBack*(1.0-activeLeaf.a);
  moved = front + moved*(1.0-front.a);
  // 预乘补绘放在后方，最终只贡献缺失的覆盖量。原始透空不填充。
  float deficit = max(rest.a-moved.a,0.0) * smoothstep(7.0/255.0,8.0/255.0,rest.a);
  // 外梢补绘只到当前生长轮廓，近枝颈和固定木枝仍保留完整遮挡。
  float reach = dot(d,axis);
  float base = row < 0.5 ? 104.0 : (row < 1.5 ? 87.0 : 95.0);
  if (uTips > 0.0 && fold > 0.0 && reach > base) {
    float shift = fold * 72.0 * smoothstep(base,base+64.0,reach);
    // 只在近端透空时让补绘退让，不把远处叶隙投到枝干内部。
    float cover = texture(uSource,(p + axis*min(shift,2.0))/uSize).a;
    for (int i=1;i<=5;i++) {
      vec2 probe = p + axis*(shift*float(i)*0.2);
      cover = max(cover,texture(uSource,probe/uSize).a);
    }
    deficit *= mix(1.0,cover,smoothstep(0.0,2.0,shift));
  }
  // 运动不足半个纹素时逐步引入分层采样，避免静止边界突然改换插值核。
  return mix(rest, moved + deficit*sampleTile(local,3.0,row),
                  smoothstep(0.0,0.5,length(back-d)));
}

void main() {
  vec2 p=FlutterFragCoord().xy;
  vec4 leaf=canopy(p);
  if (uAge>=0.91 || p.y>=900.0) {
    fragColor=leaf;
    return;
  }
  // 木枝与叶簇共用同一网格。按各枝梢距分叉的距离错开展叶。
  float start=min(0.728+distance(p,vec2(514,236))*0.00030,
                  0.750+distance(p,vec2(226,683))*0.00029);
  start=min(start,0.765+distance(p,vec2(851,685))*0.00029);
  start=min(start,0.778+distance(p,vec2(470,465))*0.00034);
  start=min(start,0.788+distance(p,vec2(713,430))*0.00030);
  // 侧梢先发叶，避免分叉之间长时间只露出密集细枝。
  start=min(start,0.737+distance(p,vec2(176,492))*0.00038);
  start=min(start,0.744+distance(p,vec2(754,331))*0.00037);
  start=min(start,0.756+distance(p,vec2(955,772))*0.00041);
  start=min(start,0.752+distance(p,vec2(126,769))*0.00036);
  start=min(start,0.884);
  vec4 wood=texture(uWood,p/vec2(uSize.x,uWoodHeight));
  // 按原稿位置分开展叶时刻。叶缘和叶心共用空间时序，避免半透明描边。
  float side=smoothstep(90.0,220.0,abs(p.x-520.0));
  float center=start+0.006+side*(start-0.796)*0.16;
  float span=mix(0.006,0.003,side);
  float opened=smoothstep(center-span,center+span,uAge);
  float seam=smoothstep(830.0+45.0*side,900.0,p.y);
  // 从下方枝颈向两侧和冠顶展开，叶片随所在枝段显露。
  float reach=smoothstep(78.0,510.0,abs(p.x-520.0));
  float front=smoothstep(290.0,690.0,p.y);
  float tip=0.704+reach*(0.064-0.048*front);
  float grown=smoothstep(tip-0.006,tip+0.006,uAge);
  fragColor=mix(wood,leaf,max(opened,seam))*max(grown,seam);
}
