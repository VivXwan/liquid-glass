import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// The glass's clock takes at most 1/30 s a frame: real time is frames of 16 ms.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Widget _app(Widget child, {bool? reduceTransparency, bool highContrast = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(highContrast: highContrast),
        child: Scaffold(
          body: GlassScope(
            surface: const Color(0xFFECECEE),
            reduceTransparency: reduceTransparency,
            child: Center(child: child),
          ),
        ),
      ),
    );

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  final inside = GlobalKey();
  Widget button() => GlassButton(size: GlassButtonSize.lg, width: 160, onPressed: () {}, child: Text('Go', key: inside));

  /// Pressed and dragged far: whether the glass swelled, moved or lit up.
  Future<bool> answers(WidgetTester tester) async {
    final rest = tester.getRect(find.text('Go'));
    final g = await tester.startGesture(rest.center);
    await g.moveBy(const Offset(300, 0));
    await _run(tester, 400);
    final now = tester.getRect(find.text('Go'));
    final lit = GlassLayer.debugGlowOf(inside.currentContext!) != null;
    await g.up();
    await _run(tester, 1500);
    return lit || (now.center - rest.center).distance > 0.01 || (now.width - rest.width).abs() > 0.01;
  }

  testWidgets('drawn glass swells, moves and lights up under a press', (tester) async {
    await tester.pumpWidget(_app(button()));
    expect(await answers(tester), isTrue);
  });

  testWidgets('reduceTransparency: the plain look, holding still', (tester) async {
    await tester.pumpWidget(_app(button(), reduceTransparency: true));
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(await answers(tester), isFalse);
  });

  testWidgets('the system\'s high contrast draws it plainly, unless the scope says otherwise', (tester) async {
    await tester.pumpWidget(_app(button(), highContrast: true));
    expect(await answers(tester), isFalse);
    await tester.pumpWidget(_app(button(), highContrast: true, reduceTransparency: false));
    expect(await answers(tester), isTrue);
  });

  testWidgets('a nested scope keeps its parent\'s choice', (tester) async {
    await tester.pumpWidget(_app(GlassScope(surface: Colors.white, child: button()), reduceTransparency: true));
    expect(GlassScope.plainOf(inside.currentContext!), isTrue);
    expect(await answers(tester), isFalse);
  });

  testWidgets('without a shader (tests, no Impeller) glass holds still in its plain look', (tester) async {
    GlassLayer.debugAssumeDrawn = false;
    await tester.pumpWidget(_app(button()));
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(await answers(tester), isFalse);
  });
}
