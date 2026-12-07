import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/src/engine/plain_glass.dart';

void main() {
  Widget app(Widget child, {bool? plain, Color page = const Color(0xFFECECEE)}) => MaterialApp(
        home: Scaffold(body: GlassScope(surface: page, reduceTransparency: plain, child: Center(child: child))),
      );

  testWidgets('where the shader cannot run: blurred and vivid, tinted, with a sheen and a lit rim', (tester) async {
    await tester.pumpWidget(app(GlassButton(onPressed: () {}, child: const Text('Om'))));
    final glass = tester.widget<PlainGlass>(find.byType(PlainGlass));
    expect(glass.rim, isTrue);
    expect(glass.dark, isFalse);
    expect(find.descendant(of: find.byType(PlainGlass), matching: find.byType(BackdropFilter)), findsOneWidget);
    // The tint, then the sheen, then the rim (a stroke).
    await expectLater(
      find.descendant(of: find.byType(PlainGlass), matching: find.byType(CustomPaint)),
      paints
        ..rrect(color: const Color(0x80FFFFFF))
        ..rrect()
        ..rrect(style: PaintingStyle.stroke),
    );
    // On a dark page its light is fainter.
    await tester.pumpWidget(app(GlassButton(onPressed: () {}, child: const Text('Om')), page: const Color(0xFF121315)));
    expect(tester.widget<PlainGlass>(find.byType(PlainGlass)).dark, isTrue);
  });

  testWidgets('cards, tinted glass and shapes take it too; drawn plainly by choice, none do', (tester) async {
    Widget all() => Column(mainAxisSize: MainAxisSize.min, children: [
          const GlassCard(width: 160, height: 80),
          GlassButton(material: GlassMaterial.tinted, onPressed: () {}, child: const Text('Go')),
          const SizedBox(width: 60, height: 60, child: GlassShape(body: Rect.fromLTWH(10, 10, 40, 40))),
        ]);
    await tester.pumpWidget(app(all()));
    expect(find.byType(PlainGlass), findsNWidgets(3));
    await tester.pumpWidget(app(all(), plain: true));
    expect(find.byType(PlainGlass), findsNothing);
  });
}
