import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui_example/screen.dart';

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  Future<void> open(WidgetTester tester, Size size, {Brightness brightness = Brightness.dark}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: ThemeData(brightness: brightness), home: const ScreenScene()));
    await tester.pump(const Duration(milliseconds: 100));
  }

  Color page(WidgetTester tester) => tester.widget<Material>(find.descendant(of: find.byType(ScreenScene), matching: find.byType(Material)).first).color!;

  testWidgets('wide: the bar over three columns; the edit group in the bar', (tester) async {
    await open(tester, const Size(1440, 900));
    expect(find.text('Gita, chapter 2'), findsOneWidget);
    expect(find.byType(GlassSearch), findsOneWidget);
    expect(find.text('Blend'), findsOneWidget);
    expect(find.text('Timeline'), findsOneWidget);
    expect(find.byType(GlassButtonGroup), findsNWidgets(2));
    expect(page(tester), const Color(0xFF0E0F12));
  });

  testWidgets('narrow: the preview, then the panels behind tabs', (tester) async {
    await open(tester, const Size(440, 860), brightness: Brightness.light);
    expect(find.text('Gita 2'), findsOneWidget);
    expect(find.byType(GlassSearch), findsNothing);
    expect(page(tester), const Color(0xFFF4F4F5));
    await tester.tap(find.text('Media'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(GlassSearch), findsOneWidget);
    await tester.tap(find.text('Inspector'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Blend'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('play runs the playhead into the next clip; a clip in the list seeks to it', (tester) async {
    await open(tester, const Size(1440, 900));
    expect(find.text('Gita 2.47 · 0:27.5'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Play'));
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // 8 s on: 0:35.5, in "The steady mind" (from 0:34).
    expect(find.textContaining('Gita 2.56 · 0:3'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Pause'));
    await tester.pump();
    await tester.tap(find.text('Kurukshetra at dawn').first); // in the media list
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Gita 1.1 · 0:00.0'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('export asks first, then tells how it went', (tester) async {
    await open(tester, const Size(1440, 900));
    await tester.tap(find.text('Export'));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Export the film?'), findsOneWidget);
    await tester.tap(find.text('Export').last);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Export the film?'), findsNothing);
    expect(find.text('Exporting'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Exported'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
  });
}
