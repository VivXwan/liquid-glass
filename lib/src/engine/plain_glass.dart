import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'corners.dart';

/// Glass where the shader cannot draw it (the web, Skia, before it loads): nearer the glass than
/// a flat fill. The page behind blurred and 1.5 × as vivid, the glass's tint over it, a sheen
/// that falls from its top, and a rim lit from the top left and in shade at the bottom right.
/// Clipped to the glass's outline ([clipGlass]); [color] is the tint's colour and alpha.
class PlainGlass extends StatelessWidget {
  const PlainGlass({super.key, required this.radius, required this.color, required this.dark, this.blur = 12, this.smoothing = 0, this.rim = true});
  final BorderRadius radius;
  final Color color;

  /// The glass reads dark (a dark page, or dark tinted glass): its light is fainter.
  final bool dark;

  /// The blur's sigma (px; 0: none).
  final double blur;
  final double smoothing;

  /// The lit rim and the sheen (off: the tint alone).
  final bool rim;

  static const _s = 1.5, _r = 0.2126 * (1 - _s), _g = 0.7152 * (1 - _s), _b = 0.0722 * (1 - _s);
  static const _saturate = ui.ColorFilter.matrix([
    _r + _s, _g, _b, 0, 0, //
    _r, _g + _s, _b, 0, 0,
    _r, _g, _b + _s, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) => clipGlass(
        radius: radius,
        smoothing: smoothing,
        child: BackdropFilter(
          filter: blur > 0 ? ui.ImageFilter.compose(outer: _saturate, inner: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur)) : _saturate,
          child: CustomPaint(
            painter: PlainGlassPainter(
              radius: radius.resolve(Directionality.maybeOf(context) ?? TextDirection.ltr),
              color: color,
              dark: dark,
              smoothing: smoothing,
              rim: rim,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      );
}

/// Paints [PlainGlass]'s tint, sheen and rim.
class PlainGlassPainter extends CustomPainter {
  PlainGlassPainter({required this.radius, required this.color, required this.dark, required this.smoothing, required this.rim});
  final BorderRadius radius;
  final Color color;
  final bool dark;
  final double smoothing;
  final bool rim;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    void shape(Rect r, Paint p) {
      if (smoothing > 0) {
        canvas.drawRSuperellipse(radius.toRSuperellipse(r), p);
      } else {
        canvas.drawRRect(radius.toRRect(r), p);
      }
    }

    shape(rect, Paint()..color = color);
    if (!rim || size.isEmpty) return;
    // The sheen: white falling away over the top 45%.
    final sheen = dark ? 0.1 : 0.32;
    shape(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          Offset(rect.center.dx, rect.top + size.height * 0.45),
          [const Color(0xFFFFFFFF).withValues(alpha: sheen), const Color(0x00FFFFFF)],
        ),
    );
    // The rim: lit at the top left, in shade at the bottom right.
    final w = size.shortestSide < 40 ? 1.0 : 1.4;
    shape(
      rect.deflate(w / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          dark
              ? const [Color(0x66FFFFFF), Color(0x14FFFFFF), Color(0x0AFFFFFF), Color(0x33FFFFFF)]
              : const [Color(0xF2FFFFFF), Color(0x66FFFFFF), Color(0x14000000), Color(0x26000000)],
          const [0, 0.4, 0.65, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(PlainGlassPainter old) =>
      old.radius != radius || old.color != color || old.dark != dark || old.smoothing != smoothing || old.rim != rim;
}
