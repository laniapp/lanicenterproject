// Kyant Backdrop rounded-rect refraction (+ chromatic aberration).
// Ported from LiquidGlassApp backdrop Shaders.kt (AGSL → Flutter runtime_effect).
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;              // 0,1  engine: bound texture size (device px)
uniform vec2 uRegionOriginPx;    // 2,3  glass region top-left (device px)
uniform vec2 uRegionSizePx;      // 4,5  glass region size (device px)
uniform vec4 uCornerRadii;       // 6-9  TL, TR, BR, BL (device px)
uniform float uRefractionHeight; // 10
uniform float uRefractionAmount; // 11
uniform float uDepthEffect;      // 12  0 or 1
uniform float uChromatic;        // 13  0 disables dispersion path
uniform sampler2D uTexture;      // engine backdrop / filter input

out vec4 fragColor;

float radiusAt(vec2 coord, vec4 radii) {
  // coord is local to region, origin top-left
  vec2 c = coord - uRegionSizePx * 0.5;
  if (c.x >= 0.0) {
    if (c.y <= 0.0) return radii.y; // TR
    else return radii.z;            // BR
  } else {
    if (c.y <= 0.0) return radii.x; // TL
    else return radii.w;            // BL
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

float circleMap(float x) {
  return 1.0 - sqrt(max(0.0, 1.0 - x * x));
}

vec4 sampleBackdrop(vec2 devicePx) {
  vec2 uv = devicePx / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  // Manual bilinear (engine sampler often nearest for ImageFilter.shader).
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
  vec2 halfSize = uRegionSizePx * 0.5;
  vec2 centered = local - halfSize;
  float radius = radiusAt(local, uCornerRadii);

  float sd = sdRoundedRect(centered, halfSize, radius);

  // Outside glass shape → transparent (clip handled in Dart; keep opaque sample).
  if (sd > 0.5) {
    fragColor = sampleBackdrop(device);
    return;
  }

  if (uRefractionHeight <= 0.5 || -sd >= uRefractionHeight) {
    fragColor = sampleBackdrop(device);
    return;
  }

  sd = min(sd, 0.0);
  float d = circleMap(1.0 - (-sd) / uRefractionHeight) * uRefractionAmount;
  float gradRadius = min(radius * 1.5, min(halfSize.x, halfSize.y));
  vec2 grad = normalize(
      gradSdRoundedRect(centered, halfSize, gradRadius) +
      uDepthEffect * normalize(centered + 1e-5));
  vec2 refracted = device + d * grad;

  if (uChromatic < 0.01) {
    fragColor = sampleBackdrop(refracted);
    return;
  }

  float dispersionIntensity =
      uChromatic * ((centered.x * centered.y) / (halfSize.x * halfSize.y + 1e-5));
  vec2 dispersed = d * grad * dispersionIntensity;

  vec4 color = vec4(0.0);

  vec4 red = sampleBackdrop(refracted + dispersed);
  color.r += red.r / 3.5;
  color.a += red.a / 7.0;

  vec4 orange = sampleBackdrop(refracted + dispersed * (2.0 / 3.0));
  color.r += orange.r / 3.5;
  color.g += orange.g / 7.0;
  color.a += orange.a / 7.0;

  vec4 yellow = sampleBackdrop(refracted + dispersed * (1.0 / 3.0));
  color.r += yellow.r / 3.5;
  color.g += yellow.g / 3.5;
  color.a += yellow.a / 7.0;

  vec4 green = sampleBackdrop(refracted);
  color.g += green.g / 3.5;
  color.a += green.a / 7.0;

  vec4 cyan = sampleBackdrop(refracted - dispersed * (1.0 / 3.0));
  color.g += cyan.g / 3.5;
  color.b += cyan.b / 3.0;
  color.a += cyan.a / 7.0;

  vec4 blue = sampleBackdrop(refracted - dispersed * (2.0 / 3.0));
  color.b += blue.b / 3.0;
  color.a += blue.a / 7.0;

  vec4 purple = sampleBackdrop(refracted - dispersed);
  color.r += purple.r / 7.0;
  color.b += purple.b / 3.0;
  color.a += purple.a / 7.0;

  fragColor = color;
}
