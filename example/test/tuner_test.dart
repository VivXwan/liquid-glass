import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui_example/tuner.dart';

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  late String? copied;
  setUp(() {
    copied = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: TunerScene()));
    await tester.pump(const Duration(milliseconds: 100));
  }

  GlassCard card(WidgetTester tester) => tester.widget<GlassCard>(find.byType(GlassCard));

  testWidgets('every look value has its slider, and moving one redraws the card at once', (tester) async {
    await open(tester);
    // Tint, line, line width, rim shine; then the site's 23 in four sections.
    expect(find.byType(Slider), findsNWidgets(4 + 6 + 6 + 8 + 3));
    expect(card(tester).optics!.saturation, 1.5);
    expect(card(tester).blur, 3);

    final saturation = find.ancestor(of: find.text('Saturation'), matching: find.byType(Row)).first;
    await tester.ensureVisible(saturation);
    final slider = find.descendant(of: saturation, matching: find.byType(Slider));
    await tester.tapAt(tester.getTopRight(slider) + const Offset(-14, 20));
    await tester.pump();
    expect(card(tester).optics!.saturation, greaterThan(2.3));
    // Moved: a way back to its default.
    await tester.tap(find.descendant(of: saturation, matching: find.byTooltip('Back to default')));
    await tester.pump();
    expect(card(tester).optics!.saturation, 1.5);
  });

  testWidgets('a preset sets them all; colours are kept per theme', (tester) async {
    await open(tester);
    await tester.tap(find.text('Glisse · Regular'));
    await tester.pump();
    expect(card(tester).optics!.bendMode, GlassBendMode.bezel);
    expect(card(tester).blur, 16);
    expect(card(tester).tint, 0.6);
    // Dark: its own tint, on dark glass's own optics.
    await tester.tap(find.text('Dark'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(card(tester).tint, 0.62);
    expect(card(tester).optics!.dark!.tintColor, const Color(0xFF282828));
    expect(card(tester).optics!.tintColor, isNull);
  });

  testWidgets('the settings copy out as Dart for a GlassCard', (tester) async {
    await open(tester);
    await tester.tap(find.text('Before 2.2.1'));
    await tester.pump();
    await tester.tap(find.text('Copy values'));
    await tester.pump();
    expect(copied, startsWith('GlassCard(\n  tint: 0.7,\n  blur: 5.0,'));
    expect(copied, contains('bendMode: GlassBendMode.radial,'));
    expect(copied, contains('bendDepth: 1.35,'));
    expect(copied, contains('borderColor: Color(0x99FFFFFF),'));
    expect(copied, contains('dark: GlassDarkOptics(tint: 0.7, tintColor: Color(0xFF000000), borderColor: Color(0x40FFFFFF))'));
    expect(copied, endsWith(')'));
    expect(find.text('Copied'), findsOneWidget);
  });
}
