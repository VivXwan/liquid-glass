import 'dart:ui' show PathMetric;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'glass_cap.dart';
import 'glass_scope.dart';
import 'glass_haptics.dart';

/// The box's side in each size (controls/Checkbox.tsx `boxSizes`).
enum GlassCheckboxSize {
  sm(18),
  md(22),
  lg(28);

  const GlassCheckboxSize(this.box);
  final double box;
}

/// The box's shape.
enum GlassCheckboxShape { rounded, circle }

/// A checkbox under a cap of clear glass (controls/Checkbox.tsx): the box fills with [color] and
/// its check draws in beneath the glass, which swells while pressed.
class GlassCheckbox extends StatefulWidget {
  const GlassCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.description,
    this.color,
    this.shape = GlassCheckboxShape.rounded,
    this.size = GlassCheckboxSize.md,
    this.swell = 1.18,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
  });

  final bool value;

  /// Null: disabled.
  final ValueChanged<bool>? onChanged;

  /// Beside the box (a tap on it toggles too), with [description] under it in grey.
  final String? label, description;

  /// The box while checked. Left out: the kit's blue.
  final Color? color;
  final GlassCheckboxShape shape;
  final GlassCheckboxSize size;

  /// The cap's swell while pressed.
  final double swell;
  final FocusNode? focusNode;
  final bool autofocus;

  /// What a screen reader calls it without a [label].
  final String? semanticLabel;

  @override
  State<GlassCheckbox> createState() => _GlassCheckboxState();
}

class _GlassCheckboxState extends State<GlassCheckbox> {
  bool _pressed = false;
  Offset? _light;
  int? _pointer;
  bool _keyDown = false;
  bool _focusRing = false;
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  bool get _enabled => widget.onChanged != null;

  @override
  void dispose() {
    _ownFocus?.dispose();
    super.dispose();
  }

  void _toggle() {
    if (widget.onChanged == null) return;
    GlassHaptic.toggle.play(context);
    widget.onChanged!(!widget.value);
  }

  void _setPressed(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  void _setLight(Offset? at) {
    if (_light != at) setState(() => _light = at);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    // Space or Enter held on the focused box lights the glass at its centre; only Space toggles.
    if (e.logicalKey == LogicalKeyboardKey.enter) {
      if (_enabled && e is KeyDownEvent) _setLight(_light ?? Offset.zero);
      if (e is KeyUpEvent && !_keyDown) _setLight(null);
      return KeyEventResult.ignored;
    }
    if (e.logicalKey != LogicalKeyboardKey.space) return KeyEventResult.ignored;
    if (!_enabled) return KeyEventResult.handled;
    if (e is KeyDownEvent) {
      _keyDown = true;
      _setLight(_light ?? Offset.zero);
      if (!_focusRing) setState(() => _focusRing = true);
    } else if (e is KeyUpEvent && _keyDown) {
      _keyDown = false;
      _setLight(null);
      _toggle();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final box = widget.size.box;
    final circle = widget.shape == GlassCheckboxShape.circle;
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    final corner = circle ? box / 2 : box * 0.3;

    final control = Focus(
      focusNode: _focus,
      autofocus: widget.autofocus,
      canRequestFocus: _enabled,
      onKeyEvent: _onKey,
      onFocusChange: (f) {
        if (!f) {
          _keyDown = false;
          _setLight(null);
          if (_focusRing) setState(() => _focusRing = false);
        }
      },
      child: MouseRegion(
        cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
        onExit: (_) => _setPressed(false),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (!_enabled || e.buttons & kPrimaryButton == 0 || _pointer != null) return;
            _pointer = e.pointer;
            if (_focusRing) _focusRing = false;
            _setPressed(true);
            // The glass lights where the press landed (the cap overhangs the box: it always lands on it).
            _setLight(e.localPosition - Offset(box / 2, box / 2));
          },
          onPointerUp: (e) {
            if (e.pointer != _pointer) return;
            _pointer = null;
            final inside = (Offset.zero & Size.square(box)).contains(e.localPosition);
            _setPressed(false);
            _setLight(null);
            if (inside) _toggle();
          },
          onPointerCancel: (e) {
            if (e.pointer != _pointer) return;
            _pointer = null;
            _setPressed(false);
            _setLight(null);
          },
          child: CustomPaint(
            foregroundPainter: _focusRing ? _FocusRing(corner) : null,
            child: GlassCap(
              box: box,
              radius: circle ? 50 : 30,
              on: widget.value,
              pressed: _pressed,
              swell: widget.swell,
              color: widget.color,
              light: _light,
              mark: _check,
            ),
          ),
        ),
      ),
    );

    Widget out = control;
    if (widget.label != null) {
      final text = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _enabled ? _toggle : null,
        child: MouseRegion(
          cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.label!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 20 / 13, letterSpacing: 0, leadingDistribution: TextLeadingDistribution.even, color: dark ? Colors.white : const Color(0xFF171717))),
                if (widget.description != null) Text(widget.description!, style: const TextStyle(fontSize: 12, height: 1.5, letterSpacing: 0, leadingDistribution: TextLeadingDistribution.even, color: Color(0xFF737373))),
              ],
            ),
          ),
        ),
      );
      out = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        // A label too long for the room wraps under itself.
        children: [control, Flexible(child: ExcludeSemantics(child: text))],
      );
    }
    return Opacity(
      opacity: _enabled ? 1 : 0.4,
      child: Semantics(
        container: true,
        checked: widget.value,
        enabled: _enabled,
        label: widget.label ?? widget.semanticLabel,
        hint: widget.description,
        onTap: _enabled ? _toggle : null,
        child: out,
      ),
    );
  }
}

/// The check stroke, drawn in as the fill arrives (Checkbox.tsx `drawMark`).
void _check(Canvas canvas, double progress, Offset c, double b) {
  if (progress <= 0.02) return;
  final path = Path()
    ..moveTo(c.dx - 0.27 * b, c.dy + 0.02 * b)
    ..lineTo(c.dx - 0.08 * b, c.dy + 0.2 * b)
    ..lineTo(c.dx + 0.29 * b, c.dy - 0.2 * b);
  final PathMetric metric = path.computeMetrics().first;
  canvas.drawPath(
    metric.extractPath(0, metric.length * progress),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = b * 0.13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Color.fromRGBO(255, 255, 255, progress),
  );
}

class _FocusRing extends CustomPainter {
  _FocusRing(this.corner);
  final double corner;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).inflate(3), Radius.circular(corner + 3)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF3291FF),
    );
  }

  @override
  bool shouldRepaint(_FocusRing old) => old.corner != corner;
}
