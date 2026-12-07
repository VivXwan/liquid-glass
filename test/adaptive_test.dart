import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// A frame that finished [atMs] in, its raster taking [rasterMs].
ui.FrameTiming frame(int atMs, {double rasterMs = 5}) {
  final end = atMs * 1000;
  final raster = (rasterMs * 1000).round();
  return ui.FrameTiming(
    vsyncStart: end - raster - 3000,
    buildStart: end - raster - 3000,
    buildFinish: end - raster - 1000,
    rasterStart: end - raster,
    rasterFinish: end,
    rasterFinishWallTime: end,
  );
}

void main() {
  setUp(() {
    GlassAdaptiveQuality.debugBudget = 9000;
    GlassAdaptiveQuality.debugReset();
  });
  tearDown(() => GlassAdaptiveQuality.debugBudget = null);

  /// Frames every 8 ms from [fromMs] for [ms], every [lateEvery]th late (0: none).
  List<ui.FrameTiming> run(int fromMs, int ms, {int lateEvery = 0}) => [
        for (var t = 0, i = 0; t < ms; t += 8, i++) frame(fromMs + t, rasterMs: lateEvery > 0 && i % lateEvery == 0 ? 14 : 5),
      ];

  test('a late frame now and then does not drop it; five of thirty do', () {
    GlassAdaptiveQuality.report(run(0, 2000, lateEvery: 10));
    expect(GlassAdaptiveQuality.low.value, isFalse);
    GlassAdaptiveQuality.report(run(2000, 200, lateEvery: 3));
    expect(GlassAdaptiveQuality.low.value, isTrue);
  });

  test('back to full after 4 s that keep time; a late frame starts the wait again', () {
    GlassAdaptiveQuality.report(run(0, 100, lateEvery: 2));
    expect(GlassAdaptiveQuality.low.value, isTrue);
    GlassAdaptiveQuality.report(run(100, 3000));
    GlassAdaptiveQuality.report([frame(3100, rasterMs: 20)]);
    GlassAdaptiveQuality.report(run(3108, 3500));
    expect(GlassAdaptiveQuality.low.value, isTrue);
    GlassAdaptiveQuality.report(run(6608, 1000));
    expect(GlassAdaptiveQuality.low.value, isFalse);
  });

  test('dropping again soon after doubles the wait, so it does not flicker', () {
    GlassAdaptiveQuality.report(run(0, 100, lateEvery: 2));
    GlassAdaptiveQuality.report(run(100, 4100));
    expect(GlassAdaptiveQuality.low.value, isFalse);
    expect(GlassAdaptiveQuality.calm, const Duration(seconds: 4));
    GlassAdaptiveQuality.report(run(4200, 100, lateEvery: 2));
    expect(GlassAdaptiveQuality.low.value, isTrue);
    expect(GlassAdaptiveQuality.calm, const Duration(seconds: 8));
    GlassAdaptiveQuality.report(run(4300, 5000));
    expect(GlassAdaptiveQuality.low.value, isTrue);
    GlassAdaptiveQuality.report(run(9300, 3200));
    expect(GlassAdaptiveQuality.low.value, isFalse);
  });

  test('the theme carries it', () {
    expect(GlassTheme.clear.copyWith(quality: GlassQuality.adaptive).quality, GlassQuality.adaptive);
  });
}
