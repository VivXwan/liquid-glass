import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

void main() {
  late Completer<void> work;
  late int calls;
  // Made inside each test: a completer from setUp completes outside the test's fake time.
  void fresh() {
    calls = 0;
    work = Completer<void>();
  }

  Future<void> pump(WidgetTester tester, ScrollPhysics physics) => tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: GlassRefreshIndicator(
            onRefresh: () {
              calls++;
              return work.future;
            },
            child: ListView(
              physics: AlwaysScrollableScrollPhysics(parent: physics),
              children: [for (var i = 0; i < 30; i++) SizedBox(height: 60, child: Text('Verse $i'))],
            ),
          ),
        ),
      ));

  Finder drop() => find.descendant(of: find.byType(GlassRefreshIndicator), matching: find.byType(GlassShape));
  GlassShape shape(WidgetTester tester) => tester.widget<GlassShape>(drop());

  for (final (name, physics) in [('bouncing', const BouncingScrollPhysics()), ('clamping', const ClampingScrollPhysics())]) {
    testWidgets('$name: a short pull hangs a drop on a neck and draws it back; a long one refreshes', (tester) async {
      fresh();
      await pump(tester, physics);
      expect(drop(), findsNothing);

      // Short of the line: a drop on a neck, drawn back up when let go.
      final g = await tester.startGesture(tester.getCenter(find.text('Verse 2')));
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(drop(), findsOneWidget);
      expect(shape(tester).blob?.softness, greaterThan(0));
      await g.up();
      await tester.pumpAndSettle();
      expect(drop(), findsNothing);
      expect(calls, 0);

      // Past it: the neck lets go; let go, it refreshes and turns until the work is done.
      final h = await tester.startGesture(tester.getCenter(find.text('Verse 2')));
      for (var i = 0; i < 40; i++) {
        await h.moveBy(const Offset(0, 20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(shape(tester).blob, isNull);
      await h.up();
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(calls, 1);
      expect(drop(), findsOneWidget);
      expect(shape(tester).body.center.dy, closeTo(GlassRefreshIndicator.holdAt, 1));
      expect(tester.getSemantics(find.byType(GlassRefreshIndicator)), isNotNull);
      work.complete();
      await tester.pumpAndSettle();
      expect(drop(), findsNothing);
    });
  }

  testWidgets('show() refreshes as if pulled', (tester) async {
    fresh();
    await pump(tester, const BouncingScrollPhysics());
    final done = tester.state<GlassRefreshIndicatorState>(find.byType(GlassRefreshIndicator)).show();
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls, 1);
    expect(drop(), findsOneWidget);
    work.complete();
    await tester.pumpAndSettle();
    await done;
    expect(drop(), findsNothing);
  });
}
