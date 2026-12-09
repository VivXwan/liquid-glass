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

  void window(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  const items = [
    GlassDockItem(icon: Icon(Icons.track_changes_outlined), selectedIcon: Icon(Icons.track_changes), label: 'Transits'),
    GlassDockItem(icon: Icon(Icons.add_rounded), label: 'New', prominent: true),
    GlassDockItem(icon: Icon(Icons.folder_outlined), label: 'Saved'),
  ];

  Widget app({required int place, required ValueChanged<int> onSelected, List<GlassDockAction> actions = const [], GlassDockController? controller}) => MaterialApp(
        home: Scaffold(
          body: GlassScope(
            surface: const Color(0xFFECECEE),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0xFFFF8A3D)),
                GlassDock(items: items, selectedIndex: place, onSelected: onSelected, actions: actions, controller: controller),
              ],
            ),
          ),
        ),
      );

  Widget host({List<String>? log, GlassDockController? controller}) {
    var place = 0;
    return StatefulBuilder(
      builder: (context, setState) => app(
        place: place,
        onSelected: (i) => setState(() => place = i),
        controller: controller,
        actions: [GlassDockAction(icon: const Icon(Icons.dark_mode_outlined), label: 'Dark mode', onPressed: () => log?.add('dark'))],
      ),
    );
  }

  testWidgets('a narrow window: a row at the bottom, its places in order, a tap chooses one', (tester) async {
    window(tester, const Size(400, 800));
    await tester.pumpWidget(host());
    await _run(tester, 300);

    final a = tester.getCenter(find.byTooltip('Transits')), b = tester.getCenter(find.byTooltip('New')), c = tester.getCenter(find.byTooltip('Saved'));
    expect(a.dy, closeTo(b.dy, 0.5));
    expect(a.dx < b.dx && b.dx < c.dx, isTrue);
    // It floats at the foot, 14 px clear of the edge.
    expect(tester.getRect(find.byType(GlassLayer).first).bottom, closeTo(800 - 14, 0.5));

    expect(find.byIcon(Icons.track_changes), findsOneWidget);
    await tester.tap(find.byTooltip('Saved'));
    await _run(tester, 600);
    expect(find.byIcon(Icons.track_changes), findsNothing);
    expect(find.byIcon(Icons.track_changes_outlined), findsOneWidget);
  });

  testWidgets('the current place tapped again is told apart from a new one', (tester) async {
    window(tester, const Size(400, 800));
    final chosen = <int>[], again = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: GlassScope(
          child: Stack(children: [GlassDock(items: items, selectedIndex: 1, onSelected: chosen.add, onReselected: again.add)]),
        ),
      ),
    ));
    await _run(tester, 300);
    await tester.tap(find.byTooltip('New'));
    await _run(tester, 300);
    expect(again, [1]);
    expect(chosen, isEmpty);
    await tester.tap(find.byTooltip('Saved'));
    await _run(tester, 300);
    expect(chosen, [2]);
    expect(again, [1]);
  });

  testWidgets('a wide window: a column at the left; dragged across, it docks at the right', (tester) async {
    window(tester, const Size(1024, 768));
    await tester.pumpWidget(host());
    await _run(tester, 300);

    final a = tester.getCenter(find.byTooltip('Transits')), b = tester.getCenter(find.byTooltip('New')), c = tester.getCenter(find.byTooltip('Saved'));
    expect(a.dx, closeTo(b.dx, 0.5));
    expect(a.dy < b.dy && b.dy < c.dy, isTrue);
    expect(tester.getRect(find.byType(GlassLayer).first).left, closeTo(14, 0.5));

    await tester.drag(find.byTooltip('Retract to left edge'), const Offset(800, 0));
    await _run(tester, 700);
    expect(find.byTooltip('Retract to right edge'), findsOneWidget);
    expect(tester.getRect(find.byType(GlassLayer).first).right, closeTo(1024 - 14, 0.5));
  });

  testWidgets('the handle tucks the dock into its edge, and the tab brings it back', (tester) async {
    window(tester, const Size(400, 800));
    final controller = GlassDockController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller: controller));
    await _run(tester, 300);

    await tester.tap(find.byTooltip('Retract to bottom edge'));
    await _run(tester, 400);
    expect(controller.retracted, isTrue);
    expect(find.byTooltip('Transits'), findsNothing);
    // The tab sits against the very edge.
    final tab = find.byTooltip('Show navigation');
    expect(tester.getRect(tab).bottom, closeTo(800, 0.5));

    await tester.tap(tab);
    await _run(tester, 400);
    expect(controller.retracted, isFalse);
    expect(find.byTooltip('Transits'), findsOneWidget);
  });

  testWidgets('actions sit past the places and run on a tap', (tester) async {
    window(tester, const Size(400, 800));
    final log = <String>[];
    await tester.pumpWidget(host(log: log));
    await _run(tester, 300);
    expect(tester.getCenter(find.byTooltip('Dark mode')).dx, greaterThan(tester.getCenter(find.byTooltip('Saved')).dx));
    await tester.tap(find.byTooltip('Dark mode'));
    await tester.pump();
    expect(log, ['dark']);
  });

  testWidgets('vertical tabs: options one under another, sharing the widest width; arrows choose', (tester) async {
    var value = 'a';
    await tester.pumpWidget(StatefulBuilder(
      builder: (context, setState) => MaterialApp(
        home: Scaffold(
          body: GlassScope(
            surface: const Color(0xFFECECEE),
            child: Center(
              child: GlassTabs<String>(
                direction: Axis.vertical,
                value: value,
                onChanged: (v) => setState(() => value = v),
                options: const [
                  GlassTabOption(value: 'a', label: 'A'),
                  GlassTabOption(value: 'b', label: 'Longer'),
                  GlassTabOption(value: 'c', label: 'C'),
                ],
              ),
            ),
          ),
        ),
      ),
    ));
    await _run(tester, 200);
    final a = tester.getCenter(find.text('A')), b = tester.getCenter(find.text('Longer')), c = tester.getCenter(find.text('C'));
    expect(a.dx, closeTo(b.dx, 0.5));
    expect(a.dy < b.dy && b.dy < c.dy, isTrue);

    await tester.tap(find.text('C'));
    await _run(tester, 600);
    expect(value, 'c');
  });
}
