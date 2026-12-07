import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// Frames enough for the sheet to land or settle (the glass may keep a light breathing).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  Future<({Future<Object?>? result})> Function() app(WidgetTester tester, {List<double> detents = const [0.5, 1], bool from = false}) {
    Future<Object?>? result;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return () async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: GlassButton(
                onPressed: () => result = showGlassSheet<String>(
                  context: context,
                  from: from ? context : null,
                  detents: detents,
                  builder: (context, scroll) => ListView(
                    controller: scroll,
                    children: [
                      for (var i = 0; i < 40; i++)
                        ListTile(title: Text('Chapter $i'), onTap: () => Navigator.of(context).pop('Chapter $i')),
                    ],
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Open'));
      await settle(tester);
      // In a record: an async function returning the sheet's future would wait for it to close.
      return (result: result);
    };
  }

  Rect sheet(WidgetTester tester) => tester.getRect(find.byType(GlassCard).last);

  testWidgets('opens at its first detent, floating; dragged up to the top it meets the edges', (tester) async {
    await app(tester)();
    final half = sheet(tester);
    // Half the room below the status bar (800 - 8), 8 px clear of the sides and the bottom.
    expect(half.height, closeTo(396 - 8, 1));
    expect(half.left, 8);
    expect(half.bottom, 792);
    expect(find.byKey(const ValueKey('glass-sheet-grabber')), findsOneWidget);
    await tester.drag(find.byKey(const ValueKey('glass-sheet-grabber')), const Offset(0, -300));
    await settle(tester);
    final full = sheet(tester);
    expect(full.top, closeTo(8, 1));
    expect(full.left, 0);
    expect(full.bottom, 800);
  });

  testWidgets('dragged down below its smallest detent, it closes; popped, it gives its answer', (tester) async {
    final open = app(tester);
    final (:result) = await open();
    await tester.drag(find.text('Chapter 1'), const Offset(0, 500));
    await settle(tester);
    expect(find.text('Chapter 1'), findsNothing);
    expect(await result, isNull);

    final (result: again) = await open();
    await tester.tap(find.text('Chapter 2'));
    await settle(tester);
    expect(await again, 'Chapter 2');
  });

  testWidgets('a tap on the dimmed page closes it', (tester) async {
    await app(tester)();
    await tester.tapAt(const Offset(200, 100));
    await settle(tester);
    expect(find.text('Chapter 1'), findsNothing);
  });

  testWidgets('from a control: the glass flies out of it, the content coming in as it lands', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          // The context of the button itself, for the sheet to grow out of.
          child: Builder(
            builder: (context) => GlassButton(
              onPressed: () => showGlassSheet<void>(context: context, from: context, builder: (context, scroll) => ListView(controller: scroll, children: const [Text('Chapter 1')])),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ));
    final button = tester.getRect(find.byType(GlassButton));
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    // Early on, the flying glass is near the button, and the content not yet in.
    final flight = tester.getRect(find.byType(GlassCard).first);
    expect(flight.center.dy, lessThan(button.center.dy + 150));
    expect(flight.height, lessThan(200));
    expect(tester.widget<Opacity>(find.ancestor(of: find.text('Chapter 1'), matching: find.byType(Opacity)).first).opacity, 0);
    await settle(tester);
    expect(find.byType(GlassCard), findsOneWidget);
    expect(sheet(tester).bottom, 792);
  });
}
