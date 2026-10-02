// Kyant SDF glass lens — samples backdrop + SDF texture (R=distance, GB=normal).
// Ported from LiquidGlassApp SdfShader.kt
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;              // 0,1 engine
uniform vec2 uRegionOriginPx;    // 2,3
uniform vec2 uRegionSizePx;      // 4,5
uniform float uRefractionHeight; // 6
uniform float uLightAngleDeg;    // 7
uniform sampler2D uTexture;      // 0 backdrop (engine)
uniform sampler2D uSdf;          // 1 SDF atlas

out vec4 fragColor;

float circleMap(float x) {
  return 1.0 - sqrt(max(0.0, 1.0 - x * x));
}

vec4 sampleBackdrop(vec2 devicePx) {
  vec2 uv = devicePx / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  vec2 texel = 1.0 / uSize;
  vec2 p = uv * uSize - 0.5;
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec4 a = texture(uTexture, (i + vec2(0.5, 0.5)) * texel);
  vec4 b = texture(uTexture, (i + vec2(1.5, 0.5)) * texel);
  vec4 c = texture(uTexture, (i + vec2(0.5, 1.5)) * texel);
  vec4 d = texture(uTexture, (i + vec2(1.5, 1.5)) * texel);
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void main() {
  vec2 device = FlutterFragCoord().xy;
  vec2 local = device - uRegionOriginPx;
  vec2 uvSdf = local / uRegionSizePx;
  if (uvSdf.x < 0.0 || uvSdf.y < 0.0 || uvSdf.x > 1.0 || uvSdf.y > 1.0) {
    fragColor = vec4(0.0);
    return;
  }
#ifdef IMPELLER_TARGET_OPENGLES
  uvSdf.y = 1.0 - uvSdf.y;
#endif

  vec4 v = texture(uSdf, uvSdf);
  float sd = v.r * 2.0 - 1.0;
  float a = smoothstep(0.5, 1.0, v.a);
  if (a <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  if (a < 1.0) {
    sd = 0.0;
  }
  vec2 normal = normalize(v.gb * 2.0 - 1.0 + 1e-5);

  float intensity = circleMap(1.0 - min(1.0, -sd * 1.5));
  vec2 refracted = device - intensity * uRefractionHeight * normal;

  vec4 color = sampleBackdrop(refracted) * a;
  float rad = uLightAngleDeg * 3.1415926 / 180.0;
  vec2 lightDir = vec2(cos(rad), sin(rad));
  float bevel = clamp(dot(normal, lightDir), 0.0, 1.0);
  color.rgb *= 1.0 + 0.5 * intensity * bevel;
  bevel = clamp(dot(normal, -lightDir), 0.0, 1.0);
  color.rgb *= 1.0 + 0.5 * bevel * min(1.0, smoothstep(1.0, 0.0, abs(intensity - 0.25) * 6.0));
  fragColor = color;
}
