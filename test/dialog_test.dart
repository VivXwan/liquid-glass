import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

Widget _app({required List<Object?> seen, bool alert = false}) => MaterialApp(
      home: Scaffold(
        body: GlassScope(
          surface: const Color(0xFFECECEE),
          child: Center(
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () async => seen.add(await showGlassDialog<String>(
                  context: context,
                  alert: alert,
                  builder: (context) => GlassDialog(
                    children: const [
                      GlassDialogTitle('Rename Board'),
                      GlassDialogDescription('Everyone on the team will see the new name.'),
                      GlassDialogField(semanticLabel: 'Board name'),
                      GlassDialogFooter(
                        children: [
                          GlassDialogClose<String>(value: 'cancel', child: Text('Cancel')),
                          GlassDialogClose<String>(value: 'save', variant: GlassDialogCloseVariant.solid, child: Text('Save')),
                        ],
                      ),
                    ],
                  ),
                )),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('the pane is 448 wide in the middle of the page, its parts where the site has them', (tester) async {
    await tester.pumpWidget(_app(seen: []));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final pane = tester.getRect(find.byType(GlassCard));
    expect(pane.width, 448);
    expect(pane.center.dx, moreOrLessEquals(400, epsilon: 0.5));
    expect(pane.center.dy, moreOrLessEquals(300, epsilon: 0.5));
    final title = tester.getRect(find.text('Rename Board'));
    expect(title.left - pane.left, 23);
    expect(title.top - pane.top, 24);
    final desc = tester.getRect(find.byType(GlassDialogDescription));
    expect(desc.top - title.bottom, moreOrLessEquals(6, epsilon: 0.5));
    final field = tester.getRect(find.byType(GlassDialogField));
    expect(field.left - pane.left, 15);
    expect(field.height, 48);
    final cancel = tester.getRect(find.widgetWithText(GlassDialogClose<String>, 'Cancel'));
    final save = tester.getRect(find.widgetWithText(GlassDialogClose<String>, 'Save'));
    expect(cancel.width, save.width);
    expect(save.left - cancel.right, 10);
    expect(cancel.top - field.bottom, 26);
    expect(pane.bottom - save.bottom, 15);
  });

  testWidgets('a close answers with its value; outside and Escape answer null', (tester) async {
    final seen = <Object?>[];
    await tester.pumpWidget(_app(seen: seen));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(seen, ['save']);
    expect(find.byType(GlassDialog), findsNothing);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(seen, ['save', null]);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(seen, ['save', null, null]);
  });

  testWidgets('an alert does not close from outside', (tester) async {
    final seen = <Object?>[];
    await tester.pumpWidget(_app(seen: seen, alert: true));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(GlassDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(seen, ['cancel']);
  });

  testWidgets('it rises from 92% and fades in; the focus goes into it and stays there', (tester) async {
    await tester.pumpWidget(_app(seen: []));
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final early = tester.getRect(find.byType(GlassCard)).width;
    expect(early, lessThan(448 * 0.95));
    await tester.pump(const Duration(milliseconds: 220));
    // The spring overshoots.
    expect(tester.getRect(find.byType(GlassCard)).width, greaterThan(448));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(GlassCard)).width, 448);
    // The first control has the focus; Tab keeps it inside the pane.
    final inside = find.byType(GlassDialog);
    bool focusedInside() {
      final c = FocusManager.instance.primaryFocus?.context;
      return c != null && find.descendant(of: inside, matching: find.byWidget(c.widget)).evaluate().isNotEmpty;
    }

    expect(focusedInside(), isTrue);
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focusedInside(), isTrue);
    }
  });

  testWidgets('focusFirst false: nothing takes the focus as it opens', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showGlassDialog<void>(
              context: context,
              focusFirst: false,
              builder: (_) => const GlassDialog(children: [GlassDialogTitle('Shanti'), GlassDialogFooter(children: [GlassDialogClose(child: Text('Om'))])]),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final c = FocusManager.instance.primaryFocus?.context;
    final inPane = c != null && find.descendant(of: find.byType(GlassDialog), matching: find.byWidget(c.widget)).evaluate().isNotEmpty;
    expect(inPane, isFalse);
  });
}
