import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// What [GlassQuality.adaptive] glass draws at: full until frames run late while it is shown,
/// low until they have kept time a while. One for the app: glass anywhere slows every frame.
///
/// A frame is late when its build or its raster takes longer than the display's frame (at its
/// refresh rate, a tenth of slack). Five late frames of the last 30 drop the glass to low; back
/// at full only after [calm] with no late frame (4 s at first). Dropping again soon after (within
/// 10 s) doubles that wait, up to 32 s, so the glass does not flicker between the two.
abstract final class GlassAdaptiveQuality {
  static final ValueNotifier<bool> _low = ValueNotifier(false);

  /// Whether adaptive glass draws low now.
  static ValueListenable<bool> get low => _low;

  /// How long frames must keep time before the glass goes back to full.
  static Duration get calm => Duration(microseconds: _wait);

  static const _window = 30, _lateToDrop = 5;
  static const _firstWait = 4000000, _maxWait = 32000000, _soon = 10000000;
  static int _users = 0;
  static final _recent = <bool>[];
  static int _wait = _firstWait, _calmSince = 0, _upAt = -_soon * 2;

  /// The frame budget (µs) for these timings; tests may set it (null: the display's).
  @visibleForTesting
  static int? debugBudget;

  /// Adaptive glass came into the scene ([add]) or left it ([remove]): frames are watched while
  /// there is any.
  static void add() {
    if (_users++ == 0) SchedulerBinding.instance.addTimingsCallback(report);
  }

  static void remove() {
    if (--_users > 0) return;
    _users = 0;
    SchedulerBinding.instance.removeTimingsCallback(report);
    debugReset();
  }

  /// Back to full, with the first wait, forgetting the frames seen.
  static void debugReset() {
    _recent.clear();
    _wait = _firstWait;
    _calmSince = 0;
    _upAt = -_soon * 2;
    _low.value = false;
  }

  static int _budget() {
    final fixed = debugBudget;
    if (fixed != null) return fixed;
    final displays = ui.PlatformDispatcher.instance.displays;
    final hz = displays.isEmpty ? 60.0 : displays.first.refreshRate;
    return (1e6 / (hz > 1 ? hz : 60) * 1.1).round();
  }

  /// Frames as they were timed (the scheduler's timings callback; tests call it with their own).
  static void report(List<ui.FrameTiming> timings) {
    final budget = _budget();
    for (final t in timings) {
      final late = t.buildDuration.inMicroseconds > budget || t.rasterDuration.inMicroseconds > budget;
      final at = t.timestampInMicroseconds(ui.FramePhase.rasterFinish);
      if (!_low.value) {
        _recent.add(late);
        if (_recent.length > _window) _recent.removeAt(0);
        if (_recent.where((l) => l).length >= _lateToDrop) {
          if (at - _upAt < _soon) _wait = math.min(_wait * 2, _maxWait);
          _recent.clear();
          _calmSince = at;
          _low.value = true;
        }
      } else if (late) {
        _calmSince = at;
      } else if (at - _calmSince >= _wait) {
        _upAt = at;
        _low.value = false;
      }
    }
  }
}
