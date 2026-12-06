import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// How fast what a glass control says changes (engine.ts `GlassTempo`): `standard`, about
/// 400 ms, or `quick`, 250 ms (Emil Kowalski's timings).
enum GlassTempo {
  standard(
    swap: Duration(milliseconds: 380),
    swapCurve: Cubic(0.2, 0.8, 0.2, 1),
    letter: Duration(milliseconds: 400),
    letterCurve: Curves.easeOut,
  ),
  quick(
    swap: Duration(milliseconds: 250),
    swapCurve: Cubic(0.23, 1, 0.32, 1),
    letter: Duration(milliseconds: 250),
    letterCurve: Cubic(0.23, 1, 0.32, 1),
  );

  const GlassTempo({required this.swap, required this.swapCurve, required this.letter, required this.letterCurve});

  /// An icon (or anything but text) rising in out of a soft blur.
  final Duration swap;
  final Curve swapCurve;

  /// Each letter of a label coming in out of a blur and the dark.
  final Duration letter;
  final Curve letterCurve;

  /// The app's tempo, for every control that sets none of its own (engine.ts `setGlassTempo`).
  static final ValueNotifier<GlassTempo> app = ValueNotifier<GlassTempo>(GlassTempo.standard);
}
