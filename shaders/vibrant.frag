// GlassVibrantText: text inked from what lies behind it. A backdrop filter over the text's box:
// outside the glyphs the backdrop passes through; inside them the ink is dark over a light
// backdrop and light over a dark one (judged from the backdrop around each pixel, a little
// blurred so a letter is not split by fine detail), and takes some of the backdrop's own colour,
// as Apple's vibrant labels do.
//
// The pass corner (uPass) and the screen's place in the texture work as in liquid_glass.frag.

#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uSize;
uniform sampler2D uTexture;
// The pass's corner on screen; the glyphs' box's corner on screen and its size (physical px);
// how far (px) around a pixel the backdrop is judged.
uniform vec4 uPassOrigin;
uniform vec4 uBox;
// The ink over a dark backdrop (rgb) and its strength (a); the same over a light one.
uniform vec4 uLight;
uniform vec4 uDark;
// How much of the backdrop's colour the ink takes (0–1); where the change from one ink to the
// other lies, in the backdrop's luminance, and how soft it is.
uniform vec4 uTune;
// The glyphs, white on clear, at the box's size.
uniform sampler2D uMask;

out vec4 fragColor;

vec2 gShift;

vec4 back(vec2 p) {
  return texture(uTexture, clamp(p + gShift, vec2(0.5), uSize - 0.5) / uSize);
}

float lum(vec3 c) {
  return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void main() {
  vec2 here = uPassOrigin.xy + gl_FragCoord.xy;
  gShift = FlutterFragCoord().xy - here;
  vec4 b = back(here);
  vec2 m = (here - uBox.xy) / uBox.zw;
  float a = 0.0;
  if (m.x >= 0.0 && m.y >= 0.0 && m.x <= 1.0 && m.y <= 1.0) a = texture(uMask, m).a;
  if (a <= 0.0) {
    fragColor = b;
    return;
  }
  // The backdrop around: five reads in a cross.
  float o = uPassOrigin.z;
  vec3 around = (b.rgb + back(here + vec2(o, 0.0)).rgb + back(here - vec2(o, 0.0)).rgb + back(here + vec2(0.0, o)).rgb + back(here - vec2(0.0, o)).rgb) * 0.2;
  float l = lum(around);
  float t = smoothstep(uTune.y - uTune.z, uTune.y + uTune.z, l);
  // Over light, dark ink deepened from the backdrop's own colour; over dark, light ink lifted
  // from it.
  vec3 hue = around / max(max(around.r, max(around.g, around.b)), 1e-3);
  vec3 dark = mix(uDark.rgb, uDark.rgb + hue * 0.28, uTune.x);
  vec3 light = mix(uLight.rgb, mix(uLight.rgb, hue, 0.22), uTune.x);
  vec3 ink = mix(light, dark, t);
  float s = mix(uLight.a, uDark.a, t) * a;
  fragColor = vec4(mix(b.rgb, ink, s), mix(b.a, 1.0, s));
}
