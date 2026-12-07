import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  test('the morph: the axis that changes most leads, the other follows past its mark and back', () {
    const a = Rect.fromLTWH(20, 100, 200, 60), b = Rect.fromLTWH(20, 80, 360, 400);
    final tween = GlassMorphTween(begin: a, end: b, seconds: 0.52);
    expect(tween.lerp(0), a);
    expect(tween.lerp(1), b);
    // Taller by more than wider: the height leads.
    final early = tween.lerp(0.15)!;
    final hDone = (early.height - a.height) / (b.height - a.height);
    final wDone = (early.width - a.width) / (b.width - a.width);
    expect(hDone, greaterThan(wDone + 0.1));
    // The following side swings past its mark before it settles.
    var over = false;
    for (var t = 0.0; t <= 1; t += 0.01) {
      if (tween.lerp(t)!.width > b.width + 0.5) over = true;
    }
    expect(over, isTrue);
  });

  Widget app({bool still = false}) => MaterialApp(
        // Over the navigator, so both routes are told.
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: still), child: child!),
        home: Builder(
            builder: (context) => Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: GestureDetector(
                  onTap: () => Navigator.of(context).push(GlassHeroRoute<void>(
                    builder: (_) => const Scaffold(
                      body: Center(
                        child: GlassHero(
                          tag: 'isha',
                          borderRadius: BorderRadius.all(Radius.circular(32)),
                          child: SizedBox(width: 400, height: 300, child: Center(child: Text('Ishavasyam idam sarvam'))),
                        ),
                      ),
                    ),
                  )),
                  child: const GlassHero(
                    tag: 'isha',
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                    child: SizedBox(width: 200, height: 60, child: Center(child: Text('Isha'))),
                  ),
                ),
              ),
            ),
          ),
      );

  testWidgets('a GlassHero flies its glass from one route to the next and back', (tester) async {
    await tester.pumpWidget(app());
    final from = tester.getRect(find.byType(GlassHero));
    expect(from.size, const Size(200, 60));
    await tester.tap(find.text('Isha'));
    await tester.pump();
    // Just off: the old content on the glass, going as it stretches.
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Isha'), findsWidgets);
    // In flight, between the two shapes: the old content gone, the new coming in.
    await tester.pump(const Duration(milliseconds: 110));
    final flying = tester.getRect(find.byType(GlassLayer).last);
    expect(flying.height, greaterThan(60));
    expect(flying.height, lessThan(300));
    expect(find.text('Isha'), findsNothing);
    expect(find.text('Ishavasyam idam sarvam'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(GlassHero)), Rect.fromCenter(center: const Offset(400, 300), width: 400, height: 300));
    expect(GlassHero.duration, const Duration(milliseconds: 520));

    // Back: the glass flies home the same way.
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 130));
    final back = tester.getRect(find.byType(GlassLayer).last);
    expect(back.height, lessThan(300));
    expect(back.height, greaterThan(60));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(GlassHero)), from);
    expect(find.text('Ishavasyam idam sarvam'), findsNothing);
  });

  testWidgets('under reduced motion the shape moves straight', (tester) async {
    await tester.pumpWidget(app(still: true));
    await tester.tap(find.text('Isha'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    final mid = tester.getRect(find.byType(GlassLayer).last);
    // Half-way on a straight line from 200 × 60 to 400 × 300.
    expect(mid.width, closeTo(300, 2));
    expect(mid.height, closeTo(180, 2));
    await tester.pumpAndSettle();
  });
}
