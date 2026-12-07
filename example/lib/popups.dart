import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// The popup demos' backdrop (src/docs/demos/glass-select-basic.tsx): a fine grid on the page's
/// own colour, 13 × 7 cells of 40 px, each drawing its own top and left line, fainter towards
/// the edge. Centred on its child's [centre] (from the child's top-left).
class DemoGrid extends StatelessWidget {
  const DemoGrid({super.key, required this.centre, required this.child});
  final Offset centre;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: centre.dx - 13 * 20,
          top: centre.dy - 7 * 20,
          width: 13 * 40,
          height: 7 * 40,
          child: CustomPaint(painter: _Grid(dark ? const Color(0x1AFFFFFF) : const Color(0x1A000000))),
        ),
        child,
      ],
    );
  }
}

class _Grid extends CustomPainter {
  _Grid(this.line);
  final Color line;
  static const cols = 13, rows = 7;

  static double fade(int col, int row) {
    final d = math.sqrt(math.pow((col - (cols - 1) / 2) / (cols / 2), 2) + math.pow((row - (rows - 1) / 2) / (rows / 2), 2));
    return ((1 - d) / 0.45).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final o = fade(c, r);
        if (o <= 0) continue;
        final p = Paint()..color = line.withValues(alpha: line.a * o);
        canvas.drawRect(Rect.fromLTWH(c * 40.0, r * 40.0, 40, 1), p);
        canvas.drawRect(Rect.fromLTWH(c * 40.0, r * 40.0, 1, 40), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Grid old) => old.line != line;
}

const _page = Color(0xFFECECEE);

/// The Select demo (glass-select-basic.tsx), its button at (82, 60) as tool/compare/popup.mjs
/// crops the site (a 420 px box around the button).
class SelectScene extends StatefulWidget {
  const SelectScene({super.key});

  @override
  State<SelectScene> createState() => _SelectSceneState();
}

class _SelectSceneState extends State<SelectScene> {
  String? _value;

  @override
  Widget build(BuildContext context) {
    return _Stage(
      child: Padding(
        padding: const EdgeInsets.only(left: 82, top: 32),
        child: DemoGrid(
          centre: const Offset(128, 52),
          child: GlassSelect<String>(
            label: 'Delivery',
            placeholder: 'Choose a speed',
            value: _value,
            onChanged: (v) => setState(() => _value = v),
            options: const [
              GlassSelectOption(value: 'standard', label: 'Standard'),
              GlassSelectOption(value: 'express', label: 'Express'),
              GlassSelectOption(value: 'same-day', label: 'Same day'),
              GlassSelectOption(value: 'pickup', label: 'Pickup (closed today)', enabled: false),
            ],
          ),
        ),
      ),
    );
  }
}

/// The page the popup demos sit on, the scene at the top-left, in Geist.
class _Stage extends StatelessWidget {
  const _Stage({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = const bool.fromEnvironment('DARK');
    final page = dark ? const Color(0xFF0A0A0A) : _page;
    return GlassScope(
      surface: page,
      reduceTransparency: const bool.fromEnvironment('PLAIN') ? true : null,
      child: Material(
        color: page,
        child: Align(
          alignment: Alignment.topLeft,
          child: DefaultTextStyle.merge(style: const TextStyle(fontFamily: 'Geist'), child: child),
        ),
      ),
    );
  }
}
