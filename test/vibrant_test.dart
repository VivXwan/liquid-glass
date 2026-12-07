import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

void main() {
  Widget app(Color page, Widget child) => MaterialApp(
        home: Scaffold(body: GlassScope(surface: page, child: Center(child: child))),
      );

  testWidgets('lays out as Text does, is read as its words, and takes the ambient style', (tester) async {
    const style = TextStyle(fontSize: 20);
    await tester.pumpWidget(app(
      Colors.white,
      const Column(mainAxisSize: MainAxisSize.min, children: [
        GlassVibrantText('Tat tvam asi', style: style),
        Text('Tat tvam asi', style: style),
      ]),
    ));
    expect(tester.getSize(find.byType(GlassVibrantText)), tester.getSize(find.byType(Text)));
    expect(find.bySemanticsLabel('Tat tvam asi'), findsWidgets);
    await tester.pumpWidget(app(Colors.white, const DefaultTextStyle(style: TextStyle(fontSize: 40), child: GlassVibrantText('Om'))));
    expect(tester.getSize(find.byType(GlassVibrantText)).height, 40);
    await tester.pumpWidget(app(
      Colors.white,
      const SizedBox(
        width: 60,
        child: Column(children: [
          GlassVibrantText('neti neti neti', maxLines: 1, style: style),
          Text('neti neti neti', maxLines: 1, style: style),
        ]),
      ),
    ));
    expect(tester.getSize(find.byType(GlassVibrantText)), tester.getSize(find.byType(Text)));
  });

  testWidgets('without the shader (tests, the web): plain text, inked for the page', (tester) async {
    expect(GlassVibrantText.program, isNull);
    await tester.pumpWidget(app(Colors.white, const GlassVibrantText('Om', style: TextStyle(fontSize: 20))));
    await expectLater(find.byType(GlassVibrantText), paints..paragraph());
    await tester.pumpWidget(app(Colors.black, const GlassVibrantText('Om', style: TextStyle(fontSize: 20))));
    await expectLater(find.byType(GlassVibrantText), paints..paragraph());
  });
}
