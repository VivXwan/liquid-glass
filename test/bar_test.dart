import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  /// A phone: 400 × 800.
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  const destinations = [
    GlassNavigationDestination(icon: Icon(Icons.auto_stories_outlined), selectedIcon: Icon(Icons.auto_stories), label: 'Shastras'),
    GlassNavigationDestination(icon: Icon(Icons.graphic_eq), label: 'Mantras'),
    GlassNavigationDestination(icon: Icon(Icons.self_improvement), label: 'Self'),
  ];

  Widget nav({int place = 0, ValueChanged<int>? onSelected, List<Widget> actions = const [], bool labels = true, EdgeInsets inset = EdgeInsets.zero}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: const Size(400, 800), padding: inset, viewPadding: inset),
          child: Scaffold(
            extendBody: true,
            body: const ColoredBox(color: Color(0xFFFF8A3D)),
            bottomNavigationBar: GlassNavigationBar(
              selectedIndex: place,
              onDestinationSelected: onSelected ?? (_) {},
              destinations: destinations,
              actions: actions,
              showLabels: labels,
            ),
          ),
        ),
      );

  testWidgets('the navigation bar: its places share the bar, and a tap chooses one', (tester) async {
    phone(tester);
    var place = 0;
    await tester.pumpWidget(StatefulBuilder(builder: (context, setState) => nav(place: place, onSelected: (i) => setState(() => place = i))));
    // The shown place takes its selected icon; the others their own.
    expect(find.byIcon(Icons.auto_stories), findsOneWidget);
    expect(find.byIcon(Icons.auto_stories_outlined), findsNothing);
    // Evenly across the bar (400 - 32 margin - 8 padding = 360, 120 each), icons over labels.
    final a = tester.getCenter(find.text('Shastras')), b = tester.getCenter(find.text('Mantras')), c = tester.getCenter(find.text('Self'));
    expect(b.dx - a.dx, closeTo(c.dx - b.dx, 0.5));
    expect(b.dx - a.dx, closeTo(121, 1.5));
    expect(tester.getCenter(find.byIcon(Icons.graphic_eq)).dy, lessThan(b.dy));
    // It floats at the page's foot.
    final bar = tester.getRect(find.byType(GlassNavigationBar));
    expect(bar.bottom, 800);
    expect(tester.getRect(find.byType(GlassTabs<int>)).bottom, closeTo(800 - 12 - 4, 0.5));

    await tester.tap(find.text('Self'));
    await _run(tester, 800);
    expect(place, 2);
    expect(find.byIcon(Icons.auto_stories_outlined), findsOneWidget);
  });

  testWidgets('it keeps clear of the system inset; actions sit beside it; icons alone make it lower', (tester) async {
    phone(tester);
    var searched = 0;
    await tester.pumpWidget(nav(
      inset: const EdgeInsets.only(bottom: 34),
      actions: [GlassButtonGroupItem(semanticLabel: 'Search', onPressed: () => searched++, child: const Icon(Icons.search))],
    ));
    final tabs = tester.getRect(find.byType(GlassTabs<int>));
    expect(tabs.bottom, closeTo(800 - 34 - 12 - 4, 0.5));
    expect(tabs.height, 54);
    final search = tester.getRect(find.byIcon(Icons.search));
    expect(search.left, greaterThan(tabs.right));
    expect(search.center.dy, closeTo(tabs.center.dy, 1));
    await tester.tap(find.byIcon(Icons.search));
    await _run(tester, 300);
    expect(searched, 1);

    await tester.pumpWidget(nav(labels: false));
    expect(find.text('Mantras'), findsNothing);
    expect(tester.getRect(find.byType(GlassTabs<int>)).height, 44);
    // Still named for a screen reader.
    expect(find.bySemanticsLabel('Mantras'), findsOneWidget);
  });

  Widget shelves({TabController? controller}) => MaterialApp(
        home: DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Shastras'),
              bottom: GlassTabBar(controller: controller, tabs: const [GlassTab(label: 'Vedas'), GlassTab(label: 'Upanishads'), GlassTab(label: 'Gita')]),
            ),
            body: const TabBarView(children: [Text('Rig Veda'), Text('Isha'), Text('Arjuna Vishada')]),
          ),
        ),
      );

  testWidgets('the tab bar follows its TabController both ways: a tap turns the page, a swipe moves the lens', (tester) async {
    await tester.pumpWidget(shelves());
    final appBar = tester.getRect(find.byType(AppBar));
    const bar = GlassTabBar(tabs: [GlassTab(label: 'x')]);
    expect(appBar.height, closeTo(kToolbarHeight + bar.preferredSize.height, 0.5));
    expect(tester.getRect(find.byType(GlassTabBar)).bottom, closeTo(appBar.bottom, 0.5));
    expect(find.text('Rig Veda'), findsOneWidget);

    await tester.tap(find.text('Gita'));
    await tester.pumpAndSettle();
    expect(find.text('Arjuna Vishada'), findsOneWidget);
    expect(tester.widget<GlassTabs<int>>(find.byType(GlassTabs<int>)).value, 2);

    await tester.fling(find.text('Arjuna Vishada'), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Isha'), findsOneWidget);
    expect(tester.widget<GlassTabs<int>>(find.byType(GlassTabs<int>)).value, 1);
  });

  testWidgets('a controller of its own', (tester) async {
    final controller = TabController(length: 3, vsync: const TestVSync(), initialIndex: 1);
    addTearDown(controller.dispose);
    await tester.pumpWidget(shelves(controller: controller));
    expect(tester.widget<GlassTabs<int>>(find.byType(GlassTabs<int>)).value, 1);
    controller.index = 2;
    await tester.pump();
    expect(tester.widget<GlassTabs<int>>(find.byType(GlassTabs<int>)).value, 2);
  });

  testWidgets('tabs that fill the width share it, and stack the icon over the label', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 300,
          child: GlassTabs<int>(
            value: 0,
            onChanged: (_) {},
            expand: true,
            stacked: true,
            padding: 0,
            gap: 0,
            options: const [GlassTabOption(value: 0, label: 'Om', icon: Icon(Icons.circle)), GlassTabOption(value: 1, label: 'Shanti', icon: Icon(Icons.square))],
          ),
        ),
      ),
    ));
    expect(tester.getSize(find.byType(GlassTabs<int>)).width, 300);
    expect(tester.getCenter(find.text('Om')).dx, closeTo(400 - 75, 0.5));
    expect(tester.getCenter(find.text('Shanti')).dx, closeTo(400 + 75, 0.5));
    expect(tester.getCenter(find.byIcon(Icons.circle)).dy, lessThan(tester.getCenter(find.text('Om')).dy));
  });

  testWidgets('minimized: the bar folds into a round pill of the shown place; a tap on it asks to open', (tester) async {
    phone(tester);
    var opened = 0;
    Widget bar(bool folded) => MaterialApp(
          home: Scaffold(
            extendBody: true,
            body: const ColoredBox(color: Color(0xFFFF8A3D)),
            bottomNavigationBar: GlassNavigationBar(
              selectedIndex: 1,
              onDestinationSelected: (_) {},
              destinations: destinations,
              minimized: folded,
              onExpand: () => opened++,
              actions: [GlassButtonGroupItem(semanticLabel: 'Search', onPressed: () {}, child: const Icon(Icons.search))],
            ),
          ),
        );
    await tester.pumpWidget(bar(false));
    final open = tester.getRect(find.byType(GlassLayer).first);
    expect(open.width, greaterThan(250));
    await tester.pumpWidget(bar(true));
    await _run(tester, 600);
    final pill = tester.getRect(find.byType(GlassLayer).first);
    expect(pill.width, closeTo(62, 0.5));
    expect(pill.height, closeTo(62, 0.5));
    expect(pill.left, open.left);
    // The labels are gone; the search stays where it was.
    expect(find.text('Mantras').hitTestable(), findsNothing);
    expect(find.bySemanticsLabel('Search'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Mantras'));
    expect(opened, 1);
    await tester.pumpWidget(bar(false));
    await _run(tester, 600);
    expect(tester.getRect(find.byType(GlassLayer).first).width, closeTo(open.width, 0.5));
  });

  testWidgets('GlassScrollMinimize: scrolling on folds the bar, back opens it, and so does a tap', (tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(
      home: GlassScrollMinimize(
        child: Scaffold(
          extendBody: true,
          body: ListView(children: [for (var i = 0; i < 40; i++) SizedBox(height: 100, child: Text('Verse $i'))]),
          bottomNavigationBar: GlassNavigationBar(selectedIndex: 0, onDestinationSelected: (_) {}, destinations: destinations),
        ),
      ),
    ));
    double width() => tester.getRect(find.byType(GlassLayer).first).width;
    final open = width();
    // A little way is not enough.
    await tester.drag(find.text('Verse 2'), const Offset(0, -10));
    await _run(tester, 600);
    expect(width(), open);
    await tester.drag(find.text('Verse 2'), const Offset(0, -300));
    await _run(tester, 600);
    expect(width(), lessThan(70));
    await tester.drag(find.text('Verse 5'), const Offset(0, 100));
    await _run(tester, 600);
    expect(width(), open);
    await tester.drag(find.text('Verse 5'), const Offset(0, -300));
    await _run(tester, 600);
    expect(width(), lessThan(70));
    await tester.tap(find.bySemanticsLabel('Shastras'));
    await _run(tester, 600);
    expect(width(), open);
  });
}
