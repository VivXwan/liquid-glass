import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  /// What the phone was asked to play.
  late List<String> felt;
  setUp(() {
    felt = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add((call.arguments as String).split('.').last);
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

  Widget app(Widget child, {bool haptics = true}) => MaterialApp(
        theme: ThemeData(extensions: [GlassTheme(haptics: haptics)]),
        home: Scaffold(
          body: GlassScope(surface: const Color(0xFFECECEE), child: Center(child: child)),
        ),
      );

  testWidgets('a press, a toggle and a tab are felt; disabled parts are not', (tester) async {
    var on = false, ticked = false, tab = 'a';
    await tester.pumpWidget(app(StatefulBuilder(
      builder: (context, setState) => Column(mainAxisSize: MainAxisSize.min, children: [
        GlassButton(onPressed: () {}, child: const Text('Om')),
        const GlassButton(onPressed: null, child: Text('Off')),
        GlassSwitch(value: on, onChanged: (v) => setState(() => on = v)),
        GlassCheckbox(value: ticked, onChanged: (v) => setState(() => ticked = v)),
        GlassTabs<String>(
          value: tab,
          onChanged: (v) => setState(() => tab = v),
          options: const [GlassTabOption(value: 'a', label: 'Shruti'), GlassTabOption(value: 'b', label: 'Smriti')],
        ),
      ]),
    )));
    await tester.tap(find.text('Om'));
    await _run(tester, 300);
    expect(felt, ['lightImpact']);
    await tester.tap(find.text('Off'), warnIfMissed: false);
    await _run(tester, 300);
    expect(felt, ['lightImpact']);
    await tester.tap(find.byType(GlassSwitch));
    await _run(tester, 300);
    expect(on, isTrue);
    await tester.tap(find.byType(GlassCheckbox));
    await _run(tester, 300);
    expect(ticked, isTrue);
    expect(felt, ['lightImpact', 'lightImpact', 'lightImpact']);
    await tester.tap(find.text('Smriti'));
    await _run(tester, 600);
    expect(tab, 'b');
    expect(felt.last, 'selectionClick');
  });

  testWidgets('a slider clicks at each of a few steps, and only at its ends when fine', (tester) async {
    var value = 0.0;
    var step = 1.0;
    await tester.pumpWidget(app(StatefulBuilder(
      builder: (context, setState) => SizedBox(
        width: 300,
        child: GlassSlider(value: value, min: 0, max: 4, step: step, onChanged: (v) => setState(() => value = v)),
      ),
    )));
    final box = tester.getRect(find.byType(GlassSlider));
    Future<void> slide() async {
      final g = await tester.startGesture(box.centerLeft + const Offset(4, 0));
      for (var i = 1; i <= 20; i++) {
        await g.moveTo(box.centerLeft + Offset(4 + (box.width + 40) * i / 20, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await _run(tester, 400);
    }

    await slide();
    expect(value, 4);
    expect(felt.where((f) => f == 'selectionClick').length, inInclusiveRange(3, 4));

    felt.clear();
    step = 0.01;
    value = 0;
    await tester.pumpWidget(app(StatefulBuilder(
      builder: (context, setState) => SizedBox(
        width: 300,
        child: GlassSlider(value: value, min: 0, max: 4, step: step, onChanged: (v) => setState(() => value = v)),
      ),
    )));
    await slide();
    expect(value, 4);
    expect(felt, hasLength(lessThanOrEqualTo(2)));
    expect(felt, isNotEmpty);
  });

  testWidgets('a confirmed slide is felt firmly', (tester) async {
    await tester.pumpWidget(app(SizedBox(
      width: 256,
      child: GlassSlideToConfirm(label: 'Offer', size: GlassSlideSize.xl, hint: false, onConfirm: () {}),
    )));
    final thumb = tester.getCenter(find.descendant(of: find.byType(GlassSlideToConfirm), matching: find.byType(IgnorePointer)).last);
    final g = await tester.startGesture(thumb);
    for (var i = 1; i <= 12; i++) {
      await g.moveTo(thumb + Offset(256.0 * i / 12, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await _run(tester, 2500);
    expect(felt, contains('mediumImpact'));
  });

  testWidgets('one switch in the theme turns them all off', (tester) async {
    var on = false;
    await tester.pumpWidget(app(
      haptics: false,
      StatefulBuilder(
        builder: (context, setState) => Column(mainAxisSize: MainAxisSize.min, children: [
          GlassButton(onPressed: () {}, child: const Text('Om')),
          GlassSwitch(value: on, onChanged: (v) => setState(() => on = v)),
        ]),
      ),
    ));
    await tester.tap(find.text('Om'));
    await tester.tap(find.byType(GlassSwitch));
    await _run(tester, 300);
    expect(on, isTrue);
    expect(felt, isEmpty);
  });
}
