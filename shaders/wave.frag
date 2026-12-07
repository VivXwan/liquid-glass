// Wave — the wave a sweep turns a page behind: a Flutter port of the main pass of Distortion
// Waves 0.1.0 by Jakub Antalik (libraries.dev/waves, MIT), packages/distortion-waves/src/renderer.ts,
// as the liquid-glass kit carries it (glass-wave-renderer.ts, MAIN_FRAG, with its `release`).
// See THIRD_PARTY_NOTICES.md.
//
// MIT License. Copyright (c) 2026 Jakub Antalik.
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
// associated documentation files (the "Software"), to deal in the Software without restriction,
// including without limitation the rights to use, copy, modify, merge, publish, distribute,
// sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions: The above copyright notice and this
// permission notice shall be included in all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
// NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
// NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
// DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
//
// The constants and the order of operations are his. What changed, and why:
//  * It is painted over the host (a CustomPainter): FlutterFragCoord is the host's px, and the
//    wave works in its own points, px / uK.
//  * A wave from the top or the right is his from the bottom or the left in a mirror: the point is
//    mirrored here, and the pictures (taken as they are) are read mirrored back.
//  * What a ring comes out from under is left clear (uKeep), as the kit keeps it in a layer over
//    the wave until the ring has left it behind.
//  * No mipmaps: the pictures are read with texture(), which reads level 0.
//  * Metal has 31 buffer slots: the values are packed into vec4s, and keep their names as macros.

#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec4 uView;  // the area (points), points to px, the least share the canvas owns
uniform vec4 uMode;  // content, revealed, lens, same
uniform vec4 uMode2; // flip x, flip y, round corners, release
uniform vec4 uF0;    // the front: f[0..3]
uniform vec4 uF1;    // f[4..7]
uniform vec4 uF2;    // f[8..11]
uniform vec4 uF3;    // f[12..15]
uniform vec4 uF4;    // f[16..18]
uniform vec4 uP0;    // amplitude, lens width, aberration, blur
uniform vec4 uP1;    // blur ahead, blur behind, near, lead
uniform vec4 uP2;    // tail, strength, rim width, rim softness
uniform vec4 uP3;    // corner, unevenness, pulse, hairline width
uniform vec4 uP4;    // hairline opacity, hairline white, palette count, kept corner radius
uniform vec4 uAh;    // the fringe ahead (Oklab), the first of the one behind
uniform vec4 uBh;    // the rest of the one behind, how much of what is kept is still clear
uniform vec4 uKeep;  // what a ring comes out from under: centre and half size (points); no size: nothing
uniform vec4 uPal0;  // the palette, seven colours in Oklab, packed
uniform vec4 uPal1;
uniform vec4 uPal2;
uniform vec4 uPal3;
uniform vec4 uPal4;
uniform vec4 uPal5;
uniform vec4 uL0;    // the lumps on the edges: centre, length, depth, seven of them, packed
uniform vec4 uL1;
uniform vec4 uL2;
uniform vec4 uL3;
uniform vec4 uL4;
uniform vec4 uL5;

uniform sampler2D uC0;
uniform sampler2D uC1;
uniform sampler2D uC2;
uniform sampler2D uR0;
uniform sampler2D uR1;
uniform sampler2D uR2;

out vec4 fragColor;

#define uSize uView.xy
#define uK uView.z
#define uFloor uView.w
#define uContent uMode.x
#define uRevealed uMode.y
#define uLens uMode.z
#define uSame uMode.w
#define uFlip uMode2.xy
#define uRound uMode2.z
#define uRelease uMode2.w
#define uAmplitude uP0.x
#define uLensWidth uP0.y
#define uAberration uP0.z
#define uBlur uP0.w
#define uBlurAhead uP1.x
#define uBlurBehind uP1.y
#define uNear uP1.z
#define uLead uP1.w
#define uTail uP2.x
#define uStrength uP2.y
#define uRimWidth uP2.z
#define uRimSoftness uP2.w
#define uCorner uP3.x
#define uUneven uP3.y
#define uPulse uP3.z
#define uHairW uP3.w
#define uHairO uP4.x
#define uHairWhite uP4.y
#define uPalCount uP4.z
#define uKeepR uP4.w
#define uAhead uAh.xyz
#define uBehind vec3(uAh.w, uBh.xy)
#define uKeepA uBh.z

const float coverZone = 60.0;
const float PI = 3.14159265;
const int LUMPS = 7;

