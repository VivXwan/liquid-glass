import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

Widget _app(Widget child) => MaterialApp(
      home: Scaffold(body: GlassScope(surface: const Color(0xFFECECEE), child: Center(child: child))),
    );

GlassDroplet _droplet(WidgetTester tester) => tester.widget<GlassLayer>(find.byType(GlassLayer)).droplet;

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('pressed, the droplet melts in while the action runs, and stays in after it succeeds', (tester) async {
    final work = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(_app(GlassActionButton(
      pendingLabel: const Text('Deploying'),
      successLabel: const Text('Deployed'),
      onAction: () {
        calls++;
        return work.future;
      },
      child: const Text('Deploy'),
    )));
    expect(_droplet(tester), GlassDroplet.apart);
    await tester.tap(find.byType(GlassActionButton));
    await tester.pump();
    expect(_droplet(tester), GlassDroplet.merged);
    expect(tester.widget<GlassLayer>(find.byType(GlassLayer)).busy, isTrue);
    await _run(tester, 500);
    expect(find.text('Deploying'), findsWidgets);
    // A second press while it runs does nothing.
    await tester.tap(find.byType(GlassActionButton));
    expect(calls, 1);
    work.complete();
    await tester.pump();
    await _run(tester, 1500);
    expect(find.text('Deployed'), findsWidgets);
    expect(_droplet(tester), GlassDroplet.merged);
    // The glass swelled once on the success, held while the label came in.
    expect(tester.widget<GlassLayer>(find.byType(GlassLayer)).pulse, 1);
    expect(tester.widget<GlassLayer>(find.byType(GlassLayer)).pulseHold, closeTo(0.25 + 0.07 + 0.6, 0.3));
  });

  testWidgets('a failed action splits the droplet off again, says so, and tells its owner', (tester) async {
    Object? told;
    await tester.pumpWidget(_app(GlassActionButton(
      errorLabel: const Text('Not sent, retry'),
      onAction: () => Future<void>.delayed(const Duration(milliseconds: 200), () => throw StateError('Offline')),
      onActionError: (e, _) => told = e,
      child: const Text('Send'),
    )));
    await tester.tap(find.byType(GlassActionButton));
    await _run(tester, 1000);
    expect(told, isA<StateError>());
    expect(_droplet(tester), GlassDroplet.apart);
    expect(find.text('Not sent, retry'), findsWidgets);
  });

  testWidgets('an action that throws at once fails as one whose Future fails', (tester) async {
    Object? told;
    await tester.pumpWidget(_app(GlassActionButton(
      onAction: () => throw ArgumentError('no'),
      onActionError: (e, _) => told = e,
      child: const Text('Go'),
    )));
    await tester.tap(find.byType(GlassActionButton));
    await _run(tester, 500);
    expect(told, isA<ArgumentError>());
    expect(_droplet(tester), GlassDroplet.apart);
  });

  testWidgets('resetAfter splits it off again after a success', (tester) async {
    await tester.pumpWidget(_app(GlassActionButton(
      successLabel: const Text('Added'),
      resetAfter: const Duration(milliseconds: 800),
      onAction: () async {},
      child: const Text('Add to cart'),
    )));
    await tester.tap(find.byType(GlassActionButton));
    await _run(tester, 400);
    expect(find.text('Added'), findsWidgets);
    await _run(tester, 1200);
    expect(_droplet(tester), GlassDroplet.apart);
    expect(find.text('Add to cart'), findsWidgets);
  });

  testWidgets('a new resetKey returns to idle, and the running action no longer reaches it', (tester) async {
    final work = Completer<void>();
    Widget button(int key) => _app(GlassActionButton(
          resetKey: key,
          successLabel: const Text('Deployed'),
          onAction: () => work.future,
          child: const Text('Deploy'),
        ));
    await tester.pumpWidget(button(0));
    await tester.tap(find.byType(GlassActionButton));
    await _run(tester, 200);
    await tester.pumpWidget(button(1));
    expect(_droplet(tester), GlassDroplet.apart);
    work.complete();
    await _run(tester, 600);
    expect(find.text('Deployed'), findsNothing);
    expect(_droplet(tester), GlassDroplet.apart);
  });

  testWidgets('a key runs it; disabled, it is faded and runs nothing', (tester) async {
    var calls = 0;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_app(GlassActionButton(focusNode: focus, onAction: () => calls++, child: const Text('Go'))));
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(calls, 1);
    await _run(tester, 600);

    await tester.pumpWidget(_app(const GlassActionButton(onAction: null, child: Text('Go'))));
    await tester.tap(find.byType(GlassActionButton), warnIfMissed: false);
    expect(calls, 1);
    expect(tester.widget<Opacity>(find.ancestor(of: find.byType(GlassLayer), matching: find.byType(Opacity)).first).opacity, 0.4);
  });

  testWidgets('a screen reader hears the idle label as its name, and what it is doing as it changes', (tester) async {
    final semantics = tester.ensureSemantics();
    final work = Completer<void>();
    await tester.pumpWidget(_app(GlassActionButton(
      pendingLabel: const Text('Deploying'),
      onAction: () => work.future,
      child: const Text('Deploy'),
    )));
    expect(tester.getSemantics(find.bySemanticsLabel('Deploy')), matchesSemantics(label: 'Deploy', isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true, hasFocusAction: true, isFocusable: true));
    await tester.tap(find.byType(GlassActionButton));
    await tester.pump();
    expect(find.bySemanticsLabel('Deploying'), findsOneWidget);
    work.complete();
    await _run(tester, 600);
    semantics.dispose();
  });
}
