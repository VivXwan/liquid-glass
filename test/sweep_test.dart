import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/src/glass_wave.dart';

Widget _app(Widget child, {bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(800, 600), disableAnimations: still),
        child: GlassSweep(child: child),
      ),
    );

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  setUp(() => GlassSweep.debugAssumeProgram = true);
  tearDown(() => GlassSweep.debugAssumeProgram = false);

  test('the wave: a ring leaves at once, opens past the far corner, and is done in 3.93 s', () {
    final style = GlassWaveStyle.of(GlassWaveType.center)
      ..anticipation = 0
      ..pull = 0
      ..inhale = 0;
    // Its dots fade last.
    expect(style.duration, closeTo(3.93, 1e-9));
    const src = (x: 180.0, y: 280.0, w: 40.0, h: 40.0);
    final front = GlassWaveFront();
    glassWaveFront(0, src, 400, 600, style, front);
    expect(front.radius, 20);
    expect(front.ring, isTrue);
    expect(front.hasCleared, isFalse);
    glassWaveFront(0.1, src, 400, 600, style, front);
    final early = front.radius;
    expect(early, greaterThan(100));
    expect(front.launched, isTrue);
    glassWaveFront(0.6, src, 400, 600, style, front);
    expect(front.radius, greaterThan(early));
    expect(front.hasCleared, isTrue);
    // A front from a side is drawn out along it, and squashed as it opens.
    final side = GlassWaveStyle.of(GlassWaveType.vertical)..anticipation = 0;
    glassWaveFront(0.3, (x: 0, y: 580, w: 345, h: 40), 400, 600, side, front);
    expect(front.squash, closeTo(1.4, 0.01));
    expect(glassWaveRimLumps(1, 400, 600, 0, 0.6), hasLength(21));
    expect(glassWaveParticles(style), hasLength(89));
  });

  testWidgets('a turn: the page leans in while the work runs, is struck, turns, and the wave crosses', (tester) async {
    var turned = 0;
    late BuildContext page;
    await tester.pumpWidget(_app(Builder(builder: (context) {
      page = context;
      return const SizedBox.expand(child: ColoredBox(color: Color(0xFFECECEE)));
    })));
    expect(GlassSweep.canSweep(page), isTrue);
    expect(GlassSweep.turn(page, from: GlassSweepFrom.top, work: Future<void>.delayed(const Duration(milliseconds: 600)), change: () => turned++), isTrue);
    // One at a time.
    expect(GlassSweep.turn(page, change: () => turned++), isFalse);
    await _run(tester, 750);
    var t = GlassSweep.debugTurnOf(page)!;
    expect(t.phase, 'waiting');
    // Half-way through the 1.5 s the work is given, the lean is 1.35 × ease(½) × ½ in.
    expect(t.gather, closeTo(1.35 * 0.5 * 0.5, 0.05));
    expect(turned, 0);
    // The work is done by now, but the page is given its 1.5 s; then the blow, 175 ms.
    await _run(tester, 1000);
    t = GlassSweep.debugTurnOf(page)!;
    expect(turned, 1);
    expect(t.phase, 'run');
    expect(t.old, isTrue);
    expect(t.two, isTrue);
    // The wave clears the screen, the old page with it, and is done 3.93 s after it left.
    await _run(tester, 1500);
    expect(GlassSweep.debugTurnOf(page)!.old, isFalse);
    await _run(tester, 2600);
    expect(GlassSweep.debugTurnOf(page), isNull);
    expect(turned, 1);
  });

  testWidgets('a work that fails lets the page go, and nothing turns', (tester) async {
    var turned = 0;
    late BuildContext page;
    await tester.pumpWidget(_app(Builder(builder: (context) {
      page = context;
      return const SizedBox.expand();
    })));
    GlassSweep.turn(page, work: Future<void>.delayed(const Duration(milliseconds: 300), () => throw StateError('offline')), change: () => turned++);
    await _run(tester, 400);
    expect(GlassSweep.debugTurnOf(page), isNull);
    await _run(tester, 2000);
    expect(turned, 0);
  });

  testWidgets('nothing plays under reduced motion, or without a GlassSweep', (tester) async {
    late BuildContext page;
    await tester.pumpWidget(_app(Builder(builder: (context) {
      page = context;
      return const SizedBox.expand();
    }), still: true));
    expect(GlassSweep.turn(page, change: () {}), isFalse);
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      page = context;
      return const SizedBox.expand();
    })));
    expect(GlassSweep.turn(page, change: () {}), isFalse);
  });

  testWidgets('sweepTo pushes its route behind the wave, or at once where none plays', (tester) async {
    Widget home(String name) => Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => sweepTo(context, GlassSweepRoute<void>(builder: (_) => Text('$name next')), control: context),
              child: Text(name),
            ),
          ),
        );
    await tester.pumpWidget(MaterialApp(builder: (context, child) => GlassSweep(child: child!), home: home('First')));
    await tester.tap(find.text('First'));
    await _run(tester, 1000);
    expect(find.text('First next'), findsNothing);
    await _run(tester, 1000);
    expect(find.text('First next'), findsOneWidget);
    await _run(tester, 4000);

    // No GlassSweep: the route comes in as it is.
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: home('Second')));
    await tester.tap(find.text('Second'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Second next'), findsOneWidget);
  });

  testWidgets('an action button with a sweep lands its success inside the turn', (tester) async {
    var offered = false;
    late BuildContext page;
    await tester.pumpWidget(_app(StatefulBuilder(builder: (context, setState) {
      page = context;
      return Center(
        child: GlassActionButton(
          onAction: () => Future<void>.delayed(const Duration(milliseconds: 600)),
          successLabel: const Text('Offered'),
          sweep: GlassActionSweep(from: GlassSweepFrom.center, change: () => setState(() => offered = true)),
          child: const Text('Offer daana'),
        ),
      );
    })));
    await tester.tap(find.byType(GlassActionButton));
    await _run(tester, 1000);
    // The work is done, but the page is still leaning in: no success yet.
    expect(offered, isFalse);
    expect(GlassSweep.debugTurnOf(page)!.phase, 'waiting');
    await _run(tester, 800);
    expect(offered, isTrue);
    expect(GlassSweep.debugTurnOf(page)!.phase, 'run');
    await _run(tester, 4200);
    expect(GlassSweep.debugTurnOf(page), isNull);
  });
}
