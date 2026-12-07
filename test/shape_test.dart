import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget shape) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: 200, height: 200, child: shape)))),
      );

  Rect rectOf(WidgetTester tester, int i) => tester.getRect(find.byType(DecoratedBox).at(i));

  testWidgets('without a shader: the body and the blob, plain, where they were given', (tester) async {
    await pump(
      tester,
      const GlassShape(
        body: Rect.fromLTWH(80, 120, 40, 40),
        blob: GlassShapeBlob(rect: Rect.fromLTWH(60, 0, 80, 20), softness: 12, neck: (x: 0, width: 10)),
        child: Center(child: Text('drop')),
      ),
    );
    final box = tester.getTopLeft(find.byType(GlassShape));
    // The blob first (under), the body over it.
    expect(rectOf(tester, 0), const Rect.fromLTWH(60, 0, 80, 20).shift(box));
    expect(rectOf(tester, 1), const Rect.fromLTWH(80, 120, 40, 40).shift(box));
    final round = (tester.widget<DecoratedBox>(find.byType(DecoratedBox).at(1)).decoration as BoxDecoration).borderRadius;
    expect(round, BorderRadius.circular(20));
    expect(find.text('drop'), findsOneWidget);
    expect(tester.getSize(find.byType(GlassShape)), const Size(200, 200));
  });

  testWidgets('a radius of its own, kept within the body', (tester) async {
    await pump(tester, const GlassShape(body: Rect.fromLTWH(0, 0, 100, 30), radius: 40));
    final round = (tester.widget<DecoratedBox>(find.byType(DecoratedBox).first).decoration as BoxDecoration).borderRadius;
    expect(round, BorderRadius.circular(15));
    expect(const GlassShapeBlob(rect: Rect.zero, softness: 2), const GlassShapeBlob(rect: Rect.zero, softness: 2));
  });
}
