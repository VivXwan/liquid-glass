import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

Widget _app(Widget child, {Color page = const Color(0xFFECECEE)}) => MaterialApp(
      home: Scaffold(
        body: GlassScope(surface: page, reduceTransparency: true, child: Center(child: child)),
      ),
    );

BoxDecoration _cover(WidgetTester tester) => tester
    .widget<DecoratedBox>(find.descendant(of: find.byType(GlassCard), matching: find.byType(DecoratedBox)).first)
    .decoration as BoxDecoration;

void main() {
  testWidgets('a card is its size, its content padded, its text near-black on light glass', (tester) async {
    await tester.pumpWidget(_app(const GlassCard(width: 256, height: 176, padding: EdgeInsets.all(20), child: Text('Sunday'))));
    expect(tester.getSize(find.byType(GlassCard)), const Size(256, 176));
    expect(tester.getTopLeft(find.text('Sunday')) - tester.getTopLeft(find.byType(GlassCard)), const Offset(20, 20));
    final style = tester.widget<RichText>(find.descendant(of: find.text('Sunday'), matching: find.byType(RichText))).text.style!;
    expect(style.color, const Color(0xFF171717));
  });

  testWidgets('plain, light: white at 85% over the backdrop frosted and saturated, no line', (tester) async {
    await tester.pumpWidget(_app(const GlassCard(width: 200, height: 120)));
    final cover = _cover(tester);
    expect(cover.color, Colors.white.withValues(alpha: 0.85));
    expect((cover.border as Border).top.color.a, 0);
    expect(cover.borderRadius, BorderRadius.circular(28));
    expect(find.descendant(of: find.byType(GlassCard), matching: find.byType(BackdropFilter)), findsOneWidget);
  });

  testWidgets('plain, dark: dark grey at 62% with a white line at 45%, white text; a tint of yours applies', (tester) async {
    await tester.pumpWidget(_app(const GlassCard(width: 200, height: 120, child: Text('6')), page: const Color(0xFF121315)));
    var cover = _cover(tester);
    expect(cover.color, const Color(0xFF282828).withValues(alpha: 0.62));
    expect((cover.border as Border).top.color, const Color(0x73FFFFFF));
    final style = tester.widget<RichText>(find.descendant(of: find.text('6'), matching: find.byType(RichText))).text.style!;
    expect(style.color, Colors.white);

    await tester.pumpWidget(_app(const GlassCard(width: 200, height: 120, tint: 0.3), page: const Color(0xFF121315)));
    cover = _cover(tester);
    expect(cover.color, const Color(0xFF282828).withValues(alpha: 0.3));
  });

  testWidgets('a card holds still under a press', (tester) async {
    GlassLayer.debugAssumeDrawn = true;
    addTearDown(() => GlassLayer.debugAssumeDrawn = false);
    await tester.pumpWidget(MaterialApp(
      home: GlassScope(child: Center(child: GlassCard(width: 200, height: 120, child: Text('in', key: GlobalKey())))),
    ));
    final rest = tester.getRect(find.text('in'));
    final g = await tester.startGesture(rest.center);
    await g.moveBy(const Offset(120, 0));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getRect(find.text('in')), rest);
    await g.up();
    await tester.pumpAndSettle();
  });

  test('merge: the values the other sets win, defaults do not undo the card\'s', () {
    final card = GlassCard.optics0.merge(const GlassOptics(saturation: 2, dark: GlassDarkOptics(tint: 0.4)));
    expect(card.saturation, 2);
    expect(card.bendMode, GlassBendMode.radial);
    expect(card.cursorLight, isFalse);
    expect(card.bendCurve, 12);
    expect(card.dark?.tint, 0.4);
    final bezel = GlassCard.optics0.merge(const GlassOptics(bendMode: GlassBendMode.bezel, shadowFlush: true));
    expect(bezel.bendMode, GlassBendMode.bezel);
    expect(bezel.shadowFlush, isTrue);
    expect(GlassCard.optics0.merge(null), same(GlassCard.optics0));
    const a = GlassOptics(dark: GlassDarkOptics(tint: 0.5, borderColor: Colors.red));
    expect(a.merge(const GlassOptics(dark: GlassDarkOptics(tint: 0.2))).dark, const GlassDarkOptics(tint: 0.2, borderColor: Colors.red));
  });
}
