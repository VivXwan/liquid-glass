// Control lens — a Flutter port of the glass pass of Liquid Glass UI's controls (Slider, Switch,
// Checkbox: https://github.com/bilalgursen/liquid-glass,
// src/components/liquid-glass/controls/glass/runtime.ts, FRAGMENT, itself the hero slider's glass
// pass), MIT, Copyright (c) 2026 Bilal Abdullah Gürşen. See THIRD_PARTY_NOTICES.md.
//
// The constants and the order of operations are the original's. What changed, and why:
//  * The original draws its own picture of what lies beneath the control (uBack) and paints the
//    result on a canvas of its own; here a backdrop filter reads the real pixels behind the
//    control's canvas, clamped to that canvas as the original's picture is, and hands back the
//    whole of it: the glass inside the lens, the backdrop under its shadow outside.
//  * No mipmaps: a mip level is a small box of taps, as in liquid_glass.frag (backdropLod).
//  * No fwidth: the edge's antialiasing width is one device px (uDevicePx), which is what
//    fwidth(dist) is on an undistorted distance field.
//  * The front layer (uFront) is Flutter widgets painted over the canvas.
//  * Coordinates are y-down, the backdrop's too.
//  * Metal has 31 buffer slots: the values are packed into vec4s, and keep their names as macros.

#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uSize;
uniform sampler2D uTexture;

uniform vec4 uA; // canvas origin (physical px), physical px per design unit, design units per physical px
uniform vec4 uB; // centre, half size (design units)
uniform vec4 uC; // radius, bevel, refract, magnify
uniform vec4 uD; // dispersion, blur at the centre, at the edge, blur shift (mip levels)
uniform vec4 uE; // frost, rim, caustic, inner shading
uniform vec4 uF; // top reflection, shadow opacity, softness, offset
uniform vec4 uG; // stretch, shift x, lens on
uniform vec4 uH; // frost centre colour, light mix
uniform vec4 uI; // frost edge colour
uniform vec4 uJ; // surface colour
uniform vec4 uK; // light direction, canvas size (physical px)
uniform vec4 uLight; // pointer light: centre from the lens centre, radius (design units), amount
uniform vec4 uL; // the corner of the glass's own pass on screen (physical px; see liquid_glass.frag)

#define uOrigin uA.xy
#define uUnit uA.z
#define uDevicePx uA.w
#define uCenter uB.xy
#define uHalf uB.zw
#define uRadius uC.x
#define uBevel uC.y
#define uRefract uC.z
#define uMag uC.w
#define uDisp uD.x
#define uBlurC uD.y
#define uBlurE uD.z
#define uBlurShift uD.w
#define uFrost uE.x
#define uRim uE.y
#define uCaustic uE.z
#define uInner uE.w
#define uTopRefl uF.x
#define uShOp uF.y
#define uShSoft uF.z
#define uShOff uF.w
#define uStretch uG.xy
#define uShift vec2(uG.z, 0.0)
#define uLensOn uG.w
#define uFrostCenter uH.rgb
#define uLightMix uH.w
#define uFrostEdge uI.rgb
#define uSurface uJ.rgb
#define uLightDir uK.xy
#define uCanvas uK.zw
#define uPass uL.xy

out vec4 fragColor;

// Where the screen lies in the backdrop texture (set in main; see liquid_glass.frag).
vec2 gShift;

// A point of the control's canvas (physical px from its top-left) in the backdrop, kept inside
// the canvas as the original's picture of it is.
vec3 sampleAt(vec2 c) {
  vec2 p = uOrigin + clamp(c, uCanvas * 0.0005, uCanvas * 0.9995);
  vec4 t = texture(uTexture, clamp(p + gShift, vec2(0.5), uSize - 0.5) / uSize);
  return t.rgb + (1.0 - t.a) * uSurface;
}
// Mip level `lod` of a device-resolution picture: the average of a box 2^lod device px wide.
vec3 backLod(vec2 c, float lod) {
  if (lod < 0.05) return sampleAt(c);
  float o = exp2(lod) * 0.25;
  return (sampleAt(c + vec2(-o, -o)) + sampleAt(c + vec2(o, -o)) + sampleAt(c + vec2(-o, o)) + sampleAt(c + vec2(o, o))) * 0.25;
}
float box(vec2 q) {
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - uRadius;
}
// The bevel's height: 0 at the rim, 1 across the flat middle (centre flatness 1.4).
float heightAt(vec2 local) {
  vec2 q = abs(local) - uHalf + vec2(uRadius);
  return sqrt(1.0 - pow(1.0 - pow(clamp(-box(q) / uBevel, 0.0, 1.0), 0.7142857142857143), 2.0));
}

