import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

Widget _app(Widget child, {bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(body: GlassScope(surface: const Color(0xFFECECEE), child: Center(child: child))),
      ),
    );

void main() {
  testWidgets('one body of glass around its items, 40 px tall at md; a tap runs an item', (tester) async {
    final pressed = <String>[];
    await tester.pumpWidget(_app(GlassButtonGroup(children: [
      GlassButtonGroupItem(onPressed: () => pressed.add('a'), child: const Text('Archive')),
      const GlassButtonGroupSeparator(),
      GlassButtonGroupItem(onPressed: () => pressed.add('r'), child: const Text('Report')),
    ])));
    expect(find.byType(GlassLayer), findsOneWidget);
    expect(tester.getSize(find.byType(GlassLayer)).height, 40);
    expect(tester.getSize(find.text('Archive')).height, 14);
    await tester.tap(find.text('Report'));
    expect(pressed, ['r']);
  });

  testWidgets('nested groups: each its own glass, spaced 8 px', (tester) async {
    await tester.pumpWidget(_app(GlassButtonGroup(children: [
      GlassButtonGroup(children: [GlassButtonGroupItem(onPressed: () {}, child: const Text('Back'))]),
      GlassButtonGroup(children: [GlassButtonGroupItem(onPressed: () {}, child: const Text('Archive'))]),
    ])));
    final layers = find.byType(GlassLayer);
    expect(layers, findsNWidgets(2));
    expect(tester.getTopLeft(layers.at(1)).dx - tester.getTopRight(layers.at(0)).dx, 8);
  });

  testWidgets('a toolbar: one tab stop, the arrow keys move between items, round the ends', (tester) async {
    final a = FocusNode(), b = FocusNode(), c = FocusNode();
    addTearDown(() {
      for (final n in [a, b, c]) {
        n.dispose();
      }
    });
    await tester.pumpWidget(_app(Column(mainAxisSize: MainAxisSize.min, children: [
      GlassButtonGroup(children: [
        GlassButtonGroup(children: [GlassButtonGroupItem(focusNode: a, onPressed: () {}, child: const Text('A'))]),
        GlassButtonGroup(children: [
          GlassButtonGroupItem(focusNode: b, onPressed: null, child: const Text('B')),
          GlassButtonGroupItem(focusNode: c, onPressed: () {}, child: const Text('C')),
        ]),
      ]),
      TextButton(onPressed: () {}, child: const Text('after')),
    ])));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(a.hasFocus, isTrue);
    // A disabled item stays reachable.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(b.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(a.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(c.hasFocus, isTrue);
    // Tab leaves the toolbar, and comes back to the item focused last.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(c.hasFocus, isFalse);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pump();
    expect(c.hasFocus, isTrue);
  });

  testWidgets('an icon shows its word under the pointer; the body grows with it', (tester) async {
    await tester.pumpWidget(_app(GlassButtonGroup(children: [
      GlassButtonGroupItem(reveal: 'Back', onPressed: () {}, child: const Icon(Icons.arrow_back)),
    ])));
    final rest = tester.getSize(find.byType(GlassLayer));
    expect(rest, const Size(40, 40));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.byType(Icon)));
    await mouse.moveTo(tester.getCenter(find.byType(Icon)));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(GlassLayer)).width, greaterThan(80));
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(GlassLayer)), rest);
    await mouse.removePointer();
  });

  testWidgets('a disabled item is faded and does nothing; a screen reader hears its word', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(GlassButtonGroup(children: [
      const GlassButtonGroupItem(reveal: 'Snooze', child: Icon(Icons.schedule)),
    ])));
    expect(tester.widget<Opacity>(find.descendant(of: find.byType(GlassButtonGroupItem), matching: find.byType(Opacity)).first).opacity, 0.4);
    expect(find.bySemanticsLabel('Snooze'), findsOneWidget);
    semantics.dispose();
  });
}
