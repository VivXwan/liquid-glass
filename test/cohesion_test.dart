import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/src/engine/constants.dart';
import 'package:liquid_glass_ui/src/engine/glass_neighbours.dart';

void main() {
  // No shader in tests: the glass moves as if it were drawn.
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  group('Cohesion', () {
    test('softness is 1.2 × the height, between 2 and 6 px', () {
      expect(Cohesion.softness(1), 2);
      expect(Cohesion.softness(4), closeTo(4.8, 1e-9));
      expect(Cohesion.softness(48), 6);
    });

    test('two 48 px buttons melt under 6 px apart, fully from 3 px', () {
      expect(Cohesion.bridge(6, 48), isNull);
      expect(Cohesion.bridge(10, 48), isNull);
      final at4 = Cohesion.bridge(4, 48)!;
      expect(at4.k, closeTo(6 * (1 - 0.259259), 1e-4));
      expect(at4.join, 0);
      expect(Cohesion.bridge(3, 48)!.k, 6);
      expect(Cohesion.bridge(-2, 48)!.k, 6);
    });

    test('the light runs on once the bridge has body (a quarter of the softness apart)', () {
      expect(Cohesion.bridge(3, 48)!.join, 0);
      expect(Cohesion.bridge(1.5, 48)!.join, closeTo(Cohesion.light, 1e-9));
      expect(Cohesion.bridge(2.25, 48)!.join, closeTo(Cohesion.light / 2, 1e-9));
    });
  });

  group('GlassGroup', () {
    testWidgets('the top scope is a group, and a nested group is its own', (tester) async {
      final outer = GlobalKey(), inner = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: GlassScope(
            surface: const Color(0xFFECECEE),
            child: Column(
              children: [
                SizedBox(key: outer, height: 10),
                GlassGroup(child: SizedBox(key: inner, height: 10)),
              ],
            ),
          ),
        ),
      );
      final a = RenderGlassGroup.of(outer.currentContext!.findRenderObject()!);
      final b = RenderGlassGroup.of(inner.currentContext!.findRenderObject()!);
      expect(a, isNotNull);
      expect(b, isNotNull);
      expect(identical(a, b), isFalse);
    });
  });
}
