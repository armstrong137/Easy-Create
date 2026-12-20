#include <flutter/runtime_effect.glsl>
precision highp float;
uniform float phase;
uniform sampler2D tree;
uniform sampler2D growth;
out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / vec2(887.0, 1774.0);
  float born = texture(growth, uv).r;
  float weight = max(smoothstep(-0.012, 0.071, phase - born), smoothstep(0.65, 1.0, phase));
  fragColor = texture(tree, uv) * weight;
}
