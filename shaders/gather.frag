// Gather — a Flutter port of the page lean and ripple of Liquid Glass UI
// (https://github.com/bilalgursen/liquid-glass, src/components/liquid-glass/glass-gather.ts,
// FRAGMENT), MIT, Copyright (c) 2026 Bilal Abdullah Gürşen, itself ported from GlimmScope, the
// page effect of glimm (glimm.dev, MIT, Noman Ijaz). See THIRD_PARTY_NOTICES.md.
//
// The constants and the order of operations are the original's. What changed, and why:
//  * The original moves a picture of the page (dom-snapshot) on a canvas over it, and shows it
//    only where it moves the page. Here a backdrop filter reads the real page under the field, so
//    nothing is pictured and nothing goes stale: where the field does not move the page, this
//    hands the page back as it is.
//  * No mipmaps (textureLod): a mip level is read as a small box of taps, as in liquid_glass.frag.
//  * Impeller hands the filter the pass it is drawn in: uPass is that pass's corner on screen
//    (see liquid_glass.frag), so gl_FragCoord from there is this pixel on screen.
//  * Metal has 31 buffer slots: the values are packed into vec4s, and keep their names as macros.

#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uSize;
uniform sampler2D uTexture;

uniform vec4 uA; // the pass's corner on screen, the field's top-left on screen (physical px)
uniform vec4 uB; // physical px per CSS px, the field's size (CSS px), the span
uniform vec4 uC; // the point (CSS px from the field's top-left), the reach, the scale
uniform vec4 uD; // gather, haze, front, crest half-width
uniform vec4 uE; // ring, lean pull, lean falloff, split
uniform vec4 uWave; // the haze, the crest, the trough and the wake (CSS px)
uniform vec4 uKeep; // what is left as it is: its centre and half size (CSS px); no size: nothing is
uniform vec4 uF; // its corner radius

#define uPass uA.xy
#define uOrigin uA.zw
#define uDpr uB.x
#define uRes uB.yz
#define uSpan uB.w
#define uO uC.xy
#define uReach uC.z
#define uScale uC.w
#define uGather uD.x
#define uHaze uD.y
#define uFront uD.z
#define uWidth uD.w
#define uRing uE.x
#define uLean uE.yz
#define uSplit uE.w
#define uKeepR uF.x

out vec4 fragColor;

vec2 gShift;

// A place on screen (physical px), read from the backdrop.
vec4 screen(vec2 s) {
  return texture(uTexture, clamp(s + gShift, vec2(0.5), uSize - 0.5) / uSize);
}

// The page at a place of the field (CSS px), clamped to the field as the original's picture is,
// a mip level `lod` soft (a box of four taps a level wide).
vec4 page(vec2 p, float lod) {
  vec2 s = uOrigin + clamp(p, vec2(0.0), uRes) * uDpr;
  if (lod < 0.05) return screen(s);
  float o = exp2(lod) * 0.25;
  return (screen(s + vec2(-o, -o)) + screen(s + vec2(o, -o)) + screen(s + vec2(-o, o)) + screen(s + vec2(o, o))) * 0.25;
}

vec4 soft(vec2 p, float r) {
  if (r < 0.4) return page(p, 0.0);
  float lod = max(0.0, log2(r * uDpr / 5.0));
  vec4 acc = page(p, lod);
  for (int i = 1; i < 16; i++) {
    float fi = float(i);
    float a = fi * 2.39996;
    acc += page(p + vec2(cos(a), sin(a)) * sqrt(fi / 16.0) * r, lod);
  }
  return acc / 16.0;
}

void main() {
  vec2 here = uPass + gl_FragCoord.xy;
  gShift = FlutterFragCoord().xy - here;
  vec4 behind = screen(here);

  vec2 px = (here - uOrigin) / uDpr;
  vec2 d = px - uO;
  float dist = length(d);
  vec2 dir = dist > 0.001 ? d / dist : vec2(0.0);
  // The field ends where nothing is moved any more: past it the page itself shows.
  float within = 1.0 - smoothstep(0.6 * uReach, uReach, dist);

  // Gather: read further out near the point, so the page there is drawn in towards it. The
  // softening rings it: the point is where something is about to stand.
  float near = exp(-dist / (uLean.y * uSpan));
  vec2 move = d * uGather * uLean.x * near;
  float blur = uHaze * uWave.x * uScale * near * near * smoothstep(48.0, 48.0 + 0.22 * uSpan, dist);

  // The crest pushes the page on as it passes and a weaker trough behind it pulls back.
  float u = (dist - uFront) / uWidth;
  float crest = exp(-u * u);
  float trough = exp(-pow((u + 2.6) / 1.4, 2.0));
  move -= dir * (crest * uWave.y - trough * uWave.z) * uRing * uScale;
  // Heaviest just behind the crest, easing out ahead of it and over a longer run behind.
  blur += uWave.w * uScale * uRing * exp(-pow((u * 0.5 + 0.2) / 0.9, 2.0));

  move *= within;
  blur *= within;

  // The field shows only where it moves the page.
  float shown = smoothstep(0.2, 1.2, length(move) + blur);
  // What was pressed is left as it is: the page leans in around it.
  if (uKeep.z > 0.0) {
    vec2 q = abs(px - uKeep.xy) - uKeep.zw + uKeepR;
    shown *= smoothstep(-0.5, 0.5, length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - uKeepR);
  }
  if (shown <= 0.0) {
    fragColor = behind;
    return;
  }

  vec2 sp = px + move;
  vec4 col = soft(sp, blur);

  // A hairline of colour either side of the crest, as soft as the page around it.
  float split = crest * uRing * uSplit * uScale * within;
  if (split > 0.3) {
    float lod = max(0.0, log2(blur * uDpr / 5.0));
    col.r = page(sp + dir * split, lod).r;
    col.b = page(sp - dir * split, lod).b;
  }

  fragColor = mix(behind, col, shown);
}
