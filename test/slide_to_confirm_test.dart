import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

Widget _app(Widget child, {bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(
          body: GlassScope(
            surface: const Color(0xFFECECEE),
            child: Center(child: SizedBox(width: 256, child: child)),
          ),
        ),
      ),
    );

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Where the thumb's middle is now (its marks sit on it).
Offset _thumb(WidgetTester tester) => tester.getCenter(find.descendant(of: find.byType(GlassSlideToConfirm), matching: find.byType(IgnorePointer)).last);

Future<void> _drag(WidgetTester tester, double dx, {bool letGo = true}) async {
  final from = _thumb(tester);
  final g = await tester.startGesture(from);
  for (var i = 1; i <= 12; i++) {
    await g.moveTo(from + Offset(dx * i / 12, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await _run(tester, 100);
  if (letGo) await g.up();
}

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('let go early, the thumb springs back and nothing runs', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(GlassSlideToConfirm(label: 'Send', size: GlassSlideSize.xl, hint: false, onConfirm: () => calls++)));
    final home = _thumb(tester);
    await _drag(tester, 60);
    await _run(tester, 1500);
    expect(calls, 0);
    expect(_thumb(tester).dx, closeTo(home.dx, 0.5));
  });

  testWidgets('dragged to the end it runs, the track draws in, and the result is said', (tester) async {
    final work = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(_app(GlassSlideToConfirm(
      label: 'Send',
      size: GlassSlideSize.xl,
      hint: false,
      pendingLabel: 'Sending',
      successLabel: 'Sent',
      onConfirm: () {
        calls++;
        return work.future;
      },
    )));
    final home = _thumb(tester);
    await _drag(tester, 256);
    await _run(tester, 800);
    expect(calls, 1);
    expect(_thumb(tester).dx, closeTo(home.dx + 256 - 96, 0.5));
    expect(find.text('Sending'), findsOneWidget);
    // While it runs another slide does nothing.
    await _drag(tester, -200);
    expect(calls, 1);
    work.complete();
    await _run(tester, 1500);
    expect(find.text('Sent'), findsOneWidget);
    // The success's light has faded and nothing moves: no more frames (the label, which
    // shimmers, is gone).
    await _run(tester, 2000);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a failure opens the track again, sends the thumb home and says so', (tester) async {
    Object? told;
    await tester.pumpWidget(_app(GlassSlideToConfirm(
      label: 'Send',
      size: GlassSlideSize.xl,
      hint: false,
      errorLabel: 'Not sent, slide to retry',
      onConfirm: () => Future<void>.delayed(const Duration(milliseconds: 300), () => throw StateError('Offline')),
      onConfirmError: (e, _) => told = e,
    )));
    final home = _thumb(tester);
    await _drag(tester, 256);
    await _run(tester, 2500);
    expect(told, isA<StateError>());
    expect(_thumb(tester).dx, closeTo(home.dx, 0.5));
    expect(find.text('Not sent, slide to retry'), findsWidgets);
  });

  testWidgets('resetAfter opens it again after a success', (tester) async {
    await tester.pumpWidget(_app(GlassSlideToConfirm(
      label: 'Send',
      hint: false,
      successLabel: 'Sent',
      resetAfter: const Duration(milliseconds: 600),
      onConfirm: () async {},
    )));
    final home = _thumb(tester);
    await _drag(tester, 256);
    await _run(tester, 3000);
    expect(_thumb(tester).dx, closeTo(home.dx, 0.5));
  });

  testWidgets('keys: arrows step it, End confirms; disabled, nothing moves', (tester) async {
    var calls = 0;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_app(GlassSlideToConfirm(label: 'Send', hint: false, focusNode: focus, onConfirm: () => calls++)));
    final home = _thumb(tester);
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _run(tester, 800);
    expect(_thumb(tester).dx, closeTo(home.dx + 0.1 * (256 - 48), 0.5));
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await _run(tester, 1200);
    expect(calls, 1);

    await tester.pumpWidget(_app(const GlassSlideToConfirm(label: 'Off', hint: false, onConfirm: null), still: true));
    final at = _thumb(tester);
    await _drag(tester, 200);
    await tester.pump();
    expect(_thumb(tester), at);
  });

  testWidgets('under reduced motion the thumb follows the finger at once', (tester) async {
    await tester.pumpWidget(_app(GlassSlideToConfirm(label: 'Send', hint: false, onConfirm: () {}), still: true));
    final home = _thumb(tester);
    final g = await tester.startGesture(home);
    await g.moveTo(home + const Offset(50, 0));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_thumb(tester).dx, closeTo(home.dx + 50, 0.5));
    await g.up();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_thumb(tester).dx, closeTo(home.dx, 0.5));
  });

  testWidgets('a screen reader hears a slider named by its label', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(GlassSlideToConfirm(label: 'Slide to send', hint: false, onConfirm: () {})));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Slide to send')),
      matchesSemantics(label: 'Slide to send', value: '0%', isSlider: true, hasEnabledState: true, isEnabled: true, isFocusable: true, hasIncreaseAction: true, hasDecreaseAction: true, hasFocusAction: true),
    );
    semantics.dispose();
  });
}