float F(int i) {
  if (i == 0) return uF0.x;
  if (i == 1) return uF0.y;
  if (i == 2) return uF0.z;
  if (i == 3) return uF0.w;
  if (i == 4) return uF1.x;
  if (i == 5) return uF1.y;
  if (i == 6) return uF1.z;
  if (i == 7) return uF1.w;
  if (i == 8) return uF2.x;
  if (i == 9) return uF2.y;
  if (i == 10) return uF2.z;
  if (i == 11) return uF2.w;
  if (i == 12) return uF3.x;
  if (i == 13) return uF3.y;
  if (i == 14) return uF3.z;
  if (i == 15) return uF3.w;
  if (i == 16) return uF4.x;
  if (i == 17) return uF4.y;
  if (i == 18) return uF4.z;
  return 0.0;
}

struct Field { float d; vec2 n; vec2 q; vec2 raw; float g; };

float heldAt(vec2 p) {
  if (F(16) <= 0.0) return 1.0;
  return smoothstep(F(16) * 0.9, F(16) * 1.8, length(p - vec2(F(0), F(1))));
}

Field fieldAt(vec2 p) {
  vec2 raw = p - vec2(F(0), F(1));
  float cs = cos(F(14)), sn = sin(F(14));
  vec2 q = vec2(cs * raw.x + sn * raw.y, -sn * raw.x + cs * raw.y);
  float spine = F(2), radius = F(3), squash = F(4), time = F(5), swell = F(7);
  float mx = q.x * squash;
  vec2 v = vec2(max(abs(mx) - spine, 0.0), q.y);
  float l = max(length(v), 1e-3);
  vec2 grad = vec2(v.x * sign(q.x) * squash, v.y) / l;
  float g = max(length(grad), 1e-3);
  float bend;
  if (F(15) > 0.5) {
    float a = atan(q.y, q.x);
    bend = 0.62 * sin(2.0 * a + time * 1.1) + 0.38 * sin(3.0 * a - time * 1.5 + 1.7);
  } else {
    float s = mx * 0.0058;
    bend = 0.62 * sin(s + time * 1.1) + 0.38 * sin(s * 2.1 - time * 1.5 + 1.7);
  }
  vec2 n = grad / g;
  Field o;
  o.d = (l - radius) / g + swell * bend;
  o.n = vec2(cs * n.x - sn * n.y, sn * n.x + cs * n.y);
  o.q = q;
  o.raw = raw;
  o.g = g;
  return o;
}

// The wave's points to the picture's uv: the pictures are of the screen as it is, not mirrored.
vec2 uvOf(vec2 s) {
  vec2 c = clamp(s, vec2(0.5 / uK), uSize - 0.5 / uK);
  c = mix(c, uSize - c, uFlip);
  return c / uSize;
}

// The progressive blur, as the stacked blurred copies: near over sharp, far over that.
vec3 sideC(vec2 s, float tn, float tf) {
  vec2 uv = uvOf(s);
  vec3 col = texture(uC0, uv).rgb;
  if (tn > 0.0) col = mix(col, texture(uC1, uv).rgb, tn);
  if (tf > 0.0) col = mix(col, texture(uC2, uv).rgb, tf);
  return col;
}
vec3 sideR(vec2 s, float tn, float tf) {
  vec2 uv = uvOf(s);
  vec3 col = texture(uR0, uv).rgb;
  if (tn > 0.0) col = mix(col, texture(uR1, uv).rgb, tn);
  if (tf > 0.0) col = mix(col, texture(uR2, uv).rgb, tf);
  return col;
}

vec3 spectrumAt(int i) {
  if (i == 0) return vec3(0.571, 0.0, 0.0);
  if (i == 1) return vec3(0.343, 0.206, 0.0);
  if (i == 2) return vec3(0.086, 0.588, 0.086);
  if (i == 3) return vec3(0.0, 0.206, 0.343);
  return vec3(0.0, 0.0, 0.571);
}

vec3 lensed(int which, vec2 s, vec2 split, float tn, float tf) {
  if (dot(split, split) < 0.0625) {
    return which == 0 ? sideC(s, tn, tf) : sideR(s, tn, tf);
  }
  vec3 o = vec3(0.0);
  for (int i = 0; i < 5; i++) {
    float along = float(i) / 4.0 * 2.0 - 1.0;
    vec3 c = which == 0 ? sideC(s + split * along, tn, tf) : sideR(s + split * along, tn, tf);
    o += c * spectrumAt(i);
  }
  return o;
}

