import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// A bare popup with three items, opening as [opening].
class _Bare extends StatelessWidget {
  const _Bare({required this.controller, required this.opening, required this.picked});
  final GlassPopupController controller;
  final GlassPopupOpening opening;
  final List<int> picked;
  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: GlassScope(
            surface: const Color(0xFFECECEE),
            child: Center(
              child: GlassPopup(
                controller: controller,
                opening: opening,
                over: opening == GlassPopupOpening.morph ? GlassPopupOver.center : null,
                itemCount: 3,
                contentWidth: 200,
                trigger: const SizedBox(width: 120, height: 48, child: Center(child: Text('Open'))),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < 3; i++) GlassPopupItem(index: i, onSelected: () => picked.add(i), child: Text('Item $i')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

typedef _Motion = ({double open, double bridge, bool joined, bool parted, double out, bool showing, Rect? surface});
_Motion _motion(WidgetTester tester) => GlassPopup.debugMotionOf(tester.element(find.byType(GlassPopup)));
Rect _trigger(WidgetTester tester) => tester.getRect(find.byType(GlassPopup));

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  for (final opening in GlassPopupOpening.values) {
    testWidgets('${opening.name}: it opens to its surface, an item runs and shuts it, and it leaves once back in', (tester) async {
      final controller = GlassPopupController();
      final picked = <int>[];
      await tester.pumpWidget(_Bare(controller: controller, opening: opening, picked: picked));
      controller.open();
      await tester.pumpAndSettle();
      final m = _motion(tester);
      expect(m.open, closeTo(1, 1e-3));
      expect(m.out, 1);
      expect(m.parted, isTrue, reason: 'at rest the surface is its own glass');
      if (opening == GlassPopupOpening.morph) {
        // Centred over its control.
        expect(m.surface!.center.dy, closeTo(_trigger(tester).center.dy, 0.5));
      }
      await tester.tap(find.text('Item 1'));
      await tester.pumpAndSettle();
      expect(picked, [1]);
      expect(controller.isOpen, isFalse);
      expect(_motion(tester).showing, isFalse);
      expect(_motion(tester).open, 0);
    });
  }

  testWidgets('shut, a held press pulls the control after the pointer; let go on it, it opens', (tester) async {
    final controller = GlassPopupController();
    await tester.pumpWidget(_Bare(controller: controller, opening: GlassPopupOpening.stretch, picked: []));
    final rest = tester.getRect(find.text('Open'));
    final g = await tester.startGesture(rest.center);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final held = tester.getRect(find.text('Open'));
    expect(held.center.dx, closeTo(rest.center.dx, 0.5));
    // Dragged well past its edge: it comes after the pointer, longer that way and thinner across.
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(8, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final pulled = tester.getRect(find.text('Open'));
    expect(pulled.center.dx, greaterThan(rest.center.dx + 4));
    expect(pulled.width / held.width, greaterThan(1.01));
    expect(pulled.height / held.height, lessThan(1));
    expect(controller.isOpen, isFalse, reason: 'held, it stays shut');
    // Let go away from it: nothing opens, and it swings back.
    await g.moveBy(const Offset(200, 0));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    expect(controller.isOpen, isFalse);
    expect(tester.getRect(find.text('Open')), rest);

    // Pulled out and back, let go on it: it opens, from wherever the pull has it.
    final g2 = await tester.startGesture(rest.center);
    await tester.pump(const Duration(milliseconds: 16));
    await g2.moveBy(const Offset(120, 0));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g2.moveBy(const Offset(-70, 0));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g2.up();
    await tester.pump();
    expect(controller.isOpen, isTrue);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Open')).center, rest.center);
    controller.close();
    await tester.pumpAndSettle();
  });

  testWidgets('under reduced motion a press does not pull it', (tester) async {
    final controller = GlassPopupController();
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: _Bare(controller: controller, opening: GlassPopupOpening.stretch, picked: []),
    ));
    final rest = tester.getRect(find.text('Open'));
    final g = await tester.startGesture(rest.center);
    await g.moveBy(const Offset(100, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getRect(find.text('Open')).center, rest.center);
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('morph: under its light the content brightens and blooms white, and is itself again after', (tester) async {
    final controller = GlassPopupController();
    await tester.pumpWidget(_Bare(controller: controller, opening: GlassPopupOpening.morph, picked: []));
    final bloom = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Bloom');
    expect(bloom, findsNothing);
    await tester.tap(find.text('Open'));
    var most = 0.0;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      for (final e in bloom.evaluate()) {
        final a = (e.widget as dynamic).alpha as double;
        if (a > most) most = a;
      }
    }
    // At most 0.65 × half the light.
    expect(most, greaterThan(0.05));
    expect(most, lessThanOrEqualTo(0.65));
    await tester.pumpAndSettle();
    expect(bloom, findsNothing);
    expect(tester.takeException(), isNull);
    controller.close();
    await tester.pumpAndSettle();
  });
}
