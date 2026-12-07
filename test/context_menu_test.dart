import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<List<String>> open(WidgetTester tester, {double top = 120, double height = 80}) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final seen = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: GlassScope(
          surface: const Color(0xFFECECEE),
          child: Stack(
            children: [
              Positioned(
                left: 20,
                top: top,
                width: 300,
                height: height,
                child: GlassContextMenu(
                  items: [
                    GlassMenuItem(icon: const Icon(Icons.bookmark_border), label: const Text('Save verse'), onSelected: () => seen.add('save')),
                    GlassMenuItem(icon: const Icon(Icons.share_outlined), label: const Text('Share'), onSelected: () => seen.add('share')),
                    const GlassMenuSeparator(),
                    GlassMenuItem(label: const Text('Remove'), destructive: true, onSelected: () => seen.add('remove')),
                  ],
                  child: const ColoredBox(color: Color(0xFFFF8A3D), child: Center(child: Text('Isha 1'))),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
    return seen;
  }

  testWidgets('a long press lifts the child and opens the menu below it; a choice runs and closes', (tester) async {
    final seen = await open(tester);
    expect(find.text('Share'), findsNothing);
    await tester.longPress(find.text('Isha 1'));
    await settle(tester);
    // The copy over the page, larger; the one in the page hidden under it.
    expect(find.text('Isha 1'), findsNWidgets(2));
    final card = tester.getRect(find.byType(GlassCard));
    expect(card.top, closeTo(120 + 80 + 12, 0.5));
    expect(card.left, closeTo(20, 0.5));
    expect(card.width, greaterThanOrEqualTo(220));
    expect(find.byType(BackdropFilter), findsWidgets);
    await tester.tap(find.text('Share'));
    await settle(tester);
    expect(seen, ['share']);
    expect(find.text('Share'), findsNothing);
    expect(find.text('Isha 1'), findsOneWidget);
    expect(tester.widget<Opacity>(find.ancestor(of: find.text('Isha 1'), matching: find.byType(Opacity)).first).opacity, 1);
  });

  testWidgets('a right click opens it; a tap off it or Escape closes it, choosing nothing', (tester) async {
    final seen = await open(tester);
    await tester.tap(find.text('Isha 1'), buttons: kSecondaryButton);
    await settle(tester);
    expect(find.text('Save verse'), findsOneWidget);
    await tester.tapAt(const Offset(380, 700));
    await settle(tester);
    expect(find.text('Save verse'), findsNothing);

    await tester.longPress(find.text('Isha 1'));
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Save verse'), findsNothing);
    expect(seen, isEmpty);
  });

  testWidgets('no room below: above; no room either way: the child is drawn up to make it', (tester) async {
    await open(tester, top: 640);
    await tester.longPress(find.text('Isha 1'));
    await settle(tester);
    expect(tester.getRect(find.byType(GlassCard)).bottom, closeTo(640 - 12, 0.5));
    await tester.tapAt(const Offset(380, 20));
    await settle(tester);

    await open(tester, top: 100, height: 600);
    await tester.longPress(find.text('Isha 1'));
    await settle(tester);
    final card = tester.getRect(find.byType(GlassCard));
    expect(card.bottom, lessThanOrEqualTo(800 - 12 + 0.5));
    // The copy went up: its card now sits 12 below where the copy ends.
    final copy = tester.getRect(find.text('Isha 1').last);
    expect(copy.center.dy, lessThan(400 - 1));
  });
}
