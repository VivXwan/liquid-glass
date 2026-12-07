import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  Widget page({bool large = true, List<Widget> actions = const []}) => CustomScrollView(
        slivers: [
          GlassSliverAppBar(title: 'Upanishads', largeTitle: large, actions: actions),
          SliverList.list(children: [for (var i = 0; i < 30; i++) SizedBox(height: 80, child: Text('Verse $i'))]),
        ],
      );

  Widget app(Widget home) => MaterialApp(home: Scaffold(body: GlassScope(surface: const Color(0xFFECECEE), child: home)));

  double opacityOf(WidgetTester tester, Finder text) =>
      tester.widget<Opacity>(find.ancestor(of: text, matching: find.byType(Opacity)).first).opacity;

  testWidgets('the large title folds into the small one as the page scrolls; the scroll edge comes in', (tester) async {
    var searched = 0;
    await tester.pumpWidget(app(page(actions: [
      GlassButton(width: 44, height: 44, padding: 0, semanticLabel: 'Search', onPressed: () => searched++, child: const Icon(Icons.search)),
    ])));
    final titles = find.text('Upanishads');
    expect(titles, findsNWidgets(2));
    // At rest: the large one shown under the bar (52 high), the small one not.
    expect(opacityOf(tester, titles.at(0)), 1);
    expect(opacityOf(tester, titles.at(1)), 0);
    expect(tester.getRect(titles.at(0)).top, greaterThanOrEqualTo(52));
    expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 0);
    // No back button on the first page.
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);

    await tester.drag(find.text('Verse 2'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(opacityOf(tester, titles.at(1)), 1);
    expect(opacityOf(tester, titles.at(0)), 0);
    expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 1);
    // The bar stays, 52 high.
    expect(tester.getRect(find.byType(AnimatedOpacity)).height, 52 + 24);
    await tester.tap(find.bySemanticsLabel('Search'));
    await tester.pumpAndSettle();
    expect(searched, 1);
  });

  testWidgets('a page that can go back has a back button of glass; the small title alone', (tester) async {
    await tester.pumpWidget(app(Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => GlassScope(child: Material(child: page(large: false))))),
        child: const Text('Open'),
      ),
    )));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Upanishads'), findsOneWidget);
    expect(opacityOf(tester, find.text('Upanishads')), 1);
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
  });
}
