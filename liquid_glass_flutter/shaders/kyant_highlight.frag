// Kyant DefaultHighlight — specular rim on rounded rect (drawn above glass).
// Ported from LiquidGlassApp backdrop Shaders.kt DefaultHighlightShaderString.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;          // 0,1 logical px of the widget
uniform vec4 uCornerRadii;   // 2-5 TL TR BR BL
uniform vec4 uColor;         // 6-9 rgba
uniform float uAngle;        // 10 radians
uniform float uFalloff;      // 11

out vec4 fragColor;

float radiusAt(vec2 coord, vec4 radii) {
  vec2 c = coord - uSize * 0.5;
  if (c.x >= 0.0) {
    if (c.y <= 0.0) return radii.y;
    else return radii.z;
  } else {
    if (c.y <= 0.0) return radii.x;
    else return radii.w;
  }
}

float sdRoundedRect(vec2 coord, vec2 halfSize, float radius) {
  vec2 cornerCoord = abs(coord) - (halfSize - vec2(radius));
  float outside = length(max(cornerCoord, 0.0)) - radius;
  float inside = min(max(cornerCoord.x, cornerCoord.y), 0.0);
  return outside + inside;
}

vec2 gradSdRoundedRect(vec2 coord, vec2 halfSize, float radius) {
  vec2 cornerCoord = abs(coord) - (halfSize - vec2(radius));
  if (cornerCoord.x >= 0.0 || cornerCoord.y >= 0.0) {
    return sign(coord) * normalize(max(cornerCoord, 0.0) + 1e-5);
  } else {
    float gradX = step(cornerCoord.y, cornerCoord.x);
    return sign(coord) * vec2(gradX, 1.0 - gradX);
  }
}

void main() {
  vec2 coord = FlutterFragCoord().xy;
  vec2 halfSize = uSize * 0.5;
  vec2 centered = coord - halfSize;
  float radius = radiusAt(coord, uCornerRadii);
  float sd = sdRoundedRect(centered, halfSize, radius);
  if (sd > 0.5) {
    fragColor = vec4(0.0);
    return;
  }
  float gradRadius = min(radius * 1.5, min(halfSize.x, halfSize.y));
  vec2 grad = gradSdRoundedRect(centered, halfSize, gradRadius);
  vec2 normal = vec2(cos(uAngle), sin(uAngle));
  float d = dot(grad, normal);
  float intensity = pow(abs(d), uFalloff);
  // Edge-weighted so fill stays clear.
  float edge = 1.0 - smoothstep(0.0, 10.0, -sd);
  fragColor = uColor * intensity * edge;
}
