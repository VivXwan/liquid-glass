import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/src/engine/constants.dart';
import 'package:liquid_glass_ui/src/engine/glass_lens.dart';

Widget _app(Widget child) => MaterialApp(
      home: Scaffold(body: GlassScope(surface: const Color(0xFFECECEE), child: Center(child: child))),
    );

/// The glass's clock takes at most 1/30 s a frame: real time is frames of 16 ms.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

GlassGlow? _glow(GlobalKey inside) => GlassLayer.debugGlowOf(inside.currentContext!);

/// A card (a surface: glass that does not swell) 240 × 160, with two 40 px rows: the first a
/// choice, the second plain.
Widget _card(GlobalKey inside, {bool choices = true, bool enabled = true}) => GlassLayer(
      swell: false,
      choices: choices,
      borderRadius: BorderRadius.circular(28),
      child: SizedBox(
        key: inside,
        width: 240,
        height: 160,
        child: Column(
          children: [
            GlassChoice(
              enabled: enabled,
              child: Focus(child: const SizedBox(height: 40, width: 240, child: Text('Pick'))),
            ),
            const SizedBox(height: 40, width: 240, child: Text('Plain')),
          ],
        ),
      ),
    );

void main() {
  // No shader in tests: the glass moves as if it were drawn.
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('a press lights a button where it lands, and the light fades once let go', (tester) async {
    final inside = GlobalKey();
    await tester.pumpWidget(_app(GlassButton(size: GlassButtonSize.lg, width: 200, onPressed: () {}, child: Text('Go', key: inside))));
    final box = tester.getRect(find.byType(GlassLayer));
    final g = await tester.startGesture(box.center + const Offset(40, 0));
    await _run(tester, 100);
    final lit = _glow(inside)!;
    expect(lit.x, closeTo(40 / Swell.pressScale, 4));
    expect(lit.y, closeTo(0, 0.5));
    expect(lit.amount, greaterThan(0.8 * GlowTune.regular.amount));
    expect(lit.halo, isNull);
    await g.up();
    await _run(tester, 2500);
    expect(_glow(inside), isNull);
  });

  testWidgets('only the innermost button under a press is lit', (tester) async {
    final outer = GlobalKey(), inner = GlobalKey();
    await tester.pumpWidget(_app(GlassLayer(
      child: SizedBox(
        key: outer,
        width: 320,
        height: 140,
        child: Center(child: GlassButton(onPressed: () {}, child: Text('Inner', key: inner))),
      ),
    )));
    final g = await tester.startGesture(tester.getCenter(find.text('Inner')));
    await _run(tester, 100);
    expect(_glow(inner), isNotNull);
    expect(_glow(outer), isNull);
    await g.up();
  });

  testWidgets('a choice pressed in a surface lights it softly around itself', (tester) async {
    final inside = GlobalKey();
    await tester.pumpWidget(_app(_card(inside)));
    final card = tester.getRect(find.byKey(inside));
    final g = await tester.startGesture(card.topLeft + const Offset(60, 20));
    await tester.pump(const Duration(milliseconds: 16));
    // At first: the choice's height × selectReach, where the press landed.
    final first = _glow(inside)!;
    expect(first.r, closeTo(40 * GlowTune.regular.selectReach, 0.5));
    expect(first.x, closeTo(60 - 120, 0.01));
    expect(first.y, closeTo(20 - 80, 0.01));
    await _run(tester, 400);
    // Held: a press's worth × select, and no further than the choice's own reach.
    final held = _glow(inside)!;
    expect(held.amount, closeTo(GlowTune.regular.select * GlowTune.regular.amount, 0.05));
    expect(held.r, lessThanOrEqualTo(40 * (GlowTune.regular.selectReach + GlowTune.regular.selectSpread) + 0.01));
    expect(held.halo, isNull);
    await g.up();
    await _run(tester, 2500);
    expect(_glow(inside), isNull);
  });

  testWidgets('a surface lights nothing for a press beside its choices, a disabled choice, or choices: false', (tester) async {
    final inside = GlobalKey();
    Future<void> dark(Widget w, Offset at) async {
      await tester.pumpWidget(_app(w));
      final g = await tester.startGesture(tester.getRect(find.byKey(inside)).topLeft + at);
      await _run(tester, 200);
      expect(_glow(inside), isNull);
      await g.up();
      await _run(tester, 100);
    }

    await dark(_card(inside), const Offset(60, 60));
    await dark(_card(inside, enabled: false), const Offset(60, 20));
    await dark(_card(inside, choices: false), const Offset(60, 20));
  });

  testWidgets('Space on a focused choice lights its middle while the key is down', (tester) async {
    final inside = GlobalKey();
    await tester.pumpWidget(_app(_card(inside)));
    final focus = Focus.of(tester.element(find.text('Pick')));
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await _run(tester, 300);
    final lit = _glow(inside)!;
    expect(lit.x, closeTo(0, 0.01));
    expect(lit.y, closeTo(20 - 80, 0.01));
    expect(lit.amount, closeTo(GlowTune.regular.select * GlowTune.regular.amount, 0.05));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await _run(tester, 2500);
    expect(_glow(inside), isNull);
  });

  testWidgets('GlassLayer.light: a surface takes a choice\'s light at its centre, or a press\'s with a halo', (tester) async {
    final inside = GlobalKey();
    await tester.pumpWidget(_app(_card(inside)));
    GlassLayer.light(inside.currentContext!);
    await tester.pump(const Duration(milliseconds: 16));
    final soft = _glow(inside)!;
    expect(soft.x, 0);
    expect(soft.y, 0);
    expect(soft.r, closeTo(160 * GlowTune.regular.selectReach, 2)); // (one frame of spread)
    expect(soft.halo, isNull);
    await _run(tester, 2500);
    expect(_glow(inside), isNull);

    GlassLayer.light(inside.currentContext!, press: true);
    // (A card no wider than twice its height takes GLOW_SMALL's slower rise, as on the site.)
    await _run(tester, 300);
    final press = _glow(inside)!;
    expect(press.halo!.amount, GlowTune.regular.halo);
    expect(press.amount, greaterThan(0.8 * GlowTune.regular.amount));
    await _run(tester, 2500);
  });

  testWidgets('under reduced motion nothing is lit', (tester) async {
    final inside = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(body: GlassScope(child: Center(child: _card(inside)))),
      ),
    ));
    final g = await tester.startGesture(tester.getRect(find.byKey(inside)).topLeft + const Offset(60, 20));
    await _run(tester, 200);
    expect(_glow(inside), isNull);
    await g.up();
  });
}
