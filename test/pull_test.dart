import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/src/engine/constants.dart';

Widget _app(Widget child, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(
      body: GlassScope(
        surface: const Color(0xFFECECEE),
        child: Center(child: child),
      ),
    ),
  ),
);

/// The glass's clock takes at most 1/30 s a frame: real time is frames of 16 ms.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Widget _wide({bool pull = true}) => GlassButton(
  size: GlassButtonSize.lg,
  width: 160,
  pull: pull,
  onPressed: () {},
  child: const Text('Wide'),
);

void main() {
  // No shader in tests: the glass moves as if it were drawn.
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets(
    'a held button follows past its edge, a little way, and swings back like gel',
    (tester) async {
      await tester.pumpWidget(_app(_wide()));
      final rest = tester.getCenter(find.text('Wide'));
      final g = await tester.startGesture(rest);
      await g.moveBy(const Offset(40, 0));
      await _run(tester, 400);
      // Still inside the glass (160 wide): a larger glass does not move yet.
      expect(
        tester.getCenter(find.text('Wide')).dx - rest.dx,
        closeTo(0, 0.05),
      );

      await g.moveBy(const Offset(400, 0));
      await _run(tester, 1000);
      final limit = Pull.reach + Pull.reachPerPx * 160;
      final moved = tester.getCenter(find.text('Wide')) - rest;
      expect(moved.dx, greaterThan(0.8 * limit));
      expect(moved.dx, lessThanOrEqualTo(limit));
      expect(moved.dy, closeTo(0, 0.05));

      await g.up();
      var least = double.infinity;
      for (var t = 0; t < 1200; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        least = least < tester.getCenter(find.text('Wide')).dx - rest.dx
            ? least
            : tester.getCenter(find.text('Wide')).dx - rest.dx;
      }
      // Let go, it overshoots its place once, then rests there.
      expect(least, lessThan(-0.1));
      expect(tester.getCenter(find.text('Wide')).dx, closeTo(rest.dx, 0.02));
    },
  );

  testWidgets('a pull stretches the glass along it and thins it across', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_wide()));
    final rest = tester.getRect(find.text('Wide'));
    final g = await tester.startGesture(rest.center);
    // Pressed, the glass swells first: the stretch is measured from there.
    await _run(tester, 600);
    final held = tester.getRect(find.text('Wide'));
    await g.moveBy(const Offset(600, 0));
    await _run(tester, 150);
    final now = tester.getRect(find.text('Wide'));
    expect(now.width, greaterThan(held.width * 1.005));
    expect(now.height, lessThan(held.height));
    // Never more than stretchMax along it.
    expect(
      now.width,
      lessThanOrEqualTo(held.width * (1 + Pull.stretchMax) + 0.01),
    );
    await g.up();
    await _run(tester, 1500);
    expect(tester.getRect(find.text('Wide')).width, closeTo(rest.width, 0.01));
  });

  testWidgets('small glass follows from where it was pressed', (tester) async {
    await tester.pumpWidget(
      _app(
        GlassButton(
          size: GlassButtonSize.lg,
          width: 48,
          padding: 0,
          onPressed: () {},
          child: const Icon(Icons.add),
        ),
      ),
    );
    final rest = tester.getCenter(find.byIcon(Icons.add));
    final g = await tester.startGesture(rest);
    await g.moveBy(const Offset(0, 6));
    await _run(tester, 800);
    final limit = Pull.smallReach + Pull.smallReachPerPx * 48;
    final want = limit * (1 - 1 / (6 * Pull.resistance / limit + 1));
    expect(
      tester.getCenter(find.byIcon(Icons.add)).dy - rest.dy,
      closeTo(want, 0.05),
    );
    await g.up();
    await _run(tester, 1500);
    expect(tester.getCenter(find.byIcon(Icons.add)).dy, closeTo(rest.dy, 0.02));
  });

  testWidgets('the innermost glass under the press is the one pulled', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        GlassLayer(
          child: SizedBox(
            width: 300,
            height: 120,
            child: Stack(
              children: [
                const Positioned(left: 10, top: 10, child: Text('Outer')),
                Center(
                  child: GlassButton(
                    size: GlassButtonSize.lg,
                    onPressed: () {},
                    child: const Text('Inner'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final inner = tester.getCenter(find.text('Inner'));
    final g = await tester.startGesture(inner);
    // Both glasses swell under the press; only the inner one is pulled.
    await _run(tester, 600);
    final outer = tester.getCenter(find.text('Outer'));
    await g.moveBy(const Offset(0, 400));
    await _run(tester, 600);
    expect(tester.getCenter(find.text('Outer')).dy, closeTo(outer.dy, 0.01));
    expect(tester.getCenter(find.text('Inner')).dy - inner.dy, greaterThan(1));
    await g.up();
    await _run(tester, 1500);
  });

  testWidgets(
    'pull: false, glass that does not swell, and reduced motion stay put',
    (tester) async {
      Future<void> still(Widget w, {bool reduce = false}) async {
        await tester.pumpWidget(_app(w, reduce: reduce));
        final rest = tester.getCenter(find.text('Wide'));
        final g = await tester.startGesture(rest);
        await g.moveBy(const Offset(500, 300));
        await _run(tester, 500);
        expect(
          tester.getCenter(find.text('Wide')),
          offsetMoreOrLessEquals(rest, epsilon: 0.01),
        );
        await g.up();
        await _run(tester, 100);
      }

      await still(_wide(pull: false));
      await still(
        const GlassLayer(
          swell: false,
          child: SizedBox(
            width: 160,
            height: 48,
            child: Center(child: Text('Wide')),
          ),
        ),
      );
      await still(_wide(), reduce: true);
    },
  );
}
