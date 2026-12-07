import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'glass_layer.dart';
import 'glass_optics.dart';
import 'glass_swap.dart';
import 'glass_tempo.dart';
import 'glass_haptics.dart';

/// What a glass control runs when pressed. Return a [Future] and the control stays pending (no
/// second press) until it completes.
typedef GlassPressCallback = FutureOr<void> Function();

enum GlassIconPosition { start, end }

enum GlassButtonSize {
  sm(height: 32, paddingX: 16, fontSize: 13, gap: 6, iconSize: 14),
  md(height: 40, paddingX: 20, fontSize: 14, gap: 8, iconSize: 16),
  lg(height: 48, paddingX: 24, fontSize: 15, gap: 8, iconSize: 18),
  xl(height: 64, paddingX: 32, fontSize: 18, gap: 10, iconSize: 20);

  const GlassButtonSize({
    required this.height,
    required this.paddingX,
    required this.fontSize,
    required this.gap,
    required this.iconSize,
  });
  final double height, paddingX, fontSize, gap, iconSize;
}

/// A button made of liquid glass (glass-button.tsx). It swells under the pointer, grows when
/// pressed, and a press lets light into the glass where it lands. Clear glass bends what lies
/// behind it; tinted glass is painted in [color]. A label or an icon that changes comes in out of
/// a blur ([GlassSwap]).
class GlassButton extends StatefulWidget {
  const GlassButton({
    super.key,
    required this.child,
    this.onPressed,
    this.material = GlassMaterial.clear,
    this.size = GlassButtonSize.md,
    this.icon,
    this.iconPosition = GlassIconPosition.end,
    this.tint = 0.6,
    this.color,
    this.foregroundColor,
    this.borderColor,
    this.borderRadius,
    this.width,
    this.height,
    this.padding,
    this.tempo,
    this.optics = const GlassOptics(),
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.pull = true,
  });

  final Widget child;

  /// Null: the button is disabled.
  final GlassPressCallback? onPressed;
  final GlassMaterial material;
  final GlassButtonSize size;
  final Widget? icon;
  final GlassIconPosition iconPosition;

  /// Clear glass: how much tint covers what lies behind it (0–1).
  final double tint;

  /// Tinted glass: its colour.
  final Color? color;

  /// The label's colour. Left out: dark or white, whichever reads on the glass.
  final Color? foregroundColor;

  /// Tinted glass: a 1 px line just inside its rim.
  final Color? borderColor;

  /// Left out: a pill.
  final BorderRadius? borderRadius;

  /// A fixed width. Left out: as wide as the label and the padding.
  final double? width;

  /// Overrides the [size]'s height (a 36 px disc: `width: 36, height: 36, padding: 0`).
  final double? height;

  /// Room either side of the label. Left out: the size's own.
  final double? padding;

  /// How fast a changing label comes in. Left out: the app's ([GlassTempo.app]).
  final GlassTempo? tempo;
  final GlassOptics optics;
  final FocusNode? focusNode;
  final bool autofocus;

  /// For an icon alone: what a screen reader says.
  final String? semanticLabel;

  /// Held and dragged, the button follows the pointer a little way and swings back when let go
  /// (see [GlassLayer.pull]). `false` keeps it in its place.
  final bool pull;

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> {
  bool _keyDown = false;
  bool _pending = false;
  bool _focusRing = false;

  bool get _enabled => widget.onPressed != null && !_pending;

  void _activate() {
    if (!_enabled) return;
    GlassHaptic.press.play(context);
    final result = widget.onPressed!();
    if (result is Future) {
      setState(() => _pending = true);
      result.whenComplete(() {
        if (mounted) setState(() => _pending = false);
      });
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final key = e.logicalKey;
    if (key != LogicalKeyboardKey.space && key != LogicalKeyboardKey.enter && key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (!_enabled) return KeyEventResult.handled;
    if (e is KeyDownEvent) {
      setState(() => _keyDown = true);
    } else if (e is KeyUpEvent && _keyDown) {
      setState(() => _keyDown = false);
      _activate();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final disabled = widget.onPressed == null;
    final radius = widget.borderRadius ?? BorderRadius.circular(999);

    final content = Builder(
      builder: (context) {
        final fg = widget.foregroundColor ??
            (GlassTone.of(context) == GlassTone.dark ? Colors.white : const Color(0xFF171717));
        final icon = widget.icon == null ? null : GlassSwap(tempo: widget.tempo, child: widget.icon!);
        return DefaultTextStyle.merge(
          style: TextStyle(fontSize: size.fontSize, fontWeight: FontWeight.w600, color: fg, height: 1, letterSpacing: 0),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          child: IconTheme.merge(
            data: IconThemeData(color: fg, size: size.iconSize),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: size.gap,
              children: [
                if (icon != null && widget.iconPosition == GlassIconPosition.start) icon,
                // A label wider than the button is cut short, not spilt.
                Flexible(child: GlassSwap(tempo: widget.tempo, child: widget.child)),
                if (icon != null && widget.iconPosition == GlassIconPosition.end) icon,
              ],
            ),
          ),
        );
      },
    );

    Widget button = GlassLayer(
      material: widget.material,
      tint: widget.tint,
      color: widget.color,
      borderColor: widget.borderColor,
      borderRadius: widget.borderRadius,
      enabled: _enabled,
      pressed: _keyDown,
      optics: widget.optics,
      pull: widget.pull,
      child: SizedBox(
        height: widget.height ?? size.height,
        width: widget.width,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.padding ?? size.paddingX),
          child: Center(widthFactor: 1, child: content),
        ),
      ),
    );

    // A keyboard focus shows a ring 2 px outside the glass.
    button = CustomPaint(
      foregroundPainter: _focusRing ? _FocusRing(radius) : null,
      child: button,
    );

    return Opacity(
      opacity: disabled ? 0.4 : 1,
      child: Semantics(
        container: true,
        button: true,
        enabled: !disabled,
        label: widget.semanticLabel,
        child: Focus(
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          canRequestFocus: !disabled,
          onKeyEvent: _onKey,
          onFocusChange: (focused) {
            final ring = focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
            if (ring != _focusRing) setState(() => _focusRing = ring);
            if (!focused && _keyDown) setState(() => _keyDown = false);
          },
          child: MouseRegion(
            cursor: disabled ? SystemMouseCursors.forbidden : SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _enabled ? _activate : null,
              child: button,
            ),
          ),
        ),
      ),
    );
  }
}

class _FocusRing extends CustomPainter {
  _FocusRing(this.radius);
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = Radius.circular(3);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        (Offset.zero & size).inflate(3),
        topLeft: radius.topLeft + gap,
        topRight: radius.topRight + gap,
        bottomLeft: radius.bottomLeft + gap,
        bottomRight: radius.bottomRight + gap,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF3291FF),
    );
  }

  @override
  bool shouldRepaint(_FocusRing old) => old.radius != radius;
}
