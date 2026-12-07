import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui_example/tuner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  setUp(() {
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
  });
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

  /// A wide window, tall enough that every slider is built.
  Future<void> open(WidgetTester tester, {String view = 'Lens'}) async {
    tester.view.physicalSize = const Size(1280, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: TunerScene()));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    if (view != 'Lens') {
      await tester.tap(find.text(view));
      await tester.pump(const Duration(milliseconds: 600));
    }
  }

  Finder sliderOf(String label) => find.descendant(
        of: find.ancestor(of: find.textContaining(label.toUpperCase(), findRichText: true).first, matching: find.byType(Column)).first,
        matching: find.byType(Slider),
      );

  Future<void> slideToEnd(WidgetTester tester, String label) async {
    final s = sliderOf(label);
    await tester.tapAt(tester.getRect(s).centerRight - const Offset(12, 0));
    await tester.pump();
  }

  testWidgets('the lens: its six sliders, dragged within the picture, larger while held', (tester) async {
    await open(tester);
    expect(find.byType(Slider), findsNWidgets(6));
    final lens = find.byWidgetPredicate((w) => w is GlassLayer && w.tint == 0.03);
    expect(tester.getSize(lens).width, 150);
    final from = tester.getCenter(lens);
    final g = await tester.startGesture(from);
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(40, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // Held: lifted, 6% larger; kept inside the picture however far it is dragged.
    expect(tester.getSize(lens).width, closeTo(159, 0.5));
    final picture = tester.getRect(find.ancestor(of: lens, matching: find.byType(ClipRRect)).first);
    expect(tester.getRect(lens).right, lessThan(picture.right));
    await g.up();
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getSize(lens).width, 150);
    expect(tester.getCenter(lens).dx, greaterThan(from.dx + 100));

    await slideToEnd(tester, 'Size');
    expect(tester.getSize(lens).width, closeTo(240, 1));
    await tester.tap(find.text('Copy values'));
    await tester.pump();
    expect(copied, contains('bendMode: GlassBendMode.bezel,'));
    expect(copied, contains('SizedBox.square(dimension: 240'));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('the card: today above, the tuning below, every value on a slider', (tester) async {
    await open(tester, view: 'Card');
    // Tint and line alpha, line width, rim shine; then the site's 23 in four sections.
    expect(find.byType(Slider), findsNWidgets(4 + 6 + 6 + 8 + 3));
    GlassCard after() => tester.widget<GlassCard>(find.byType(GlassCard).at(2));
    GlassCard before() => tester.widget<GlassCard>(find.byType(GlassCard).at(0));
    expect(after().optics!.saturation, 1.5);
    await slideToEnd(tester, 'Saturation');
    expect(after().optics!.saturation, greaterThan(2.3));
    expect(before().optics!.saturation, 1.5);
    await tester.tap(find.byTooltip('Back to default: 1.50'));
    await tester.pump();
    expect(after().optics!.saturation, 1.5);

    // A preset sets them all; colours are kept per theme.
    await tester.tap(find.text('Glisse · Regular'));
    await tester.pump();
    expect(after().optics!.bendMode, GlassBendMode.bezel);
    expect(after().blur, 16);
    expect(after().tint, 0.6);
    await tester.tap(find.text('Dark'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(after().tint, 0.62);
    expect(after().optics!.dark!.tintColor, const Color(0xFF282828));
    expect(after().optics!.tintColor, isNull);
  });

  testWidgets('the card copies out as Dart for a GlassCard', (tester) async {
    await open(tester, view: 'Card');
    await tester.tap(find.text('Before 2.2.1'));
    await tester.pump();
    await tester.tap(find.text('Copy values'));
    await tester.pump();
    expect(copied, startsWith('GlassCard(\n  tint: 0.7,\n  blur: 5.0,'));
    expect(copied, contains('bendDepth: 1.35,'));
    expect(copied, contains('borderColor: Color(0x99FFFFFF),'));
    expect(copied, contains('dark: GlassDarkOptics(tint: 0.7, tintColor: Color(0xFF000000), borderColor: Color(0x40FFFFFF))'));
    expect(find.text('Copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Copy values'), findsOneWidget);
  });

  testWidgets('the dialog: open in its frame from the start, its own tuning and dim, live', (tester) async {
    await open(tester, view: 'Dialog');
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Publish this article?'), findsOneWidget);
    // Inside the frame, not over the window.
    final frame = tester.getRect(find.ancestor(of: find.text('Open the dialog'), matching: find.byType(Navigator)).first);
    expect(frame.contains(tester.getCenter(find.byType(GlassDialog))), isTrue);
    expect(frame.width, lessThan(1280 - 380));
    expect(tester.widget<GlassDialog>(find.byType(GlassDialog)).blur, 10.25);
    await slideToEnd(tester, 'Frosted radius');
    await tester.pump();
    expect(tester.widget<GlassDialog>(find.byType(GlassDialog)).blur, 20);
    await slideToEnd(tester, 'Dim');
    await tester.tap(find.text('Copy values'));
    await tester.pump();
    expect(copied, startsWith('// showGlassDialog(context: context, dim: 1.0,'));
    expect(copied, contains('GlassDialog(\n  tint: 0.6,\n  blur: 20.0,'));
    await tester.pump(const Duration(seconds: 2));

    // Closed with its buttons, opened again with the one under it.
    await tester.tap(find.text('Not yet'));
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('Publish this article?'), findsNothing);
    await tester.tap(find.text('Open the dialog'));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Publish this article?'), findsOneWidget);
  });

  testWidgets('the tuning is kept across launches: read as it opens, written after a change', (tester) async {
    SharedPreferences.setMockInitialValues({
      'glass-tuner': '{"values": {"saturation": 2.0, "nonsense": 9}, "light": {"tintAlpha": 0.4}, "bendMode": "bezel"}',
      'glass-tuner-dialog': '{"dim": 0.55}',
      'glass-tuner-lens': '{"size": 200, "zoom": 99}',
      'glass-tuner-view': 'card',
    });
    await open(tester);
    // Opened on the card it was left on, with its tuning; what is not known is left alone.
    GlassCard after() => tester.widget<GlassCard>(find.byType(GlassCard).at(2));
    expect(after().optics!.saturation, 2.0);
    expect(after().optics!.bendMode, GlassBendMode.bezel);
    expect(after().tint, 0.4);
    await tester.tap(find.text('Lens'));
    await tester.pump(const Duration(milliseconds: 600));
    final lens = find.byWidgetPredicate((w) => w is GlassLayer && w.tint == 0.03);
    expect(tester.getSize(lens).width, 200);
    await tester.tap(find.text('Dialog'));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Copy values'));
    await tester.pump();
    expect(copied, startsWith('// showGlassDialog(context: context, dim: 0.55,'));
    await tester.pump(const Duration(seconds: 2));

    // A change is written a moment later.
    await slideToEnd(tester, 'Frosted radius');
    await tester.pump(const Duration(milliseconds: 400));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('glass-tuner-view'), 'dialog');
    expect(prefs.getString('glass-tuner-dialog'), contains('"frostedRadius":40.0'));
    expect(prefs.getString('glass-tuner-lens'), contains('"zoom":2.0'));
  });
}
