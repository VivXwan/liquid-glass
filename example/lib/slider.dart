
import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// The original's Slider demo (src/docs/demos/range-slider.tsx): Brightness, between a moon and a
/// sun, 384 px wide, at (48, 48) as tool/compare/slider.mjs crops the site.
class SliderScene extends StatefulWidget {
  const SliderScene({super.key});

  @override
  State<SliderScene> createState() => _SliderSceneState();
}

class _SliderSceneState extends State<SliderScene> {
  double _brightness = 40;

  @override
  Widget build(BuildContext context) {
    final page = scenePage(context);
    return GlassScope(
      surface: page,
      reduceTransparency: const bool.fromEnvironment('PLAIN') ? true : null,
      child: Material(
        color: page,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(48),
            child: DefaultTextStyle.merge(
              style: const TextStyle(fontFamily: 'Geist'),
              child: SizedBox(
                width: 384,
                child: GlassSlider(
                  label: 'Brightness',
                  value: _brightness,
                  onChanged: (v) => setState(() => _brightness = v),
                  startIcon: const _Stroked(_moon),
                  endIcon: const _Stroked(_sun),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The controls' own icons (controls/Icon.tsx), 24 × 24 strokes 2 wide.
void _moon(Path p) => p
  ..moveTo(20.5, 14.2)
  ..arcToPoint(const Offset(9.8, 3.5), radius: const Radius.circular(8.5))
  ..arcToPoint(const Offset(20.5, 14.2), radius: const Radius.circular(8.5), largeArc: true, clockwise: false)
  ..close();

void _sun(Path p) {
  p.addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 4));
  const lines = [
    [12.0, 2.5, 12.0, 4.5], [12.0, 19.5, 12.0, 21.5], [4.6, 4.6, 6.0, 6.0], [18.0, 18.0, 19.4, 19.4],
    [2.5, 12.0, 4.5, 12.0], [19.5, 12.0, 21.5, 12.0], [4.6, 19.4, 6.0, 18.0], [18.0, 6.0, 19.4, 4.6],
  ];
  for (final l in lines) {
    p
      ..moveTo(l[0], l[1])
      ..lineTo(l[2], l[3]);
  }
}

class _Stroked extends StatelessWidget {
  const _Stroked(this.shape);
  final void Function(Path) shape;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = theme.size ?? 16;
    return CustomPaint(size: Size.square(size), painter: _StrokePainter(shape, theme.color ?? Colors.black));
  }
}

class _StrokePainter extends CustomPainter {
  _StrokePainter(this.shape, this.color);
  final void Function(Path) shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final path = Path();
    shape(path);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_StrokePainter old) => old.color != color;
}

