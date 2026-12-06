import 'dart:math' as math;
import 'dart:ui';

import 'constants.dart';
import 'glass_lens.dart';
import 'spring.dart';

/// The light of a press (GLOW, engine.ts `flash` and `flashOf`): it comes up where the press
/// landed, holds a moment and fades as it spreads. A choice pressed in a surface takes the same
/// light with GLOW's `select` values, measured in the choice's height; a halo lets it spill past
/// the edge. Its owner says each frame whether something still holds it ([step]'s `held`).
class GlassFlash {
  final glow = Spring();
  final spread = Spring();
  double _level = 0;
  double _hold = 0;
  Offset _at = Offset.zero;
  double _small = 0;
  double _height = 0;
  bool _choice = false;
  bool _halo = false;

  /// Whether it is out (nothing to draw).
  bool get out => glow.x <= 0.004;

  /// Lets light in at [at] (from the glass's centre) on glass [size] large. Presses that land
  /// before the last has faded add up. [choice]: the height of a choice pressed in this surface,
  /// whose soft light it is. [halo]: it spills past the edge.
  void flash(Offset at, Size size, {double? choice, bool halo = false}) {
    // A light that is still bright keeps spreading from where it is: only a fresh one starts small.
    if (glow.x < 0.08) spread.snap(0);
    _at = at;
    _choice = choice != null;
    _halo = halo;
    _height = choice ?? size.height;
    // (A surface takes the wide set of values, whatever its own shape.)
    _small = choice != null ? 0 : 1 - smooth(2, 2.4, size.width / math.max(_height, 1));
    final tune = GlowTune.mixed(_small);
    _level = math.min(math.max(glow.x, 0) + (choice != null ? tune.select : 1), tune.stack);
    _hold = tune.hold;
  }

  /// Advances it by [dt]; [held]: a pointer or a key still holds it up. True while it moves.
  bool step(double dt, {bool held = false}) {
    final tune = GlowTune.mixed(_small);
    final lit = held || _hold > 0;
    final holding = _hold > 0;
    _hold = math.max(0, _hold - dt);
    final a = glow.step(lit ? _level : 0, SpringSpec(lit ? tune.riseSpeed : tune.fadeSpeed, 1), dt);
    final b = spread.step(lit || glow.x > 0.004 ? 1 : 0, SpringSpec(tune.spreadSpeed, 1), dt);
    return holding || a || (b && glow.x > 0.004);
  }

  /// Out at once (reduced motion).
  void snapOut() {
    glow.snap(0);
    spread.snap(0);
    _hold = 0;
  }

  /// The light as the lens takes it this frame, or none. A canvas scaled by [s] with its glass
  /// divides the place by it (the light is measured on the host).
  GlassGlow? now([double s = 1]) {
    if (out) return null;
    final tune = GlowTune.mixed(_small);
    final far = clamp01(spread.x);
    return GlassGlow(
      x: _at.dx / s,
      y: _at.dy / s,
      r: _height * (_choice ? tune.selectReach + tune.selectSpread * far : tune.reach + tune.spread * far),
      amount: math.max(0, glow.x) * tune.amount,
      halo: _halo ? GlassHalo(amount: tune.halo) : null,
    );
  }
}
