# V49 木纹与框尾原像素复核

执行 flutter test --no-pub -r expanded tools/tree_scene/fidelity_wide_rest_test.dart。查看 [430 宽三倍密度四牌实绘](wood-review.png)，左列关闭补绘，右列开启。三行按母稿 (544,665)、(540,1130)、(353,1200) 截取 320×240 设备像素。主干右列暗纹和苔藓处有颗粒，根颈右侧金色枝端两列都突兀，不能靠修改高清页解决。该处母稿不透明，下一步分离框尾、独立托枝和树层核查遮挡。

以下按相同中心比较裸树 master 和 source-detail 的绿色通道。每处 6×6 格，每格边长为母稿 8 像素乘实际投影倍率后四舍五入，取母稿当前与右邻 alpha 至少 248 的像素。各格有效率均至少 95%。列为平均有符号差、最大格均值绝对偏移、平均绝对差、补绘前后横向相邻像素平均绝对差。无量纲，按 8 位通道计。主干暗移约 1 级，局部纹理变化明显大于整体明暗变化。导出器 readingTrunkDetail 用九点亮度残差叠加到母稿，限幅 ±16，应核查供体细纹方向和颗粒，避免整树调色。

~~~
const {PNG}=require('pngjs'),fs=require('fs'),p='../../build/qa/wide-rest/';
for(const [key,{matrix:m,size:[w,h]}] of Object.entries(require(p+'report.json'))){
if(!key.endsWith('3x-near'))continue;
const [a,b]=['master','source-detail'].map(id=>PNG.sync.read(fs.readFileSync(p+key+'-'+id+'.png')).data);
for(const [cx,cy] of [[544,665],[540,1130],[353,1200]]){
const x0=Math.round(cx*m[0]+m[12]),y0=Math.round(cy*m[5]+m[13]),r=Math.round(8*m[0]);let means=[],diff=0,g=0,j=0;
for(let v=-3;v<3;v++)for(let u=-3;u<3;u++){
let sum=0,A=0,B=0,delta=0,n=0;
for(let y=y0+v*r;y<y0+(v+1)*r;y++)for(let x=x0+u*r;x<x0+(u+1)*r;x++){
const i=(y*w+x)*4+1;if(a[i+2]<248||a[i+6]<248)continue;
n++;sum+=b[i]-a[i];delta+=Math.abs(b[i]-a[i]);A+=Math.abs(a[i]-a[i+4]);B+=Math.abs(b[i]-b[i+4])
}
if(n<r*r*.95)continue;means.push(sum/n);diff+=delta/n;g+=A/n;j+=B/n
}
let n=means.length;console.log(key,cx,n,[means.reduce((a,b)=>a+b,0)/n,Math.max(...means.map(Math.abs)),diff/n,g/n,j/n].map(v=>v.toFixed(2)).join(' '))
}}
~~~

在 tools/tree_scene 下用 Node 执行上方脚本，结果如下。

~~~
360-3x-near 544 36 -1.07 3.49 10.55 9.38 15.79
360-3x-near 540 36 -0.63 1.87 4.73 7.55 9.78
360-3x-near 353 36 -0.34 1.60 4.88 8.15 10.09
430-3x-near 544 36 -1.02 3.45 10.59 7.92 14.13
430-3x-near 540 36 -0.66 1.88 4.71 6.39 8.50
430-3x-near 353 36 -0.33 1.74 4.91 6.91 8.63
900-3x-near 544 36 -1.04 3.35 10.61 3.84 8.19
900-3x-near 540 36 -0.64 1.75 4.70 3.09 4.48
900-3x-near 353 36 -0.34 1.55 4.90 3.34 4.28
~~~
