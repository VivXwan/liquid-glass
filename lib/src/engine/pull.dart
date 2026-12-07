import 'dart:math' as math;
import 'dart:ui';

import 'constants.dart';
import 'spring.dart';

/// Glass a held pointer pulls after itself (engine.ts `PULL` and `stepPull`): it comes after the
/// pointer on a rubber band, stretches along the pull and thins across it, and swings back like
/// gel when let go. Shared by [GlassLayer] and a shut popup's control.
class GlassPull {
  final _x = Spring();
  final _y = Spring();
  _Hold? _by;
  double _driftX = 0, _driftY = 0;

  /// How far the glass has come after the pointer, and its stretch each way, this frame.
  Offset offset = Offset.zero;
  double sx = 1, sy = 1;

  /// The pointer holding the glass, if one is.
  int? get pointer => _by?.id;

  /// [pointer] pressed at [at] (on screen) on glass resting at [rest] (its centre), [size] its longer side.
  void hold(int pointer, Offset at, Offset rest, double size) {
    _by = _Hold(pointer, at, rest, size);
    _driftX = _driftY = 0;
  }

  /// The holding pointer is now at [at]; false for another pointer.
  bool move(int pointer, Offset at) {
    if (_by?.id != pointer) return false;
    _by!.now = at;
    return true;
  }

  /// The holding pointer let go (or is no longer wanted, for null).
  void release([int? pointer]) {
    if (pointer == null || _by?.id == pointer) _by = null;
  }

  /// Straight back to rest, as under reduced motion; true if that changed anything.
  bool reset() {
    _by = null;
    _x.snap(0);
    _y.snap(0);
    _driftX = _driftY = 0;
    final changed = offset != Offset.zero || sx != 1 || sy != 1;
    offset = Offset.zero;
    sx = sy = 1;
    return changed;
  }

  /// Advances the pull for glass [w] × [h] resting at [rest] now; true while it still moves.
  bool step(double dt, double w, double h, Offset? rest) {
    var sx = 1.0, sy = 1.0;
    var moving = false;
    final by = _by;
    if (by != null || _x.x != 0 || _y.x != 0 || _x.v != 0 || _y.v != 0 || _driftX != 0 || _driftY != 0) {
      w = math.max(w, 1);
      h = math.max(h, 1);
      final size = math.max(w, h);
      final small = size <= Pull.smallUntil;
      var tx = 0.0, ty = 0.0;
      if (by != null) {
        final at = rest ?? by.last;
        // Small glass: how far the pointer has gone since the press. Larger: how far past the edge it is.
        final dx = small ? by.now.dx - by.at.dx - (at.dx - by.rest.dx) : by.now.dx - by.now.dx.clamp(at.dx - w / 2, at.dx + w / 2);
        final dy = small ? by.now.dy - by.at.dy - (at.dy - by.rest.dy) : by.now.dy - by.now.dy.clamp(at.dy - h / 2, at.dy + h / 2);
        final limit = small ? Pull.smallReach + Pull.smallReachPerPx * size : math.min(Pull.reachMax, Pull.reach + Pull.reachPerPx * size);
        tx = rubberBand(dx, limit, Pull.resistance);
        ty = rubberBand(dy, limit, Pull.resistance);
        if (dt > 0) {
          _driftX += ((at.dx - by.last.dx) / dt - _driftX) * math.min(1, dt * Pull.driftIn);
          _driftY += ((at.dy - by.last.dy) / dt - _driftY) * math.min(1, dt * Pull.driftIn);
        }
        by.last = at;
      } else {
        _driftX = _driftX.abs() < 1 ? 0 : _driftX * math.exp(-dt * Pull.driftOut);
        _driftY = _driftY.abs() < 1 ? 0 : _driftY * math.exp(-dt * Pull.driftOut);
      }
      final spring = by != null
          ? SpringSpec(2 * math.pi / (Pull.follow + Pull.followPerPx * by.size), 1)
          : const SpringSpec(2 * math.pi / Pull.release, 1 - Pull.releaseBounce);
      final mx = _x.step(tx, spring, dt);
      final my = _y.step(ty, spring, dt);
      final most = small ? Pull.smallStretchMax : Pull.stretchMax;
      double along(Spring pull, double length, double drift) => math.min(
        most,
        Pull.stretch * pull.x.abs() / length + Pull.stretchPerSpeed * pull.v.abs() + Pull.stretchPerDrift * drift.abs(),
      );
      final kx = along(_x, w, _driftX);
      final ky = along(_y, h, _driftY);
      sx = (1 + kx) / math.sqrt(1 + ky);
      sy = (1 + ky) / math.sqrt(1 + kx);
      moving = by != null || mx || my || _driftX != 0 || _driftY != 0;
    }
    final on = _x.x.abs() > 0.01 || _y.x.abs() > 0.01;
    final even = (sx - 1).abs() < 1e-4 && (sy - 1).abs() < 1e-4;
    final pulled = on ? Offset(_x.x, _y.x) : Offset.zero;
    final px = even ? 1.0 : sx, py = even ? 1.0 : sy;
    // The frame that brings the glass to rest is still drawn.
    if (pulled != offset || px != this.sx || py != this.sy) moving = true;
    offset = pulled;
    this.sx = px;
    this.sy = py;
    return moving;
  }
}

/// The pointer that holds a glass to pull it: where it pressed and where it is (on screen), and
/// where the glass rested then and last frame; the glass's longer side.
class _Hold {
  _Hold(this.id, this.at, this.rest, this.size) : now = at, last = rest;
  final int id;
  final Offset at, rest;
  final double size;
  Offset now, last;
}
