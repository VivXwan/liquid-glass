import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/testing.dart';

void main() {
  setUpGlassTests();

  testWidgets('glass moves as if drawn; settleGlass waits for it to rest', (tester) async {
    expect(GlassLayer.debugAssumeDrawn, isTrue);
    var taps = 0;
    await tester.pumpWidget(glassTestApp(GlassButton(onPressed: () => taps++, child: const Text('Om'))));
    final g = await tester.startGesture(tester.getCenter(find.text('Om')));
    await pumpGlass(tester, const Duration(milliseconds: 300));
    // Pressed, it lights where it was pressed.
    expect(GlassLayer.debugGlowOf(tester.element(find.text('Om'))), isNotNull);
    await g.up();
    final frames = await settleGlass(tester);
    expect(frames, greaterThan(0));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(taps, 1);
  });

  testWidgets('glassTestApp: the page and the glass theme', (tester) async {
    late BuildContext at;
    await tester.pumpWidget(glassTestApp(
      Builder(builder: (context) {
        at = context;
        return const SizedBox();
      }),
      brightness: Brightness.dark,
      theme: GlassTheme.frosted,
    ));
    expect(GlassScope.surfaceOf(at), const Color(0xFF121315));
    expect(GlassTheme.of(at).blur, GlassTheme.frosted.blur);
  });

  testWidgets('settleGlass fails on what never rests', (tester) async {
    await tester.pumpWidget(glassTestApp(const CircularProgressIndicator()));
    Object? error;
    try {
      await settleGlass(tester, timeout: const Duration(milliseconds: 200));
    } catch (e) {
      error = e;
    }
    expect(error, isA<FlutterError>());
    await tester.pumpWidget(const SizedBox());
  });
}
