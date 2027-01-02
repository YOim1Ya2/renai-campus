#version 460 core
#include <flutter/runtime_effect.glsl>

// Uniform layout (20 packed floats, zero struct/padding hazards across Impeller & Skia):
//   0..1   uSize
//   2      uTime
//   3      uProgress
//   4      uVelocity
//   5      uPointerY
//   6      uDragIntensity
//   7      uIsDark
//   8..10  uBaseColor
//   11..13 uDeepColor
//   14..16 uMidColor
//   17..19 uHighlightColor
uniform vec2 uSize;
uniform float uTime;
uniform float uProgress;
uniform float uVelocity;
uniform float uPointerY;
uniform float uDragIntensity;
uniform float uIsDark;
uniform vec3 uBaseColor;
uniform vec3 uDeepColor;
uniform vec3 uMidColor;
uniform vec3 uHighlightColor;

out vec4 fragColor;

// Precision-safe GPU hash (no sin-precision drift or zero-origin seam).
float hash21(vec2 p) {
  p = p + vec2(37.17, 91.53);
  vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

float valueNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  // Quintic Hermite curve for C2-continuous silk transitions.
  vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

  float a = hash21(i);
  float b = hash21(i + vec2(1.0, 0.0));
  float c = hash21(i + vec2(0.0, 1.0));
  float d = hash21(i + vec2(1.0, 1.0));

  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

const mat2 _octaveRot = mat2(0.80, -0.60, 0.60, 0.80);

float fbm(vec2 p) {
  float sum = 0.0;
  float amp = 0.54;
  for (int i = 0; i < 3; i++) {
    sum += amp * valueNoise(p);
    p = _octaveRot * p * 2.04 + vec2(11.3, 5.7);
    amp *= 0.46;
  }
  return sum;
}

void main() {
  vec2 safeSize = max(uSize, vec2(1.0));
  vec2 uv = clamp(FlutterFragCoord().xy / safeSize, vec2(0.0), vec2(1.0));

  float progress = clamp(uProgress, 0.0, 1.0);
  float activeMask = smoothstep(0.001, 0.030, progress);
  if (activeMask <= 0.0001) {
    fragColor = vec4(uBaseColor, 1.0);
    return;
  }

  float drag = clamp(uDragIntensity, 0.0, 1.0);
  float vel = clamp(uVelocity, -1.0, 1.0);
  float t = uTime;

  // 2-layer Domain-Warped silk flow: horizontally elongated fluid ribbons.
  vec2 p = vec2(uv.x * 2.4, uv.y * 4.8);
  vec2 q = vec2(
    fbm(p + vec2(-t * 0.42, t * 0.12)),
    fbm(p + vec2(4.2 - t * 0.30, 1.9 - t * 0.16))
  );
  vec2 r = vec2(
    fbm(p + 1.55 * q + vec2(1.7 - t * 0.34, 9.2 + t * 0.10)),
    fbm(p + 1.55 * q + vec2(8.3 - t * 0.26, 2.8 - t * 0.14))
  );
  float field = fbm(p + 1.45 * r);

  // Broad silk folds + luminous flowing highlight veins.
  float ribbon = smoothstep(0.32, 0.74, field);
  float veinABase = clamp(1.0 - abs(r.x - 0.50) * 3.0, 0.0, 1.0);
  float veinA = veinABase * veinABase;
  float veinB = pow(max(clamp(1.0 - abs(r.y - 0.54) * 3.4, 0.0, 1.0), 1e-4), 2.2) * 0.65;
  float sheen = clamp(veinA + veinB, 0.0, 1.0);

  // Lively wavefront: resting S-wave + velocity parabola + pointer Gaussian bulge.
  float baseFront = mix(progress, 1.06, smoothstep(0.985, 1.0, progress));
  float restWave = (sin(uv.y * 5.2 + t * 1.15) * 0.015 +
                    sin(uv.y * 9.6 - t * 0.85) * 0.007) * activeMask;

  float yNorm = (uv.y - 0.5) * 2.0;
  float parabola = max(0.0, 1.0 - yNorm * yNorm);
  float velocityBend = vel * 0.088 * parabola;

  float dy = uv.y - clamp(uPointerY, 0.0, 1.0);
  float fingerGauss = exp(-(dy * dy) / 0.045);
  float fingerBulge = drag * (0.028 + 0.050 * vel) * fingerGauss;

  float silkEdge = (q.x - 0.5) * (0.028 + 0.020 * drag) * activeMask;
  float frontX = clamp(
    baseFront + restWave + velocityBend + fingerBulge + silkEdge,
    0.0,
    1.10
  );

  // Soft silky edge transition into untouched base paper.
  float edgeSoft = mix(0.044, 0.068, drag);
  float fillMask = (1.0 - smoothstep(frontX - edgeSoft, frontX + edgeSoft * 0.35, uv.x)) * activeMask;

  // Asymmetric ridge glow along wavefront: wider silk bloom to the left, crisp taper right.
  float dxFront = uv.x - frontX;
  float haloSigma = dxFront < 0.0 ? (0.062 + 0.024 * drag) : (0.024 + 0.012 * drag);
  float ridgeHalo = exp(-(dxFront * dxFront) / (2.0 * haloSigma * haloSigma));
  float ridgeCore = exp(-(dxFront * dxFront) / (2.0 * 0.014 * 0.014));
  float endFade = 1.0 - smoothstep(0.988, 1.0, progress);
  float ridgeMask = activeMask * endFade;

  float horizontalPos = smoothstep(0.0, max(frontX, 0.08), uv.x);

  vec3 color;
  if (uIsDark < 0.5) {
    // Light warm-paper watercolor & silk: 0.24..0.48 ramp + clear ±0.10 silk texture.
    float density = mix(0.24, 0.48, horizontalPos);
    float silkContrast = (ribbon - 0.5) * 0.18 + (sheen - 0.32) * 0.12;
    float alpha = fillMask * clamp(density + silkContrast, 0.16, 0.58);

    vec3 pigment = mix(uDeepColor, uMidColor, 0.42 + 0.58 * ribbon);
    pigment = mix(pigment, uHighlightColor, sheen * 0.56 + ridgeHalo * 0.30 * ridgeMask);
    color = mix(uBaseColor, pigment, alpha);

    // Dewy pale-jade silk rim along wavefront (fresh, never neon).
    vec3 lightRim = mix(uHighlightColor, vec3(0.985, 0.996, 0.990), 0.40);
    float rimAmount = (ridgeCore * 0.34 + ridgeHalo * 0.17) * ridgeMask * (0.85 + 0.35 * drag);
    color = mix(color, lightRim, clamp(rimAmount, 0.0, 0.52));
  } else {
    // Dark charcoal silk undercurrent: rich deep pine + flowing emerald ribbons + moonlit ridge.
    float density = mix(0.38, 0.78, horizontalPos);
    float silkContrast = (ribbon - 0.46) * 0.20 + sheen * 0.14;
    float alpha = fillMask * clamp(density + silkContrast, 0.30, 0.88);

    vec3 pigment = mix(uDeepColor, uMidColor, smoothstep(0.20, 0.78, field) * 0.82);
    pigment = mix(pigment, uHighlightColor, sheen * 0.54 + (ribbon * ribbon) * 0.24);
    color = mix(uBaseColor, pigment, alpha);

    // Restrained moon-white / pale-jade luminous silk wavefront.
    vec3 darkRim = mix(uHighlightColor, vec3(0.90, 0.98, 0.94), 0.44);
    float rimAmount = (ridgeCore * 0.40 + ridgeHalo * 0.22) * ridgeMask * (0.85 + 0.35 * drag);
    color = mix(color, darkRim, clamp(rimAmount, 0.0, 0.60));
  }

  fragColor = vec4(color, 1.0);
}
