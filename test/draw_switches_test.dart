import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/src/engine/outer_shadow.dart';
import 'package:liquid_glass_ui/testing.dart';

/// Counts its paints.
class _Counter extends CustomPainter {
  int paints = 0;
  @override
  void paint(Canvas canvas, Size size) => paints++;
  @override
  bool shouldRepaint(_Counter old) => false;
}

void main() {
  tearDown(() {
    GlassStats.drawGlass = true;
    GlassStats.drawShadows = true;
  });

  test('a shadow is drawn, and nothing with shadows switched off', () {
    int drawn() {
      final canvas = TestRecordingCanvas();
      OuterShadow(BorderRadius.circular(20), TextDirection.ltr, GlassCard.shadow).paint(canvas, const Size(100, 60));
      return canvas.invocations.where((i) => i.invocation.memberName == #drawRRect).length;
    }

    expect(drawn(), GlassCard.shadow.length);
    GlassStats.drawShadows = false;
    expect(drawn(), 0);
    GlassStats.drawShadows = true;
    expect(drawn(), GlassCard.shadow.length);
  });

  testWidgets('a switch changed repaints what is on screen, even behind a repaint boundary', (tester) async {
    final counter = _Counter();
    await tester.pumpWidget(glassTestApp(RepaintBoundary(child: CustomPaint(painter: counter, size: const Size(10, 10)))));
    final before = counter.paints;

    GlassStats.drawGlass = false;
    await tester.pump();
    expect(counter.paints, before + 1);

    GlassStats.drawGlass = false; // no change: nothing to repaint
    await tester.pump();
    expect(counter.paints, before + 1);

    GlassStats.drawShadows = false;
    await tester.pump();
    expect(counter.paints, before + 2);
  });
}
