import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

const _yamas = {
  'ahimsa': 'Non-violence: harming no living being, in deed, in word, or in thought.',
  'satya': 'Truthfulness: speech and thought that keep to what is, and do no harm.',
  'asteya': 'Non-stealing: taking nothing that is not freely given.',
};

Widget _pills({GlassAccordionController? controller, List<String>? seen}) => MaterialApp(
      home: Scaffold(
        body: GlassScope(
          surface: const Color(0xFFECECEE),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 576,
              height: 544,
              child: GlassAccordion(
                controller: controller,
                onChanged: seen == null ? null : (v) => seen.add(v.join(',')),
                child: Stack(
                  children: [
                    Row(
                      children: [
                        const Column(mainAxisSize: MainAxisSize.min, children: [GlassAccordionPrevious(), GlassAccordionNext()]),
                        GlassAccordionList(
                          items: [
                            for (final e in _yamas.entries) GlassAccordionItem(value: e.key, trigger: Text(e.key), content: Text(e.value)),
                          ],
                        ),
                      ],
                    ),
                    const Positioned(right: 16, top: 16, child: GlassAccordionClose()),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

Widget _tiles({bool multiple = false, bool collapsible = true}) => MaterialApp(
      home: Scaffold(
        body: GlassScope(
          surface: const Color(0xFFECECEE),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 448,
              child: GlassAccordion(
                variant: GlassAccordionVariant.tiles,
                initialValue: const ['dharma'],
                multiple: multiple,
                collapsible: collapsible,
                child: const GlassAccordionList(
                  items: [
                    GlassAccordionItem(value: 'dharma', trigger: Text('What does dharma mean?'), content: Text('What holds the world together.')),
                    GlassAccordionItem(value: 'moksha', trigger: Text('What is moksha?'), content: Text('Liberation from the round of birth and death.')),
                    GlassAccordionItem(value: 'tat', trigger: Text('What does tat tvam asi say?'), content: Text('Thou art that.')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

Rect _card(WidgetTester tester, String value) => tester.getRect(find.ancestor(of: find.text(value), matching: find.byType(GlassCard)).first);
double _shown(WidgetTester tester, Type type) =>
    tester.widget<AnimatedOpacity>(find.descendant(of: find.byType(type), matching: find.byType(AnimatedOpacity)).first).opacity;

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('pills are 56 px tall and 12 apart; one grows into a card while the others make room', (tester) async {
    await tester.pumpWidget(_pills());
    final a = _card(tester, 'ahimsa'), s = _card(tester, 'satya'), t = _card(tester, 'asteya');
    expect(a.height, 56);
    expect(s.top - a.bottom, 12);
    expect(_shown(tester, GlassAccordionClose), 0);
    await tester.tap(find.text('satya'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // Half way, it is between its pill and its card.
    final mid = _card(tester, 'satya');
    expect(mid.width, greaterThan(s.width));
    expect(mid.width, lessThan(400));
    await tester.pumpAndSettle();
    final open = _card(tester, 'satya');
    // The card: 400 wide for long text, 28 px in around it.
    expect(open.width, 400);
    expect(open.height, greaterThan(56 + 28));
    // The ones below make room; the ones above keep their place.
    expect(_card(tester, 'asteya').top - open.bottom, moreOrLessEquals(12, epsilon: 0.01));
    expect(_card(tester, 'asteya').top, greaterThan(t.top));
    expect(_card(tester, 'ahimsa').top, a.top);
    expect(_shown(tester, GlassAccordionClose), 1);
  });

  testWidgets('the up and down buttons step from card to card; the close button hands it back', (tester) async {
    final seen = <String>[];
    final controller = GlassAccordionController(value: ['ahimsa']);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_pills(controller: controller, seen: seen));
    await tester.pumpAndSettle();
    // Nothing above the first: the up button is dimmed.
    expect(tester.widget<GlassButton>(find.descendant(of: find.byType(GlassAccordionPrevious), matching: find.byType(GlassButton))).onPressed, isNull);
    await tester.tap(find.byType(GlassAccordionNext));
    await tester.pumpAndSettle();
    expect(controller.value, ['satya']);
    await tester.tap(find.byType(GlassAccordionNext));
    await tester.pumpAndSettle();
    expect(controller.value, ['asteya']);
    await tester.tap(find.byType(GlassAccordionPrevious));
    await tester.pumpAndSettle();
    expect(controller.value, ['satya']);
    await tester.tap(find.byType(GlassAccordionClose));
    await tester.pumpAndSettle();
    expect(controller.value, isEmpty);
    expect(seen, ['satya', 'asteya', 'satya', '']);
    expect(_card(tester, 'satya').height, 56);
  });

  testWidgets('from the keyboard: Enter opens, the focus goes into the card, Escape gives it back to the pill', (tester) async {
    await tester.pumpWidget(_pills());
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    // (The buttons are hidden while no card is open: the first pill takes the focus.)
    final label = FocusManager.instance.primaryFocus;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final second = FocusManager.instance.primaryFocus;
    expect(second, isNot(label));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_card(tester, 'satya').width, 400);
    expect(FocusManager.instance.primaryFocus, isNot(second));
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'GlassAccordion card');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_card(tester, 'satya').height, 56);
    expect(FocusManager.instance.primaryFocus, second);
  });

  testWidgets('tiles: the open one stands 10 px off its neighbours, round all over; closed ones overlap by 1 px', (tester) async {
    await tester.pumpWidget(_tiles());
    final d = _card(tester, 'What does dharma mean?'), m = _card(tester, 'What is moksha?'), t = _card(tester, 'What does tat tvam asi say?');
    expect(d.top, 10);
    expect(m.top - d.bottom, 10);
    expect(t.top - m.bottom, -1);
    expect(m.height, 46);
    final r = tester.widget<GlassCard>(find.ancestor(of: find.text('What is moksha?'), matching: find.byType(GlassCard)).first).borderRadius;
    expect(r.topLeft.x, 18);
    expect(r.bottomLeft.x, 0);
    expect(tester.getSemantics(find.text('What does dharma mean?')).flagsCollection.isExpanded, isNotNull);
  });

  testWidgets('tiles: another press closes the open one, and the height springs a little past its size', (tester) async {
    await tester.pumpWidget(_tiles());
    await tester.tap(find.text('What is moksha?'));
    await tester.pump();
    var peak = 0.0;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      peak = peak > _card(tester, 'What is moksha?').height ? peak : _card(tester, 'What is moksha?').height;
    }
    await tester.pumpAndSettle();
    final m = _card(tester, 'What is moksha?');
    expect(peak, greaterThan(m.height + 2));
    expect(_card(tester, 'What does dharma mean?').height, 46);
    // Pressed again it closes.
    await tester.tap(find.text('What is moksha?'));
    await tester.pumpAndSettle();
    expect(_card(tester, 'What is moksha?').height, 46);
  });

  testWidgets('tiles: several open with multiple; collapsible false keeps one open', (tester) async {
    await tester.pumpWidget(_tiles(multiple: true));
    await tester.tap(find.text('What is moksha?'));
    await tester.pumpAndSettle();
    expect(_card(tester, 'What does dharma mean?').height, greaterThan(46));
    expect(_card(tester, 'What is moksha?').height, greaterThan(46));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_tiles(collapsible: false));
    await tester.tap(find.text('What does dharma mean?'));
    await tester.pumpAndSettle();
    expect(_card(tester, 'What does dharma mean?').height, greaterThan(46));
  });
}
