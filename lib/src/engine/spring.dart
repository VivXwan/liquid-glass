import 'dart:math' as math;

import 'constants.dart';

/// A damped spring's state (engine.ts `Spring`).
class Spring {
  Spring([this.x = 0]);
  double x;
  double v = 0;

  /// Advances the spring towards [target] by [dt] seconds, exactly as engine.ts
  /// `stepSpring` does. Returns true while it still moves.
  bool step(double target, SpringSpec spec, double dt) {
    final omega = spec.omega, zeta = spec.zeta;
    final d = x - target;
    if (zeta > 0.9995) {
      final b = v + omega * d;
      final e = math.exp(-omega * dt);
      x = target + (d + b * dt) * e;
      v = (v - omega * b * dt) * e;
    } else {
      final wd = omega * math.sqrt(1 - zeta * zeta);
      final b = (v + zeta * omega * d) / wd;
      final e = math.exp(-zeta * omega * dt);
      final c = math.cos(wd * dt);
      final s = math.sin(wd * dt);
      final nx = (d * c + b * s) * e;
      x = target + nx;
      v = e * wd * (b * c - d * s) - zeta * omega * nx;
    }
    // Thresholds scale with the target so pixel springs do not idle on an invisible tail.
    final scale = math.max(1.0, target.abs());
    final settled = (x - target).abs() < 5e-4 * scale && v.abs() < 0.005 * scale;
    if (settled) {
      x = target;
      v = 0;
    }
    return !settled;
  }

  void snap(double value) {
    x = value;
    v = 0;
  }
}

double lerp(double a, double b, double t) => a + (b - a) * t;
double clamp01(double v, [double a = 0, double b = 1]) => math.max(a, math.min(b, v));
double smooth(double a, double b, double v) {
  final t = clamp01((v - a) / (b - a));
  return t * t * (3 - 2 * t);
}

/// A rubber band (engine.ts `rubberBand`): a short pull follows almost one to one, a long one
/// nears `limit` and never reaches it.
double rubberBand(double offset, double limit, [double resistance = 0.55]) {
  if (!(limit > 0)) return 0;
  return offset.sign * limit * (1 - 1 / ((offset.abs() * resistance) / limit + 1));
}
