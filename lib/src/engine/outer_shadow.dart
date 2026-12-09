import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'render_glass.dart' show GlassStats;

/// One CSS `box-shadow` layer: its y offset, blur and spread (px) and colour.
typedef ShadowLayer = ({double y, double blur, double spread, Color color});

/// CSS box shadows of a rounded box, painted only outside it, as an outer `box-shadow` is: see-
/// through glass over it does not darken.
class OuterShadow extends CustomPainter {
  OuterShadow(this.radius, this.direction, this.layers);
  final BorderRadius radius;
  final TextDirection direction;
  final List<ShadowLayer> layers;

  @override
  void paint(Canvas canvas, Size size) {
    if (!GlassStats.drawShadows) return;
    final box = radius.resolve(direction).toRRect(Offset.zero & size);
    final reach = layers.fold(0.0, (m, l) => math.max(m, l.y.abs() + l.blur * 1.5 + l.spread.abs()));
    canvas.save();
    canvas.clipPath(Path.combine(PathOperation.difference, Path()..addRect((Offset.zero & size).inflate(reach + 4)), Path()..addRRect(box)));
    for (final l in layers) {
      // A CSS blur of b px is a Gaussian of sigma b / 2.
      final paint = Paint()
        ..color = l.color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, l.blur / 2);
      canvas.drawRRect(box.shift(Offset(0, l.y)).inflate(l.spread), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(OuterShadow old) => old.radius != radius || old.direction != direction || old.layers != layers;
}
