// glass_wave — the timeline of the wave that a sweep turns a page behind: where its front, its
// colour, its edges and its particles are at each moment.
//
// Not ours: ported from Distortion Waves 0.1.0 by Jakub Antalik (libraries.dev/waves),
// github.com/Jakubantalik/Libraries.dev, packages/distortion-waves/src/model.ts, as the liquid-glass
// kit carries it (glass-wave-model.ts). Only the language is changed. It is driven by
// glass_sweep.dart.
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

// Everything on screen is a pure function of one progress number. Lengths are in points, times in
// seconds.

import 'dart:math' as math;
import 'dart:typed_data';

/// What a wave is: a front up from the bottom, one across from the left, or a ring.
enum GlassWaveType { vertical, horizontal, center }

/// A colour as the wave takes it: 0–255 a channel.
typedef WaveRgb = (double, double, double);

/// The wave's colours: those on the front, and the fringes riding ahead of it and trailing it.
class GlassWavePalette {
  const GlassWavePalette({required this.colors, required this.ahead, required this.behind});
  final List<WaveRgb> colors;
  final WaveRgb ahead, behind;
}

/// The wave's numbers (DistortionWaveStyle). Lengths in points, times in seconds.
class GlassWaveStyle {
  GlassWaveStyle._(this.type);
  final GlassWaveType type;
  // Timing
  double anticipation = 0.5, travel = 2.28, launchGap = 0, linger = -0.35, rimFade = 3.03, returnSpeed = 1.45;
  /// The front's travel curve, as a CSS cubic-bezier.
  double easeX1 = 0.22, easeY1 = 1, easeX2 = 0.36, easeY2 = 1;
  // Gravity
  double pull = 24, inhale = 56, gatherGlow = 0.33, gatherDots = 1;
  // Swell
  double amplitude = 34, lensWidth = 150, aberration = 0.78, swell = 22;
  // Progressive blur
  double blur = 18, blurAhead = 90, blurBehind = 240;
  // Colour on the front
  double lead = 130, tail = 300, strength = 0.92;
  // Colour on the edges
  double rimWidth = 14, rimUnevenness = 1, rimStrength = 0.82, rimSoftness = 343, cornerRadius = 62, rimPulse = 0.6;
  double hairlineWidth = 1.5, hairlineOpacity = 0.9, hairlineWhite = 0.95, hairlineLinger = 0.47, hairlineFade = 3;
  // Touch
  double orientation = 0.5;
  // Particles
  double particleCount = 64, particleSize = 1.8, particleReach = 150, particleFlight = 30, particleGap = 24, particleLife = 2.19, particleSpread = 1;
  // Colour
  GlassWavePalette palette = glassWaveColorful;

  /// The tuned defaults for a type (DistortionWaveStyle(type:)).
  factory GlassWaveStyle.of(GlassWaveType type) {
    final s = GlassWaveStyle._(type);
    if (type != GlassWaveType.center) return s;
    return s
      ..anticipation = 0.25
      ..travel = 3.43
      ..rimFade = 2.51
      ..hairlineLinger = 0.96
      ..strength = 0.6
      ..rimStrength = 0.6
      ..aberration = 0
      ..gatherGlow = 0
      ..gatherDots = 0
      ..particleCount = 89
      ..particleLife = 3.93
      ..particleSpread = 0.64
      ..palette = glassWaveGreen
      ..cornerRadius = 48
      ..pull = 14.4
      ..inhale = 33.6
      ..amplitude = 20.4
      ..lensWidth = 90
      ..swell = 13.2
      ..blur = 10.8
      ..blurAhead = 54
      ..blurBehind = 144
      ..lead = 78
      ..tail = 180
      ..rimSoftness = 205.8
      ..particleReach = 90
      ..particleFlight = 18
      ..particleGap = 11;
  }

  /// Seconds for the whole of it: by then the swell has settled, the edges have cleared and the
  /// last dot has faded.
  double get duration => anticipation + [travel * 0.6, linger + rimFade, linger + hairlineLinger + hairlineFade, particleLife].reduce(math.max);
}

