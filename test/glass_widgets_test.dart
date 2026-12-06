import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/src/engine/constants.dart';

Widget _app(Widget child, {Color surface = const Color(0xFFECECEE)}) => MaterialApp(
      theme: ThemeData(scaffoldBackgroundColor: surface),
      home: Scaffold(body: GlassScope(child: Center(child: child))),
    );

void main() {
  // No shader in tests: the glass moves as if it were drawn.
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  group('GlassSwap', () {
    testWidgets('plays nothing for its first child', (tester) async {
      await tester.pumpWidget(_app(const GlassSwap(child: Text('Save'))));
      expect(find.byType(WidgetSpan), findsNothing);
      expect(find.byType(ImageFiltered), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('plays nothing for the same words', (tester) async {
      await tester.pumpWidget(_app(const GlassSwap(child: Text('Save'))));
      await tester.pumpWidget(_app(const GlassSwap(child: Text('Save'))));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(ImageFiltered), findsNothing);
    });

    testWidgets('new words come in letter by letter, then settle', (tester) async {
      await tester.pumpWidget(_app(const GlassSwap(child: Text('Save'))));
      await tester.pumpWidget(_app(const GlassSwap(child: Text('Saved'))));
      await tester.pump(const Duration(milliseconds: 100));
      // One blurred letter per character while it plays.
      expect(find.byType(ImageFiltered), findsNWidgets(5));
      expect(find.bySemanticsLabel('Saved'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(ImageFiltered), findsNothing);
      expect(find.text('Saved'), findsOneWidget);
    });

    testWidgets('a new icon rises in as one piece', (tester) async {
      await tester.pumpWidget(_app(const GlassSwap(child: Icon(Icons.add))));
      await tester.pumpWidget(_app(const GlassSwap(child: Icon(Icons.check))));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(ImageFiltered), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(ImageFiltered), findsNothing);
    });

    testWidgets('reduced motion only fades', (tester) async {
      Widget at(String s) => MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: _app(GlassSwap(child: Text(s))),
          );
      await tester.pumpWidget(at('A'));
      await tester.pumpWidget(at('B'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(ImageFiltered), findsNothing);
      expect(find.byType(Opacity), findsWidgets);
      await tester.pumpAndSettle();
    });
  });

  group('GlassButton', () {
    testWidgets('a tap presses it', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_app(GlassButton(onPressed: () => taps++, child: const Text('Save'))));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('space and Enter press it when the key comes up', (tester) async {
      var taps = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(_app(GlassButton(focusNode: focus, onPressed: () => taps++, child: const Text('Save'))));
      focus.requestFocus();
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(taps, 0);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(taps, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(taps, 2);
    });

    testWidgets('stays pending until its future completes', (tester) async {
      var taps = 0;
      final done = Completer<void>();
      await tester.pumpWidget(_app(GlassButton(
        onPressed: () {
          taps++;
          return done.future;
        },
        child: const Text('Send'),
      )));
      await tester.tap(find.text('Send'));
      await tester.pump();
      await tester.tap(find.text('Send'));
      await tester.pump();
      expect(taps, 1);

      done.complete();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(taps, 2);
    });

    testWidgets('disabled: faded, not focusable, ignores taps', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app(const GlassButton(child: Text('Off'))));
      final opacity = tester.widget<Opacity>(
        find.ancestor(of: find.byType(GlassLayer), matching: find.byType(Opacity)).first,
      );
      expect(opacity.opacity, 0.4);
      expect(tester.getSemantics(find.text('Off')), isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, isFocusable: false, label: 'Off'));
      await tester.tap(find.text('Off'), warnIfMissed: false);
      await tester.pumpAndSettle();
      semantics.dispose();
    });

    testWidgets('label reads dark on a light page and white on a dark one', (tester) async {
      Color labelColor() => tester.widget<RichText>(find.descendant(of: find.byType(GlassButton), matching: find.byType(RichText))).text.style!.color!;

      await tester.pumpWidget(_app(GlassButton(onPressed: () {}, child: const Text('Go'))));
      expect(labelColor(), const Color(0xFF171717));

      await tester.pumpWidget(_app(GlassButton(onPressed: () {}, child: const Text('Go')), surface: const Color(0xFF0A0A0A)));
      await tester.pumpAndSettle();
      expect(labelColor(), Colors.white);
    });

    testWidgets('sizes set its height', (tester) async {
      for (final s in GlassButtonSize.values) {
        await tester.pumpWidget(_app(GlassButton(size: s, onPressed: () {}, child: const Text('x'))));
        expect(tester.getSize(find.byType(GlassLayer)).height, s.height);
      }
    });
  });

  group('GlassDroplet', () {
    Widget field(GlassDroplet mode, Map<int, GlassDropRide> rides, {int count = 3, bool reduced = false}) => MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: _app(
            GlassLayer(
              droplet: mode,
              child: SizedBox(
                width: 400,
                height: 48,
                child: Row(
                  children: [
                    const Expanded(child: SizedBox()),
                    for (var i = 0; i < count; i++)
                      GlassDrop(
                        builder: (context, ride, child) {
                          rides[i] = ride;
                          return child;
                        },
                        child: const SizedBox(width: 40, height: 40),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

    testWidgets('a row rests merged: its widgets small and hidden', (tester) async {
      final rides = <int, GlassDropRide>{};
      await tester.pumpWidget(field(GlassDroplet.merged, rides));
      await tester.pumpAndSettle();
      expect(rides.length, 3);
      for (final r in rides.values) {
        expect(r.out, 0);
        expect(r.size, closeTo(Bud.seed, 1e-9));
      }
      // Merged, every droplet waits out of the first one's place.
      expect(rides[0]!.dx, 0);
      expect(rides[2]!.dx, lessThan(0));
    });

    testWidgets('apart, the row buds off one after another and lands in place', (tester) async {
      final rides = <int, GlassDropRide>{};
      await tester.pumpWidget(field(GlassDroplet.merged, rides));
      await tester.pumpAndSettle();
      await tester.pumpWidget(field(GlassDroplet.apart, rides));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      // The first is on its way out before the last.
      expect(rides[0]!.out, greaterThan(rides[2]!.out));
      await tester.pumpAndSettle();
      for (final r in rides.values) {
        expect(r.out, closeTo(1, 1e-3));
        expect(r.size, closeTo(1, 1e-3));
        expect(r.dx.abs(), lessThan(0.05));
      }
      await tester.pumpWidget(field(GlassDroplet.merged, rides));
      await tester.pumpAndSettle();
      expect(rides[1]!.out, lessThan(1e-3));
    });

    testWidgets('reduced motion: the droplets are where they belong at once', (tester) async {
      final rides = <int, GlassDropRide>{};
      await tester.pumpWidget(field(GlassDroplet.merged, rides, reduced: true));
      await tester.pumpAndSettle();
      await tester.pumpWidget(field(GlassDroplet.apart, rides, reduced: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(rides[2]!.out, 1);
      expect(rides[2]!.size, 1);
    });

    testWidgets('a single droplet is placed by its owner: it does not ride', (tester) async {
      final rides = <int, GlassDropRide>{};
      await tester.pumpWidget(field(GlassDroplet.merged, rides, count: 1));
      await tester.pumpWidget(field(GlassDroplet.apart, rides, count: 1));
      await tester.pumpAndSettle();
      expect(rides[0], const GlassDropRide());
    });
  });
}

