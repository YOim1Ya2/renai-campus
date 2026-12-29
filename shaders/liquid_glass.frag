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

  // Align SDF geometry accurately in both local clipped backdrop space and
  // full-viewport backdrop space. When Impeller binds a tightly clipped
  // subpass texture (u_size ≈ u_rect.zw, possibly rounded by a few physical px),
  // center and size directly on u_size so top and bottom edges refract symmetrically.
  vec2 rectSize = max(u_rect.zw, vec2(1.0));
  bool isLocal = abs(u_size.x - rectSize.x) <= 12.0 * dpr &&
                 abs(u_size.y - rectSize.y) <= 12.0 * dpr;
  vec2 center = isLocal ? u_size * 0.5 : (u_rect.xy + rectSize * 0.5);
  vec2 halfSize = isLocal ? u_size * 0.5 : rectSize * 0.5;
  float radius = clamp(u_extra.x, 1.0, min(halfSize.x, halfSize.y));

  vec2 p = fragPx - center;
  float dist = sdRoundedBox(p, halfSize, radius);
  float depth = max(-dist, 0.0);
  vec2 normal = roundedBoxNormal(p, halfSize, radius);

  // Smooth anti-aliased edge mask.
  float mask = smoothstep(0.75 * dpr, -0.75 * dpr, dist);

  if (mode < 0.5) {
    // Mode A: Dock body true transparent liquid glass with symmetrical top/bottom
    // curved rim refraction.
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

    // Balanced specular outer rim: soft top highlight + luminous bottom bounce
    // so both upper and lower curved arcs read as continuous thick glass.
    float rimLine = smoothstep(2.0 * dpr, 0.0, depth);
    float topFacing = clamp(-normal.y * 0.5 + 0.5, 0.0, 1.0);
    float bottomFacing = clamp(normal.y * 0.5 + 0.5, 0.0, 1.0);

    float topSpecAlpha = mix(0.78, 0.20, dark) * rimLine * pow(max(topFacing, 1e-4), 1.25);
    col = mix(col, vec3(1.0), topSpecAlpha);

    float bottomSpecAlpha = mix(0.32, 0.10, dark) * smoothstep(2.2 * dpr, 0.0, depth) * pow(max(bottomFacing, 1e-4), 1.5);
    col = mix(col, vec3(1.0), bottomSpecAlpha);

    vec3 bottomEdge = mix(vec3(0.094, 0.094, 0.086), vec3(0.0), dark);
    float bottomEdgeAlpha = mix(0.08, 0.20, dark) * smoothstep(1.2 * dpr, 0.0, depth) * pow(max(bottomFacing, 1e-4), 1.4);
    col = mix(col, bottomEdge, bottomEdgeAlpha);

    // Subtle curved sheen across both top and bottom bezels.
    float topSheen = bezel * (topFacing * topFacing) * mix(0.10, 0.045, dark);
    float bottomSheen = bezel * (bottomFacing * bottomFacing) * mix(0.075, 0.035, dark);
    col += vec3(topSheen + bottomSheen);

    vec3 baseBg = sampleBackdrop(fragPx).rgb;
    fragColor = vec4(mix(baseBg, col, mask), 1.0);
  } else {
    // Mode B: Elongated iOS 26 full-pill crystal lens (strict radius = height/2)
    // with razor-clear center, restrained magnification (~1.035x), tight edge
    // refraction (9.5px band) and subtle outer-slope RGB dispersion (0.70px).
    float pillRadius = min(halfSize.x, halfSize.y);
    float pillDist = sdRoundedBox(p, halfSize, pillRadius);
    float pillDepth = max(-pillDist, 0.0);
    vec2 pillNormal = roundedBoxNormal(p, halfSize, pillRadius);
    float pillMask = smoothstep(0.75 * dpr, -0.75 * dpr, pillDist);

    float rimWidth = 9.5 * dpr;
    float edgeT = clamp(1.0 - pillDepth / rimWidth, 0.0, 1.0);
    float rim = pow(max(edgeT, 1e-4), 1.7);

    // Restrained convex magnification (1.035x) so icons and text stay crisp.
    float zoom = 1.0 + 0.035 * strength;
    vec2 magPx = center + p / zoom;

    // Smooth edge distortion confined strictly to the curved capsule rim.
    vec2 refractOffset = -pillNormal * (rim * 7.5 * dpr * strength);
    vec2 baseSamplePx = magPx + refractOffset;

    // Tight RGB chromatic dispersion (0.70 logical px) limited to the outermost
    // high-slope edge band so dark glyphs inside never pick up orange fringes.
    float dispMask = smoothstep(0.55, 1.0, edgeT);
    float dispBand = dispMask * dispMask;
    vec2 dispOffset = pillNormal * (dispBand * 0.70 * dpr * strength);
    float r = sampleBackdrop(baseSamplePx + dispOffset).r;
    float g = sampleBackdrop(baseSamplePx).g;
    float b = sampleBackdrop(baseSamplePx - dispOffset).b;
    vec3 refracted = vec3(r, g, b);

    // Pure crystal interior tint (light alpha 0.032 <= 0.05, dark 0.065 <= 0.08).
    vec3 tintColor = mix(vec3(0.9882, 0.9843, 0.9725), vec3(0.1176, 0.1176, 0.1098), dark);
    float tintAlpha = mix(0.032, 0.065, dark) * strength;
    vec3 col = mix(refracted, tintColor, tintAlpha);

    // Delicate inner specular glow paired with Flutter's crisp outer vector rim.
    float rimHairline = smoothstep(1.8 * dpr, 0.0, pillDepth);
    float topFacing = clamp(-pillNormal.y * 0.5 + 0.5, 0.0, 1.0);
    float bottomFacing = clamp(pillNormal.y * 0.5 + 0.5, 0.0, 1.0);

    float specTop = rimHairline * pow(max(topFacing, 1e-4), 1.4) * mix(0.55, 0.28, dark) * strength;
    col = mix(col, vec3(1.0), specTop);

    float specBot = rimHairline * pow(max(bottomFacing, 1e-4), 1.45) * mix(0.28, 0.14, dark) * strength;
    col = mix(col, vec3(1.0), specBot);

    float caustic = smoothstep(4.5 * dpr, 0.5 * dpr, pillDepth) * (bottomFacing * bottomFacing) * mix(0.06, 0.035, dark) * strength;
    col += vec3(caustic);

    // Subtle bottom edge contact shade for clear glass thickness.
    float edgeShade = smoothstep(1.1 * dpr, 0.0, pillDepth) * pow(max(bottomFacing, 1e-4), 1.6) * mix(0.06, 0.18, dark) * strength;
    col = mix(col, vec3(0.094, 0.094, 0.086), edgeShade);

    vec3 baseBg = sampleBackdrop(fragPx).rgb;
    fragColor = vec4(mix(baseBg, col, pillMask), 1.0);
  }
}
