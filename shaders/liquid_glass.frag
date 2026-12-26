#version 460 core
#include <flutter/runtime_effect.glsl>

// Engine auto-bound uniforms required by ui.ImageFilter.shader:
//   float[0..1] -> bound backdrop texture size in physical pixels
//   sampler[0]  -> captured backdrop texture
uniform vec2 u_size;
uniform vec4 u_rect;    // (left, top, width, height) in global physical px
uniform vec4 u_params;  // (mode, dpr, dark, strength)
uniform vec4 u_extra;   // (cornerRadiusPx, velocityNorm, reserved, reserved)

uniform sampler2D u_texture;

out vec4 fragColor;

float sdRoundedBox(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - (halfSize - vec2(radius));
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

vec2 roundedBoxNormal(vec2 p, vec2 halfSize, float radius) {
  const float eps = 1.0;
  float dx = sdRoundedBox(p + vec2(eps, 0.0), halfSize, radius) -
             sdRoundedBox(p - vec2(eps, 0.0), halfSize, radius);
  float dy = sdRoundedBox(p + vec2(0.0, eps), halfSize, radius) -
             sdRoundedBox(p - vec2(0.0, eps), halfSize, radius);
  return normalize(vec2(dx, dy) + vec2(1e-5, 0.0));
}

vec4 sampleBackdrop(vec2 px) {
  vec2 uv = clamp(px / max(u_size, vec2(1.0)), vec2(0.001), vec2(0.999));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(u_texture, uv);
}

vec3 sampleSoftBackdrop(vec2 px, float spreadPx) {
  vec3 c = sampleBackdrop(px).rgb * 0.44;
  c += sampleBackdrop(px + vec2(spreadPx, 0.0)).rgb * 0.14;
  c += sampleBackdrop(px - vec2(spreadPx, 0.0)).rgb * 0.14;
  c += sampleBackdrop(px + vec2(0.0, spreadPx)).rgb * 0.14;
  c += sampleBackdrop(px - vec2(0.0, spreadPx)).rgb * 0.14;
  return c;
}

void main() {
  vec2 fragPx = FlutterFragCoord().xy;
  float mode = u_params.x;
  float dpr = max(u_params.y, 1.0);
  float dark = u_params.z;
  float strength = clamp(u_params.w, 0.0, 1.0);

  // Align capsule coordinates cleanly whether Impeller binds a tight-clipped
  // subpass texture or the full viewport backdrop texture.
  bool isLocal = abs(u_size.x - u_rect.z) < 8.0 * dpr &&
                 abs(u_size.y - u_rect.w) < 8.0 * dpr;
  vec2 rectSize = max(u_rect.zw, vec2(1.0));
  vec2 rectOrigin = isLocal ? (u_size - rectSize) * 0.5 : u_rect.xy;
  vec2 center = rectOrigin + rectSize * 0.5;
  vec2 halfSize = rectSize * 0.5;
  float radius = clamp(u_extra.x, 1.0, min(halfSize.x, halfSize.y));

  vec2 p = fragPx - center;
  float dist = sdRoundedBox(p, halfSize, radius);
  float depth = max(-dist, 0.0);
  vec2 normal = roundedBoxNormal(p, halfSize, radius);

  // Smooth anti-aliased edge mask.
  float mask = smoothstep(0.75 * dpr, -0.75 * dpr, dist);

  if (mode < 0.5) {
    // Mode A: Dock body true transparent liquid glass with curved rim refraction.
    float rimWidth = 14.0 * dpr;
    float edgeT = clamp(1.0 - depth / rimWidth, 0.0, 1.0);
    float bezel = edgeT * edgeT * (3.0 - 2.0 * edgeT);

    vec2 refractOffset = -normal * (bezel * 10.0 * dpr);
    float velShift = u_extra.y * 1.2 * dpr * bezel;
    vec2 samplePx = fragPx + refractOffset + vec2(velShift, 0.0);

    // Very light softening so underlying text stays legible yet slightly receded.
    vec3 refracted = sampleSoftBackdrop(samplePx, 1.15 * dpr);

    // Warm paper glass tint (light) or dark translucent glass tint (dark).
    vec3 tintColor = mix(vec3(0.9882, 0.9843, 0.9725), vec3(0.1176, 0.1176, 0.1098), dark);
    float tintAlpha = mix(0.28, 0.38, dark);
    vec3 col = mix(refracted, tintColor, tintAlpha);

    // Specular outer rim: soft top highlight + hairline warm/dark bottom refraction edge.
    float rimLine = smoothstep(2.0 * dpr, 0.0, depth);
    float topFacing = clamp(-normal.y * 0.5 + 0.5, 0.0, 1.0);
    float bottomFacing = clamp(normal.y * 0.5 + 0.5, 0.0, 1.0);

    vec3 topSpec = mix(vec3(1.0), vec3(1.0), dark);
    float topSpecAlpha = mix(0.80, 0.18, dark) * rimLine * pow(topFacing, 1.25);
    col = mix(col, topSpec, topSpecAlpha);

    vec3 bottomEdge = mix(vec3(0.094, 0.094, 0.086), vec3(0.0), dark);
    float bottomEdgeAlpha = mix(0.09, 0.22, dark) * smoothstep(1.4 * dpr, 0.0, depth) * pow(bottomFacing, 1.4);
    col = mix(col, bottomEdge, bottomEdgeAlpha);

    // Subtle inner curved sheen across the top bezel.
    float innerSheen = bezel * pow(topFacing, 2.0) * mix(0.12, 0.05, dark);
    col += vec3(innerSheen);

    vec3 baseBg = sampleBackdrop(fragPx).rgb;
    fragColor = vec4(mix(baseBg, col, mask), 1.0);
  } else {
    // Mode B: Breakout crystal convex lens with center magnification,
    // strong rim refraction and restrained RGB prism dispersion.
    float rimWidth = 12.0 * dpr;
    float edgeT = clamp(1.0 - depth / rimWidth, 0.0, 1.0);
    float rim = pow(edgeT, 1.65);

    // Subtle convex center magnification (~1.08x).
    float zoom = 1.0 + 0.08 * strength;
    vec2 magPx = center + p / zoom;

    // Curved edge distortion pulling rays inward across the thick bezel.
    vec2 refractOffset = -normal * (rim * 11.5 * dpr * strength);
    vec2 baseSamplePx = magPx + refractOffset;

    // Restrained RGB chromatic dispersion (~1.7 logical px at outer rim).
    vec2 dispOffset = normal * (rim * 1.7 * dpr * strength);
    float r = sampleBackdrop(baseSamplePx + dispOffset).r;
    float g = sampleBackdrop(baseSamplePx).g;
    float b = sampleBackdrop(baseSamplePx - dispOffset).b;
    vec3 refracted = vec3(r, g, b);

    // Ultra-clear crystal tint (alpha <= 0.08 light, <= 0.12 dark).
    vec3 tintColor = mix(vec3(0.9882, 0.9843, 0.9725), vec3(0.1176, 0.1176, 0.1098), dark);
    float tintAlpha = mix(0.055, 0.095, dark) * strength;
    vec3 col = mix(refracted, tintColor, tintAlpha);

    // Crisp inner rim highlight + subtle lower caustic reflection.
    float rimHairline = smoothstep(1.8 * dpr, 0.0, depth);
    float topFacing = clamp(-normal.y * 0.5 + 0.5, 0.0, 1.0);
    float bottomFacing = clamp(normal.y * 0.5 + 0.5, 0.0, 1.0);

    float specTop = rimHairline * (0.28 + 0.68 * pow(topFacing, 1.35)) * mix(0.90, 0.42, dark) * strength;
    col = mix(col, vec3(1.0), specTop);

    float caustic = smoothstep(4.5 * dpr, 0.4 * dpr, depth) * pow(bottomFacing, 2.0) * mix(0.10, 0.06, dark) * strength;
    col += vec3(caustic);

    // Soft glass edge shadow for depth separation.
    float edgeShade = smoothstep(1.2 * dpr, 0.0, depth) * pow(bottomFacing, 1.5) * mix(0.08, 0.22, dark) * strength;
    col = mix(col, vec3(0.094, 0.094, 0.086), edgeShade);

    vec3 baseBg = sampleBackdrop(fragPx).rgb;
    fragColor = vec4(mix(baseBg, col, mask), 1.0);
  }
}