float continuousRectSDF(vec2 p, vec2 halfSize, float radius) {
  float a = min(radius * 1.528665, min(halfSize.x, halfSize.y));
  vec2 q = abs(p) - (halfSize - a);
  if (q.x <= 0.0 || q.y <= 0.0) return max(abs(p.x) - halfSize.x, abs(p.y) - halfSize.y);
  const float n = 3.26;
  vec2 u = q / a;
  float norm = pow(pow(u.x, n) + pow(u.y, n), 1.0 / n);
  vec2 gg = pow(u / max(norm, 1e-4), vec2(n - 1.0));
  return (norm - 1.0) * a / max(length(gg), 1e-3);
}

// The area's edge: the continuous corners of an iOS screen, or circular ones.
float edgeSDF(vec2 p, vec2 halfSize, float radius) {
  if (uRound < 0.5) return continuousRectSDF(p, halfSize, radius);
  float r = min(radius, min(halfSize.x, halfSize.y));
  vec2 q = abs(p) - (halfSize - r);
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec2 perimeterAt(vec2 p, vec2 halfSize, float r) {
  float ex = max(halfSize.x - r, 0.0);
  float ey = max(halfSize.y - r, 0.0);
  float arc = 0.5 * PI * r;
  float P = 4.0 * (ex + ey + arc);
  float ax = abs(p.x), ay = abs(p.y);
  if (ax > ex && ay > ey) {
    vec2 v = p - vec2(sign(p.x) * ex, sign(p.y) * ey);
    float a, base;
    if (p.x >= 0.0 && p.y < 0.0) { a = atan(v.x, -v.y); base = ex; }
    else if (p.x >= 0.0) { a = atan(v.y, v.x); base = ex + arc + 2.0 * ey; }
    else if (p.y >= 0.0) { a = atan(-v.x, v.y); base = 3.0 * ex + 2.0 * arc + 2.0 * ey; }
    else { a = atan(-v.y, -v.x); base = 3.0 * ex + 3.0 * arc + 4.0 * ey; }
    return vec2(base + r * clamp(a, 0.0, 0.5 * PI), P);
  }
  bool sideHit = ax > ex ? true : (ay > ey ? false : (halfSize.x - ax) < (halfSize.y - ay));
  if (sideHit) return vec2(p.x >= 0.0 ? ex + arc + (p.y + ey) : 3.0 * ex + 3.0 * arc + 2.0 * ey + (ey - p.y), P);
  return vec2(p.y < 0.0 ? (p.x >= 0.0 ? p.x : P + p.x) : ex + 2.0 * arc + 2.0 * ey + (ex - p.x), P);
}

vec3 lumpAt(int i) {
  if (i == 0) return uL0.xyz;
  if (i == 1) return vec3(uL0.w, uL1.xy);
  if (i == 2) return vec3(uL1.zw, uL2.x);
  if (i == 3) return uL2.yzw;
  if (i == 4) return uL3.xyz;
  if (i == 5) return vec3(uL3.w, uL4.xy);
  return vec3(uL4.zw, uL5.x);
}

float rimThickness(float s, float P) {
  float t = 0.08;
  for (int i = 0; i < LUMPS; i++) {
    vec3 lump = lumpAt(i);
    float ds = s - lump.x;
    ds -= P * floor(ds / P + 0.5);
    float k = ds / lump.y;
    t += lump.z * exp(-k * k);
  }
  return t / 1.0498;
}

float dither(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))) - 0.5; }

vec3 palAt(int i) {
  if (i == 0) return uPal0.xyz;
  if (i == 1) return vec3(uPal0.w, uPal1.xy);
  if (i == 2) return vec3(uPal1.zw, uPal2.x);
  if (i == 3) return uPal2.yzw;
  if (i == 4) return uPal3.xyz;
  if (i == 5) return vec3(uPal3.w, uPal4.xy);
  return vec3(uPal4.zw, uPal5.x);
}

vec3 paletteAt(float u) {
  float count = floor(uPalCount + 0.5);
  float x = fract(u) * count;
  float fi = min(floor(x), count - 1.0);
  int i = int(fi);
  int j = fi + 1.0 >= count ? 0 : i + 1;
  float m = fract(x);
  m = m * m * (3.0 - 2.0 * m);
  return mix(palAt(i), palAt(j), m);
}

