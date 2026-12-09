import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// A button in a scrolling list, with rows above and below so the list can move both ways.
Widget _list(GlobalKey inside, {required VoidCallback onPressed}) => MaterialApp(
      home: Scaffold(
        body: GlassScope(
          surface: const Color(0xFFECECEE),
          child: ListView(
            children: [
              const SizedBox(height: 300),
              Center(child: GlassButton(size: GlassButtonSize.lg, width: 200, onPressed: onPressed, child: Text('Go', key: inside))),
              const SizedBox(height: 1200),
            ],
          ),
        ),
      ),
    );

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

double _light(GlobalKey inside) => GlassLayer.debugGlowOf(inside.currentContext!)?.amount ?? 0;

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('in a scrolling page a finger landing lights nothing; a quick tap lights as it lifts', (tester) async {
    final inside = GlobalKey();
    var taps = 0;
    await tester.pumpWidget(_list(inside, onPressed: () => taps++));
    final at = tester.getCenter(find.byType(GlassButton));
    final g = await tester.startGesture(at, kind: PointerDeviceKind.touch);
    await tester.pump(const Duration(milliseconds: 40));
    expect(_light(inside), 0);
    await g.up();
    await _run(tester, 100);
    expect(_light(inside), greaterThan(0));
    expect(taps, 1);
  });

  testWidgets('a tap that drifts a little is still a tap, and lights', (tester) async {
    final inside = GlobalKey();
    var taps = 0;
    await tester.pumpWidget(_list(inside, onPressed: () => taps++));
    final at = tester.getCenter(find.byType(GlassButton));
    final g = await tester.startGesture(at, kind: PointerDeviceKind.touch);
    await g.moveBy(const Offset(4, 6));
    await tester.pump(const Duration(milliseconds: 30));
    await g.up();
    await _run(tester, 100);
    expect(_light(inside), greaterThan(0));
    expect(taps, 1);
  });

  testWidgets('a scroll that starts on the glass lights nothing', (tester) async {
    final inside = GlobalKey();
    await tester.pumpWidget(_list(inside, onPressed: () {}));
    final at = tester.getCenter(find.byType(GlassButton));
    final g = await tester.startGesture(at, kind: PointerDeviceKind.touch);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -12));
      await tester.pump(const Duration(milliseconds: 16));
      expect(_light(inside), 0);
    }
    await g.up();
    await _run(tester, 300);
    expect(_light(inside), 0);
  });

  testWidgets('a finger held still presses; moving off into a scroll lets the press go', (tester) async {
    final inside = GlobalKey();
    await tester.pumpWidget(_list(inside, onPressed: () {}));
    final at = tester.getCenter(find.byType(GlassButton));
    final g = await tester.startGesture(at, kind: PointerDeviceKind.touch);
    await _run(tester, 200);
    final held = _light(inside);
    expect(held, greaterThan(0));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(0, -12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _run(tester, 3000);
    expect(_light(inside), 0);
    await g.up();
  });

  testWidgets('outside a scrolling page a finger lights the glass as it lands', (tester) async {
    final inside = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: GlassScope(
          surface: const Color(0xFFECECEE),
          child: Center(child: GlassButton(size: GlassButtonSize.lg, width: 200, onPressed: () {}, child: Text('Go', key: inside))),
        ),
      ),
    ));
    final g = await tester.startGesture(tester.getCenter(find.byType(GlassButton)), kind: PointerDeviceKind.touch);
    await _run(tester, 48);
    expect(_light(inside), greaterThan(0));
    await g.up();
  });
}
