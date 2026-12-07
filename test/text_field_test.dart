import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  Widget app(Widget child) => MaterialApp(
        home: Scaffold(body: GlassScope(surface: const Color(0xFFECECEE), child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [child])))),
      );

  Color ring(WidgetTester tester) =>
      ((tester.widget<AnimatedContainer>(find.byType(AnimatedContainer)).decoration! as BoxDecoration).border! as Border).top.color;

  testWidgets('one line: a capsule 48 high in glass; a press on the glass focuses it, and a ring shows', (tester) async {
    final typed = <String>[];
    await tester.pumpWidget(app(GlassTextField(
      label: 'Seeker',
      hint: 'Your name',
      prefix: const Icon(Icons.person_outline),
      suffix: const Icon(Icons.close),
      onChanged: typed.add,
    )));
    expect(find.text('Seeker'), findsOneWidget);
    expect(find.text('Your name'), findsOneWidget);
    expect(tester.getSize(find.byType(GlassLayer)).height, 48);
    expect(ring(tester).a, 0);
    // Pressing the glass near its end, past the text, focuses the field.
    final glass = tester.getRect(find.byType(GlassLayer));
    await tester.tapAt(glass.centerRight - const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 200));
    expect(ring(tester).a, greaterThan(0.3));
    await tester.enterText(find.byType(TextField), 'Nachiketa');
    expect(typed.last, 'Nachiketa');
    expect(find.bySemanticsLabel(RegExp('Seeker')), findsWidgets);
  });

  testWidgets('an error turns the ring red and is read out under it; many lines grow the box', (tester) async {
    await tester.pumpWidget(app(const GlassTextField(label: 'Mantra', errorText: 'A mantra here begins with Om')));
    expect(find.text('A mantra here begins with Om'), findsOneWidget);
    expect(ring(tester), const Color(0xFFDC2626));

    await tester.pumpWidget(app(const GlassTextField(maxLines: null, minLines: 3)));
    final h3 = tester.getSize(find.byType(GlassLayer)).height;
    expect(h3, greaterThan(48));
    await tester.enterText(find.byType(TextField), 'a\nb\nc\nd\ne');
    await tester.pump();
    expect(tester.getSize(find.byType(GlassLayer)).height, greaterThan(h3));
  });

  testWidgets('disabled: dimmed, and a press does not focus it; formatters and length apply', (tester) async {
    await tester.pumpWidget(app(const GlassTextField(enabled: false, hint: 'Closed')));
    await tester.tap(find.byType(GlassLayer));
    await tester.pump();
    expect(tester.widget<Opacity>(find.ancestor(of: find.byType(GlassLayer), matching: find.byType(Opacity)).first).opacity, 0.5);
    expect(ring(tester).a, 0);

    final c = TextEditingController();
    addTearDown(c.dispose);
    await tester.pumpWidget(app(GlassTextField(controller: c, maxLength: 4, inputFormatters: [FilteringTextInputFormatter.digitsOnly])));
    await tester.enterText(find.byType(TextField), '108 beads');
    expect(c.text, '108');
    await tester.enterText(find.byType(TextField), '108108');
    expect(c.text, '1081');
  });
}