const glassWaveColorful = GlassWavePalette(
  colors: [(255, 201, 21), (126, 196, 255), (180, 40, 230), (235, 100, 160), (255, 176, 122), (154, 160, 255), (127, 217, 238)],
  ahead: (255, 122, 182),
  behind: (90, 190, 255),
);
const glassWaveGreen = GlassWavePalette(
  colors: [(53, 186, 0), (140, 235, 90), (0, 196, 110), (190, 250, 130), (40, 160, 60), (110, 225, 160), (90, 210, 40)],
  ahead: (196, 255, 120),
  behind: (0, 150, 70),
);

/// CSS cubic-bezier(), solved by halving as the Swift easing does.
double Function(double) waveBezier(double x1, double y1, double x2, double y2) {
  double b(double s, double a, double c) {
    final r = 1 - s;
    return 3 * r * r * s * a + 3 * r * s * s * c + s * s * s;
  }

  return (x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 24; i++) {
      final s = (lo + hi) / 2;
      if (b(s, x1, x2) < x) {
        lo = s;
      } else {
        hi = s;
      }
    }
    return b((lo + hi) / 2, y1, y2);
  };
}

final _easing = waveBezier(0.22, 1, 0.36, 1);
final _rimEasing = waveBezier(0.42, 0, 0.58, 1);
List<double> _curve = [0.22, 1, 0.36, 1];
double Function(double) _curveFn = _easing;

double Function(double) _frontEasing(GlassWaveStyle s) {
  final (a, b, c, d) = (s.easeX1, s.easeY1, s.easeX2, s.easeY2);
  if (a == 0.22 && b == 1 && c == 0.36 && d == 1) return _easing;
  if (a != _curve[0] || b != _curve[1] || c != _curve[2] || d != _curve[3]) {
    _curve = [a, b, c, d];
    _curveFn = waveBezier(a.clamp(0, 1), b, c.clamp(0, 1), d);
  }
  return _curveFn;
}

