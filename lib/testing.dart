/// Helpers for widget tests of apps that use liquid_glass_ui.
///
/// Tests have no shader, so glass shows its plain look; [setUpGlassTests] has it move as if it
/// were drawn (presses swell it, drags pull it), so a test sees the motion the app has. The
/// glass's clock takes at most 1/30 s a frame: pump it in frames ([pumpGlass]) rather than one
/// long step, and wait for it to come to rest with [settleGlass].
///
/// ```dart
/// import 'package:liquid_glass_ui/testing.dart';
///
/// void main() {
///   setUpGlassTests();
///   testWidgets('save', (tester) async {
///     await tester.pumpWidget(glassTestApp(const SaveButton()));
///     await tester.tap(find.text('Save'));
///     await settleGlass(tester);
///     expect(find.text('Saved'), findsOneWidget);
///   });
/// }
/// ```
library;

import 'package:flutter/material.dart';
// flutter_test is a dev dependency: this library is for tests only, and an app's tests have it.
// ignore: depend_on_referenced_packages
import 'package:flutter_test/flutter_test.dart';

import 'liquid_glass_ui.dart';
import 'src/engine/glass_program.dart' show glassAssumeDrawn;

/// Glass in every test of this file moves as if drawn, and the app-wide adaptive quality starts
/// afresh: call once at the top of `main`.
void setUpGlassTests() {
  setUp(() {
    glassAssumeDrawn = true;
    GlassAdaptiveQuality.debugReset();
  });
  tearDown(() {
    glassAssumeDrawn = false;
    GlassAdaptiveQuality.debugReset();
  });
}

/// One frame of the glass's clock (1/60 s).
const glassFrame = Duration(milliseconds: 16);

/// Runs [duration] of time in frames of [glassFrame], as the glass moves on a phone.
Future<void> pumpGlass(WidgetTester tester, [Duration duration = const Duration(milliseconds: 500)]) async {
  for (var t = Duration.zero; t < duration; t += glassFrame) {
    await tester.pump(glassFrame);
  }
}

/// Pumps frames until nothing more is scheduled (the glass and everything else have come to
/// rest), at most [timeout] of time; throws a [FlutterError] if it is still moving then. Returns the frames pumped.
Future<int> settleGlass(WidgetTester tester, {Duration timeout = const Duration(seconds: 10)}) async {
  var frames = 0;
  for (var t = Duration.zero; t < timeout; t += glassFrame) {
    if (!tester.binding.hasScheduledFrame) return frames;
    await tester.pump(glassFrame);
    frames++;
  }
  if (tester.binding.hasScheduledFrame) {
    throw FlutterError('settleGlass: still moving after $timeout (something keeps asking for frames).');
  }
  return frames;
}

/// [child] in an app with glass under it: a [MaterialApp] of [brightness], a [Scaffold] on
/// [surface] (the site's light page, or its dark one), a [GlassScope] on that, and [theme]'s glass.
Widget glassTestApp(Widget child, {Brightness brightness = Brightness.light, Color? surface, GlassTheme theme = GlassTheme.clear, bool center = true}) {
  final page = surface ?? (brightness == Brightness.dark ? const Color(0xFF121315) : const Color(0xFFECECEE));
  return MaterialApp(
    theme: ThemeData(brightness: brightness, scaffoldBackgroundColor: page, extensions: [theme.copyWith(surface: page)]),
    themeAnimationDuration: Duration.zero,
    home: Scaffold(body: GlassScope(surface: page, child: center ? Center(child: child) : child)),
  );
}
