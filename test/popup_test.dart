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
}
