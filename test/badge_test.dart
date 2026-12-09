import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

Widget _app(Widget child, {bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(body: GlassScope(surface: const Color(0xFFECECEE), child: Center(child: child))),
      ),
    );

/// A card 200 × 100 with a badge on its corner.
Widget _card({double speed = 0.4}) => Stack(
      clipBehavior: Clip.none,
      children: [
        const SizedBox(width: 200, height: 100),
        Positioned(top: -9, right: -9, child: GlassBadge('New', speed: speed)),
      ],
    );

/// How far the text has run, in copies.
double _offset(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(find.descendant(of: find.byType(GlassBadge), matching: find.byType(CustomPaint)).first);
  return ((paint.painter as dynamic).offset as ValueNotifier<double>).value;
}

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('a badge is its size, and says its text once to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(const GlassBadge('New')));
    expect(tester.getSize(find.byType(GlassBadge)), const Size(64, 22));
    expect(find.bySemanticsLabel('New'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('its text runs at `speed` copies a second, faster while its card is hovered', (tester) async {
    await tester.pumpWidget(_app(_card()));
    final start = _offset(tester);
    await _run(tester, 1000);
    final rest = _offset(tester) - start;
    expect(rest, closeTo(0.4, 0.05));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.byType(SizedBox).first));
    await mouse.moveTo(tester.getCenter(find.byType(SizedBox).first));
    await _run(tester, 3000);
    final before = _offset(tester);
    await _run(tester, 1000);
    expect(_offset(tester) - before, greaterThan(0.4 * 3));
    await mouse.removePointer();
  });

  testWidgets('at speed 0 the text stands still and the badge asks for no frames', (tester) async {
    await tester.pumpWidget(_app(_card(speed: 0)));
    await tester.pump();
    final start = _offset(tester);
    await _run(tester, 500);
    expect(_offset(tester), start);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('under reduced motion the text stands still', (tester) async {
    await tester.pumpWidget(_app(_card(), still: true));
    final start = _offset(tester);
    await _run(tester, 500);
    expect(_offset(tester), start);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('drawn plainly, it is a pill in its colour with the text running through it', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: GlassScope(reduceTransparency: true, child: const Center(child: GlassBadge('New', color: Color(0xFFF54A00)))),
    ));
    final pill = tester.widget<DecoratedBox>(find.descendant(of: find.byType(GlassBadge), matching: find.byType(DecoratedBox)).first);
    expect((pill.decoration as BoxDecoration).color, const Color(0xFFF54A00));
    expect(find.byType(ShaderMask), findsOneWidget);
  });
}