double waveSmooth(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// A box, in points.
typedef WaveRect = ({double x, double y, double w, double h});

/// Where the wave is at one moment (WaveFront).
class GlassWaveFront {
  double ox = 0, oy = 0, tilt = 0, spine = 0, radius = 0, moved = 0, squash = 1, time = 0, energy = 0, swell = 0;
  double width = 0, height = 0, gravity = 0, glow = 0, clearRadius = 0, hairClearRadius = 0, rim = 0, sparkle = 0, flying = 0, hold = 0;
  bool launched = false, hasCleared = false, ring = false, sideways = false;
}

/// How far ahead of the front its colour and lens are drawn: the old page is cut this far behind it.
const double glassWaveCoverZone = 60;
const double _arcSquash = 1.4, _release = 0.22, _gatheredGlow = 0.5, _overshoot = 100, _maxTilt = 0.45, _settleStart = 0.2, _settleEnd = 0.55;

/// Fills [out] with where the wave is at [progress], 0–1 of its duration (WaveFront.init).
GlassWaveFront glassWaveFront(double progress, WaveRect source, double width, double height, GlassWaveStyle style, GlassWaveFront out, {(double, double)? focus}) {
  final dur = style.duration;
  final t = progress.clamp(0.0, 1.0) * dur;
  final sinceLaunch = t - style.anticipation;
  final gathered = waveSmooth(0, math.max(style.anticipation, 0.001), t);
  final x = (sinceLaunch / style.travel).clamp(0.0, 1.0);
  final moved = _frontEasing(style)(x);

  final ring = style.type == GlassWaveType.center;
  final sideways = style.type == GlassWaveType.horizontal;
  final fullSquash = ring ? 1.0 : _arcSquash;
  final midX = source.x + source.w / 2;
  final midY = source.y + source.h / 2;
  final startRadius = math.min(source.w, source.h) / 2;
  final length = sideways ? source.h : source.w;
  final startSpine = ring ? 0.0 : math.max(0.0, length / 2 - startRadius);
  final turned = sideways ? math.pi / 2 : 0.0;
  final ax = math.cos(turned);
  final ay = math.sin(turned);

  var lean = 0.0;
  if (!ring && focus != null) {
    final off = sideways ? focus.$2 - midY : focus.$1 - midX;
    lean = (off / math.max(length / 2, 1)).clamp(-1.0, 1.0);
  }
  final fullShift = lean * length / 2 * style.orientation;
  final fullLean = lean * style.orientation * _maxTilt;
  final fullTilt = turned + fullLean;
  final opening = waveSmooth(0, 0.45, moved);

  final cs = math.cos(fullTilt);
  final sn = math.sin(fullTilt);
  var reach = 0.0;
  // The four corners of the area.
  for (var i = 0; i < 4; i++) {
    final dx = (i & 1 != 0 ? width : 0) - midX - fullShift * ax;
    final dy = (i & 2 != 0 ? height : 0) - midY - fullShift * ay;
    reach = math.max(reach, _hypot((cs * dx + sn * dy) * fullSquash, -sn * dx + cs * dy));
  }
  final crossed = reach + (style.swell + glassWaveCoverZone) * fullSquash;
  final settling = 1 - waveSmooth(_settleStart, _settleEnd, x);
  final launchRadius = startRadius + math.max(style.launchGap, 0);
  final radius = sinceLaunch < 0 ? launchRadius + style.inhale * (1 - gathered) : launchRadius + (crossed + _overshoot - launchRadius) * moved;
  final gatheredGlow = math.min(_gatheredGlow * math.max(style.gatherGlow, 0), 1.0);
  final clearStart = startRadius - style.rimSoftness;
  final clearEnd = reach + (style.rimSoftness + style.swell) * fullSquash;
  final f = out;
  // The lean toward the press is in place as the front leaves the source: it turns in over the
  // first tenth of the move, not while the front opens.
  final facing = waveSmooth(0, 0.1, moved);
  f.ox = midX + fullShift * facing * ax;
  f.oy = midY + fullShift * facing * ay;
  f.tilt = turned + fullLean * facing;
  f.spine = startSpine * (1 - opening);
  f.radius = radius;
  f.moved = moved;
  f.squash = 1 + (fullSquash - 1) * waveSmooth(0, 0.5, moved);
  f.time = t;
  f.energy = waveSmooth(0, 0.05, x) * settling;
  f.swell = style.swell * waveSmooth(0, 0.3, moved);
  f.width = width;
  f.height = height;
  f.gravity = style.pull * gathered * (1 - waveSmooth(0, _release, sinceLaunch));
  f.glow = sinceLaunch < 0 ? gatheredGlow * gathered : (gatheredGlow + (1 - gatheredGlow) * waveSmooth(0, 0.07, x)) * settling;
  f.clearRadius = clearStart + (clearEnd - clearStart) * _rimEasing((sinceLaunch - style.linger) / math.max(style.rimFade, 0.01));
  f.hairClearRadius = clearStart + (clearEnd - clearStart) * _rimEasing((sinceLaunch - style.linger - style.hairlineLinger) / math.max(style.hairlineFade, 0.01));
  f.rim = style.rimStrength * waveSmooth(0, 0.1, x) * (1 - waveSmooth(0.9, 1, t / dur));
  f.sparkle = waveSmooth(0, math.max(style.anticipation, 0.001) * 0.35, t);
  f.flying = math.max(sinceLaunch, 0);
  f.launched = sinceLaunch > 0;
  f.hasCleared = radius > crossed;
  f.ring = ring;
  f.sideways = sideways;
  f.hold = ring ? startRadius : 0;
  return f;
}

double _hypot(double a, double b) => math.sqrt(a * a + b * b);

/// How many lumps the edges' colour has (WaveRim.lumps).
const int glassWaveLumps = 7;
final _lumpBuffer = Float32List(glassWaveLumps * 3);
double _lumpHash(int i, double a, double b) {
  final v = math.sin(i * a + b) * 43758.5453;
  return v - v.floorToDouble();
}

/// The lumps on the edges: centre, length and depth of each, flattened. Fills and returns a
/// shared buffer: read it before the next call.
Float32List glassWaveRimLumps(double time, double width, double height, double cornerRadius, double pulse) {
  final ex = math.max(width / 2 - cornerRadius, 0.0);
  final ey = math.max(height / 2 - cornerRadius, 0.0);
  final perimeter = 4 * (ex + ey + 0.5 * math.pi * cornerRadius);
  final out = _lumpBuffer;
  for (var i = 0; i < glassWaveLumps; i++) {
    final a = _lumpHash(i, 12.9898, 1.3);
    final b = _lumpHash(i, 78.233, 4.1);
    final c = _lumpHash(i, 39.425, 2.7);
    final centre = perimeter * (i + 0.35 * a) / glassWaveLumps + time * (-22 + 44 * b) * (1 + 2 * pulse);
    final length = perimeter / glassWaveLumps * (0.2 + 0.25 * c);
    final breath = (0.25 + 0.3 * pulse) * math.sin(time * (1.1 + 1.2 * a) * (1 + pulse) + i * 2.4);
    out[i * 3] = centre;
    out[i * 3 + 1] = length;
    out[i * 3 + 2] = (0.2 + 2.6 * b) * (1 + breath);
  }
  return out;
}

// ── Particles (WaveParticle) ──

const double _fan = 0.22, _bow = 0.3;
double _pHash(int i, int n, double salt) {
  final v = math.sin(i * 12.9898 + n * 78.233 + salt * 37.719) * 43758.5453;
  return v - v.floorToDouble();
}

/// One speck of light the wave throws out ahead of it.
class GlassWaveParticle {
  GlassWaveParticle._({
    required this.index,
    required this.column,
    required this.heading,
    required this.pace,
    required this.drift,
    required this.sway,
    required this.swayRate,
    required this.twinkleRate,
    required this.phase,
    required this.life,
    required this.size,
    required this.brightness,
    required this.hop,
    required this.hopOffset,
  });
  final int index;
  final double column, heading, pace, drift, sway, swayRate, twinkleRate, phase, life, size, brightness, hop, hopOffset;
}

List<GlassWaveParticle> glassWaveParticles(GlassWaveStyle style) => [
      for (var k = 0; k < style.particleCount.round(); k++)
        () {
          final i = k + 1;
          double scatter(double step) => (i * step) % 1;
          final small = scatter(0.5497004779);
          return GlassWaveParticle._(
            index: i,
            column: (scatter(0.7548776662) * 2 - 1) * 0.92,
            heading: scatter(0.7548776662) * 2 * math.pi,
            pace: 0.35 + 0.72 * math.sqrt(scatter(0.8191725134)),
            drift: 15 + 50 * scatter(0.6710436067),
            sway: 3 + 11 * scatter(0.4142135624),
            swayRate: 2.5 + 3.5 * scatter(0.7320508076),
            twinkleRate: 8 + 12 * scatter(0.2360679775),
            phase: scatter(0.6180339887) * 2 * math.pi,
            life: style.particleLife * (0.4 + 0.6 * scatter(0.6457513111)),
            size: style.particleSize * (0.55 + 0.45 * small * small),
            brightness: 0.3 + 0.7 * scatter(0.6055512755),
            hop: 0.16 + 0.14 * scatter(0.1231056256),
            hopOffset: scatter(0.472135955),
          );
        }(),
    ];

/// A particle's place (points) and opacity at this point of the wave.
(double, double, double) glassWaveParticleAt(GlassWaveParticle p, GlassWaveFront front, WaveRect source, GlassWaveStyle style) {
  final twinkle = 0.5 + 0.5 * math.sin(front.time * p.twinkleRate + p.phase);
  final glint = p.brightness * (0.7 + 0.3 * twinkle);
  final spread = style.particleSpread.clamp(0.0, 1.0);
  final midX = source.x + source.w / 2;
  final midY = source.y + source.h / 2;
  if (!front.launched) {
    final hops = front.time / p.hop + p.hopOffset;
    final count = hops.floor();
    final along = hops - count;
    final hopping = waveSmooth(0, 0.25, along) * (1 - waveSmooth(0.55, 1, along));
    final ending = 1 - waveSmooth(style.anticipation * 0.75, style.anticipation, front.time);
    final a = front.sparkle * hopping * ending * glint * style.gatherDots;
    if (front.ring) {
      final angle = _pHash(p.index, count, 1) * 2 * math.pi;
      final nearest = math.min(source.w, source.h) / 2 + style.particleGap + style.particleFlight;
      final away = nearest + math.max(style.particleReach - nearest, 0) * _pHash(p.index, count, 2);
      final d = away - style.particleFlight * along * along;
      return (midX + math.cos(angle) * d, midY + math.sin(angle) * d, a);
    }
    final half = (front.sideways ? source.h : source.w) / 2;
    final face = (front.sideways ? source.w : source.h) / 2;
    final x = (_pHash(p.index, count, 1) * 2 - 1) * (half + 24);
    final nearest = style.particleGap + style.particleFlight;
    final away = nearest + math.max(style.particleReach - nearest, 0) * _pHash(p.index, count, 2);
    final corner = math.min(source.w, source.h) / 2;
    // From `far` off the source's face to the face itself: `x` along its long side, kept off the
    // rounded ends where it lands.
    final far = face + away;
    final landing = x.clamp(-half + corner, half - corner);
    final startX = front.sideways ? midX + far : midX + x;
    final startY = front.sideways ? midY + x : midY - far;
    final dx = (front.sideways ? midX + face : midX + landing) - startX;
    final dy = (front.sideways ? midY + landing : midY - face) - startY;
    final len = math.max(_hypot(dx, dy), 1.0);
    final travelled = style.particleFlight * along * along;
    return (startX + dx / len * travelled, startY + dy / len * travelled, a);
  }
  final burning = 1 - waveSmooth(p.life * 0.55, p.life, front.flying);
  final a = burning * glint;
  final swaying = p.sway * math.sin(p.swayRate * front.flying + p.phase) * math.min(front.flying / 0.25, 1);
  if (front.ring) {
    final edge = math.min(source.w, source.h) / 2;
    final d = edge + ((front.radius - edge) * p.pace + p.drift * front.flying) * spread;
    final dx = math.cos(p.heading);
    final dy = math.sin(p.heading);
    return (front.ox + dx * d - dy * swaying, front.oy + dy * d + dx * swaying, a);
  }
  final start = math.min(source.w, source.h) / 2;
  final widening = 1 + _fan * front.moved * p.pace * spread;
  final xx = p.column * (front.sideways ? source.h : source.w) / 2 * widening + swaying;
  final h = (start + (front.radius - start) * p.pace * spread) * (1 - _bow * p.column * p.column) + p.drift * front.flying * spread;
  final cs = math.cos(front.tilt);
  final sn = math.sin(front.tilt);
  return (front.ox + cs * xx + sn * h, front.oy + sn * xx - cs * h, a);
}

// ── Colour ──

/// A colour in Oklab, as the shader mixes them.
(double, double, double) glassWaveOklab(WaveRgb c) {
  double lin(double v) {
    final x = v / 255;
    return x <= 0.04045 ? x / 12.92 : math.pow((x + 0.055) / 1.055, 2.4).toDouble();
  }

  final (r, g, b) = (lin(c.$1), lin(c.$2), lin(c.$3));
  double cbrt(double v) => v < 0 ? -math.pow(-v, 1 / 3).toDouble() : math.pow(v, 1 / 3).toDouble();
  final l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return (
    0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
  );
}