void main() {
  vec2 here = uPass + gl_FragCoord.xy;
  gShift = FlutterFragCoord().xy - here;
  vec2 px = here - uOrigin;
  vec2 p = px / uUnit;
  vec3 base = sampleAt(px);

  // The lens: this pixel from its centre, and how far outside its edge (negative inside).
  vec2 local = (p - uCenter) / uStretch;
  float dist = box(abs(local) - uHalf + vec2(uRadius));

  // Surface normal from the bevel height field.
  float h = heightAt(local);
  float hx = heightAt(local + vec2(1.25, 0.0));
  float hy = heightAt(local + vec2(0.0, 1.25));
  vec3 normal = normalize(vec3(-((vec2(hx - h, hy - h) / 1.25) * 42.0), 1.0));
  float depth = clamp(1.0 - h, 0.0, 1.0);
  float edge = smoothstep(uBevel * 0.35, 0.0, -dist);
  float dx = box(abs(local + vec2(1.25, 0.0)) - uHalf + vec2(uRadius));
  float dy = box(abs(local + vec2(0.0, 1.25)) - uHalf + vec2(uRadius));
  vec2 sdfDir = normalize(vec2(dx - dist, dy - dist));

  // Refraction with chromatic dispersion.
  vec2 refr = -(sdfDir * uRefract * pow(edge, 1.6));
  vec2 origin = uCenter + uShift;
  vec2 magnified = local * (1.0 / (uMag * h + 1.0));
  float disp = uDisp * 0.35;
  float lod = max(mix(uBlurC, uBlurE, pow(edge, 1.3)) + uBlurShift, 0.0);
  vec3 glass = vec3(
    backLod((origin + magnified + refr * (disp + 1.0)) * uUnit, lod).r,
    backLod((origin + magnified + refr) * uUnit, lod).g,
    backLod((origin + magnified + refr * (1.0 - disp)) * uUnit, lod).b);

  // Top reflection.
  float nx = local.x / uHalf.x;
  glass *= pow(clamp(vec3(1.0) - vec3(1.0, 1.0, 0.72) * ((smoothstep(0.75, -0.05, local.y / uHalf.y) * (nx * -0.12 + 1.0) * uTopRefl) * 0.6 + 0.02), vec3(0.0), vec3(1.0)), vec3(0.45454545454545453));

  // Frosted resting state.
  glass = mix(glass, mix(uFrostCenter, uFrostEdge, pow(depth, 1.6)), uFrost);

  // Inner shading.
  float up = clamp(-sdfDir.y, 0.0, 1.0);
  float left = clamp(-sdfDir.x, 0.0, 1.0);
  float right = clamp(sdfDir.x, 0.0, 1.0);
  float down = clamp(sdfDir.y, 0.0, 1.0);
  glass *= pow(clamp(1.0 - smoothstep(uBevel * -0.19, uBevel * -0.024, dist) * (up + left * 0.6 + right * 0.3 + down * 0.15) * uInner * 2.2, 0.0, 1.0), 0.45454545454545453);
  glass *= pow(clamp(1.0 - smoothstep(uBevel * -0.73, uBevel * -0.13, dist) * left * uInner * 2.0, 0.0, 1.0), 0.45454545454545453);
  glass *= pow(clamp(1.0 - exp(-pow((dist + uBevel * 0.45) / (uBevel * 0.26), 2.0)) * (right * 0.9 + up * 0.5 + left * 0.4 + down * 0.3) * uInner * 1.5, 0.0, 1.0), 0.45454545454545453);

  // Rim light + fresnel, leaning a little toward the cursor while there is one.
  float lightCos = dot(sdfDir, uLightDir);
  float facing = clamp(lightCos, 0.0, 1.0);
  vec3 rimCol = mix(vec3(1.0), mix(vec3(0.82, 0.9, 1.08), vec3(1.2, 0.95, 0.78), smoothstep(0.1, -0.5, nx)), down * 0.6);
  float away = clamp(-lightCos, 0.0, 1.0);
  float lean = uLightMix * 0.4;
  rimCol = mix(rimCol, vec3(0.12, 0.6, 1.2), mix(left, away, lean) * 0.85);
  float rimW = max(uDevicePx * 1.1, 1.0);
  glass += rimCol * (smoothstep(rimW * 1.6, 0.0, abs(dist + rimW * 1.8))
      * mix(pow(right, 2.0) * exp(-pow(local.y / 30.0, 2.0)) * 0.9 + pow(down, 2.0) * 0.2 + pow(left, 2.0) * 0.55, pow(facing, 2.0) * 0.9 + pow(away, 2.0) * 0.55, lean) * uRim
      + pow(clamp(1.0 - normal.z, 0.0, 1.0), 6.0) * mix(right, facing, lean) * 0.02);

  // Caustic.
  glass += vec3(1.0, 0.92, 0.86) * (smoothstep(0.72, 0.98, depth) * down * uCaustic);

  // Pointer light: white laid over the glass, strongest under the pointer.
  glass = mix(glass, vec3(1.0), uLight.w * max(1.0 - length(p - uCenter - uLight.xy) / max(uLight.z, 0.001), 0.0));

  // The edge of the lens, one pixel soft.
  float aa = max(uDevicePx, 0.0001);
  float mask = smoothstep(aa, -aa, dist) * uLensOn;

  // Glass drop shadow (tight + ambient), kept close to the glass and faded at the canvas border.
  float near = box(abs(local - vec2(0.0, uShOff)) - uHalf + vec2(uRadius));
  float far = box(abs(local - vec2(0.0, uShOff * 1.6)) - uHalf + vec2(uRadius));
  float keep = pow(clamp(1.0 - clamp(((1.0 - smoothstep(-6.0, uShSoft, near)) * uShOp + (1.0 - smoothstep(-10.0, uShSoft * 1.5, far)) * uShOp)
      * (smoothstep(-0.1, 0.9, local.y / uHalf.y) * 0.92 + 0.08) * smoothstep(-4.0, 14.0, dist), 0.0, 0.85)
      * smoothstep(0.0, 14.0, min(min(px.x, px.y), min(uCanvas.x - px.x, uCanvas.y - px.y))) * uLensOn, 0.0, 1.0), 0.45454545454545453);

  // Outside the lens the backdrop under its shadow, inside it the glass.
  fragColor = vec4(mix(base * keep, clamp(glass, vec3(0.0), vec3(1.0)), mask), 1.0);
}
