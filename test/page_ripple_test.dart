import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

Widget _page({bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(800, 600), disableAnimations: still),
        child: GlassPageRipple(
          child: Builder(
            builder: (context) => Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => GlassPageRipple.gather(context, e.position),
              child: const SizedBox.expand(child: ColoredBox(color: Color(0xFFECECEE))),
            ),
          ),
        ),
      ),
    );

GlassGatherFrame? _frame(WidgetTester tester) => GlassPageRipple.debugFrameOf(tester.element(find.byType(SizedBox).last));

void main() {
  setUp(() => GlassPageRipple.debugAssumeShader = true);
  tearDown(() => GlassPageRipple.debugAssumeShader = false);

  test('the curves: in over 360 ms, let go over 220, the crest out over 1100', () {
    const reach = 420 * 1.15;
    expect(GlassGather.frame(0, 0, reach, 1)!.gather, 0);
    expect(GlassGather.frame(180, 0, reach, 1)!.gather, closeTo(0.25, 1e-9));
    final held = GlassGather.frame(359.9, 0, reach, 1)!;
    expect(held.gather, closeTo(1, 0.01));
    expect(held.ring, 0);
    // Let go: the lean falls as (1 − t / 220)², the crest starts 8% out.
    final go = GlassGather.frame(360, 0, reach, 1)!;
    expect(go.front, closeTo(0.08 * reach, 1e-9));
    expect(GlassGather.frame(360 + 110, 0, reach, 1)!.gather, closeTo(0.25, 1e-9));
    expect(GlassGather.frame(360 + 220, 0, reach, 1)!.gather, 0);
    final mid = GlassGather.frame(360 + 550, 0, reach, 1)!;
    expect(mid.front, greaterThan(0.75 * reach));
    expect(mid.ring, closeTo(0.435, 0.01));
    expect(GlassGather.frame(360 + 1100, 0, reach, 1), isNull);
    // Taking over from a page already half in, it starts there.
    expect(GlassGather.frame(0, 0.5, reach, 1)!.gather, 0.5);
  });

  testWidgets('a gather leans the page in, lets it go, and ends on its own', (tester) async {
    await tester.pumpWidget(_page());
    expect(_frame(tester), isNull);
    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_frame(tester)!.gather, greaterThan(0.2));
    expect(_frame(tester)!.ring, 0);
    await tester.pump(const Duration(milliseconds: 400));
    expect(_frame(tester)!.ring, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(_frame(tester), isNull);
  });

  testWidgets('nothing happens under reduced motion', (tester) async {
    await tester.pumpWidget(_page(still: true));
    await tester.tapAt(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_frame(tester), isNull);
  });

  testWidgets('the lean alone is told how far in it is, and runs no ripple of its own', (tester) async {
    await tester.pumpWidget(_page());
    final lean = GlassPageRipple.leanOf(tester.element(find.byType(Listener).last), const Offset(400, 300))!;
    lean.lean(1.4);
    await tester.pump(const Duration(seconds: 3));
    expect(_frame(tester)!.gather, 1.4);
    expect(_frame(tester)!.haze, 1);
    lean.ripple(0.5, 1);
    await tester.pump();
    expect(_frame(tester)!.front, closeTo(0.5 * 420 * 1.15, 1e-9));
    lean.end();
    await tester.pump();
    expect(_frame(tester), isNull);
    expect(lean.active, isFalse);
  });
}