vec3 oklabToSRGB(vec3 c) {
  float l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
  float m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
  float s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
  l = l * l * l; m = m * m * m; s = s * s * s;
  vec3 lin = clamp(vec3(
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
  ), 0.0, 1.0);
  return mix(12.92 * lin, 1.055 * pow(lin, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), lin));
}

// What a ring comes out from under stays clear of the wave until the ring has left it behind.
float keptClear(vec2 p) {
  if (uKeep.z <= 0.0 || uKeepA <= 0.0) return 1.0;
  vec2 q = abs(p - uKeep.xy) - uKeep.zw + uKeepR;
  float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - uKeepR;
  return mix(1.0, smoothstep(-0.5 / uK, 0.5 / uK, edge), uKeepA);
}

void main() {
  vec2 px = FlutterFragCoord().xy;
  vec2 here = px / uK;
  vec2 p = mix(here, uSize - here, uFlip);
  float clear = keptClear(here);

  Field w = fieldAt(p);
  float energy = F(6), gravity = F(10);
  float held = heldAt(p);

  // The two screens, through the swell (waveLens).
  vec2 s = p;
  vec2 split = vec2(0.0);
  if (uLens > 0.5) {
    float u = w.d / (uLensWidth * (w.d > 0.0 ? 0.85 : 1.5));
    float lift = exp(-u * u);
    float r = max(length(w.raw), 1.0);
    vec2 swollen = w.n * energy * uAmplitude * lift * held;
    vec2 inward = w.raw / r;
    s = p - swollen + inward * gravity * exp(-r / 900.0) * held;
    split = (swollen - inward * gravity * exp(-r / 240.0) * held) * uAberration;
  }
  // The progressive blur, read where the pixel is (waveBlurMask).
  float bu = w.d / (w.d > 0.0 ? uBlurAhead : uBlurBehind);
  float radius = energy * uBlur * exp(-bu * bu) * held;
  float tn = clamp(radius / max(uNear, 1e-3), 0.0, 1.0);
  tn = tn * tn * (3.0 - 2.0 * tn);
  float tf = clamp((radius - uNear) / max(uBlur - uNear, 1e-3), 0.0, 1.0);
  tf = tf * tf * (3.0 - 2.0 * tf);

  float cover = 1.0;
  if (uContent > 0.5 && F(17) > 0.5) cover = smoothstep(-coverZone, coverZone, w.d);
  if (uContent < 0.5) cover = 0.0;

  // How much of this pixel the canvas owns: only what the wave changes, where the lens moves,
  // splits or blurs the screen, and where the revealed screen takes over from the content.
  float own = uFloor;
  if (own < 1.0) {
    float moved = max(smoothstep(0.03, 0.4, length(s - p)), smoothstep(0.03, 0.4, length(split)));
    own = max(own, max(moved, smoothstep(0.0, 0.6, radius)));
    // (The kit's, for a whole page: behind the front the page itself is the revealed screen
    // already, so the canvas lets go of it uRelease points behind the front.)
    float kept = uRelease > 0.0 ? smoothstep(-uRelease - 40.0, -uRelease, w.d) : 1.0;
    if (uSame < 0.5 && uContent > 0.5) own = max(own, (1.0 - smoothstep(0.9, 1.0, cover)) * kept);
  }

  vec3 col = vec3(0.0);
  if (own > 0.0) {
    if (uSame > 0.5) {
      col = lensed(0, s, split, tn, tf);
    } else {
      bool showRevealed = uRevealed > 0.5 && w.d <= coverZone + 6.0 && cover < 1.0;
      if (showRevealed) col = lensed(1, s, split, tn, tf);
      if (cover > 0.0) col = mix(col, lensed(0, s, split, tn, tf), cover);
    }
  }

  // The colour (waveBand).
  float d = w.d, time = F(5), glow = F(11), rim = F(13);
  vec2 c = p - uSize * 0.5;
  float inset = max(-edgeSDF(c, uSize * 0.5, uCorner), 0.0);
  bool nearEdge = rim > 0.0 && inset < max(uRimWidth * 2.2 * (1.0 + 1.9 * uUneven), uHairW * 0.5 + 0.75);
  if (glow <= 0.0 && !nearEdge) {
    fragColor = vec4((col + dither(px) / 255.0) * own, own) * clear;
    return;
  }
  bool ring = F(15) > 0.5;
  float turn = atan(w.q.y, w.q.x);
  float along = w.q.x * 0.0068;
  float lobes = ring
    ? 0.5 + 0.5 * sin(2.0 * turn + time * 1.4) * cos(turn - time * 0.7 + 1.2)
    : 0.5 + 0.5 * sin(along * 1.3 + time * 1.4) * cos(along * 0.6 - time * 0.7 + 1.2);
  float bandA = 0.0;
  if (glow > 0.0 && d < uLead) {
    if (d >= 0.0) {
      float k = 1.0 - d / uLead;
      bandA = k * k * k * (k * (k * 6.0 - 15.0) + 10.0);
    } else {
      bandA = pow(1.0 - clamp(-d / (uTail * mix(0.6, 1.3, lobes)), 0.0, 1.0), 2.3);
    }
    bandA *= glow * uStrength * mix(0.6, 1.0, exp(-inset / 140.0)) * held;
  }
  float aroundA = atan(c.y / uSize.y, c.x / uSize.x);
  float rimA = 0.0;
  float hairA = 0.0;
  float shimmer = 0.5;
  if (nearEdge) {
    vec2 edge = perimeterAt(c, uSize * 0.5, uCorner);
    float thickness = 1.0;
    if (uUneven > 0.0) thickness = max(1.0 + (rimThickness(edge.x, edge.y) - 1.0) * uUneven, 0.04);
    float hk = inset / (uRimWidth * thickness);
    float hug = exp(-hk * hk);
    float reached = 1.0 - smoothstep(-uLead * 0.7, uLead * 0.5, d);
    float kept = smoothstep(-uRimSoftness, uRimSoftness, d + (F(3) - F(12)) / w.g);
    shimmer = 0.5 + 0.5 * sin(time * 3.4 - edge.x / edge.y * 4.0 * PI);
    rimA = hug * reached * kept * rim * mix(1.0, 0.7 + 0.3 * shimmer, uPulse);
    if (uHairW > 0.0) {
      float line = 1.0 - smoothstep(uHairW * 0.5, uHairW * 0.5 + 0.75, inset);
      float hairKept = smoothstep(-uRimSoftness, uRimSoftness, d + (F(3) - F(18)) / w.g);
      hairA = line * reached * hairKept * rim * uHairO
        * mix(0.5, 1.0, smoothstep(0.1, 1.5, thickness))
        * mix(1.0, 0.55 + 0.45 * shimmer, uPulse);
    }
  }
  float a = 1.0 - (1.0 - bandA) * (1.0 - rimA);
  float total = 1.0 - (1.0 - a) * (1.0 - hairA);
  if (total <= 0.0005) {
    fragColor = vec4((col + dither(px) / 255.0) * own, own) * clear;
    return;
  }
  float flow = 0.62 + (ring ? turn / (2.0 * PI) : along * 0.2) + time * 0.13 + d * 0.0015 + (ring ? 0.0 : 0.05 * sin(w.q.y * 0.009 + time));
  vec3 lab = paletteAt(flow);
  lab = mix(lab, uAhead, 0.5 * exp(-pow((d - 30.0) / 50.0, 2.0)));
  lab = mix(lab, uBehind, 0.5 * exp(-pow((d + 84.0) / 72.0, 2.0)));
  lab.yz *= 1.22;
  lab = mix(lab, vec3(0.99, 0.0, 0.0), 0.7 * exp(-pow((d + 8.0) / 26.0, 2.0)));
  vec3 rimLab = paletteAt(aroundA / (2.0 * PI) + time * (0.12 + 0.25 * uPulse) + inset * 0.0012);
  rimLab.yz *= 1.1;
  lab = mix(lab, rimLab, rimA / (rimA + bandA + 1e-4));
  vec3 rgb = oklabToSRGB(lab);
  if (hairA > 0.0) {
    vec3 hair = mix(oklabToSRGB(rimLab), vec3(1.0), uHairWhite * (0.5 + 0.5 * shimmer));
    rgb = (rgb * a * (1.0 - hairA) + hair * hairA) / total;
  }
  float noise = dither(px) * 2.0 / 255.0;
  // The colour over the screens, premultiplied: it lies as well over the page where the canvas is clear.
  float over = clamp(total + noise, 0.0, 1.0);
  fragColor = vec4(col * own * (1.0 - over) + clamp(rgb + noise, 0.0, 1.0) * over, 1.0 - (1.0 - own) * (1.0 - over)) * clear;
}
