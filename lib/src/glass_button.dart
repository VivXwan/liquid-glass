import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'engine/constants.dart';
import 'engine/glass_lens.dart';
import 'engine/glass_program.dart';
import 'engine/render_glass.dart';
import 'engine/spring.dart';
import 'glass_scope.dart';

/// Clear glass bends what lies behind it; tinted glass is painted in a colour of your own.
enum GlassMaterial { clear, tinted }

enum GlassButtonSize {
  sm(32, 16, 13, 6),
  md(40, 20, 14, 8),
  lg(48, 24, 15, 8),
  xl(64, 32, 18, 10);

  const GlassButtonSize(this.height, this.paddingX, this.fontSize, this.gap);
  final double height, paddingX, fontSize, gap;
}

/// A button made of liquid glass (glass-button.tsx). It swells under the pointer, grows when
/// pressed, and a press lets light into the glass where it lands.
class GlassButton extends StatefulWidget {
  const GlassButton({
    super.key,
    required this.child,
    this.onPressed,
    this.material = GlassMaterial.clear,
    this.size = GlassButtonSize.md,
    this.icon,
    this.iconAtStart = false,
    this.tint = 0.6,
    this.color,
    this.foregroundColor,
    this.borderRadius,
    this.borderColor,
    this.width,
    this.padding,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final GlassMaterial material;
  final GlassButtonSize size;
  final Widget? icon;
  final bool iconAtStart;

  /// Clear glass: how much tint covers what lies behind it (0–1).
  final double tint;

  /// Tinted glass: its colour.
  final Color? color;

  /// The label's colour. Left out: dark or white, whichever reads on the glass.
  final Color? foregroundColor;

  /// Corner radius. Left out: a pill.
  final double? borderRadius;

  /// Tinted glass: a 1 px line just inside its rim (its alpha mixes it with the glass's colour).
  final Color? borderColor;

  /// A fixed width. Left out: as wide as the label and the padding.
  final double? width;

  /// Room either side of the label. Left out: the size's own.
  final double? padding;

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  final _press = Spring();
  final _growX = Spring();
  final _growY = Spring();
  final _scale = Spring(1);
  final _glow = Spring();
  final _spread = Spring();
  final _shine = Spring();
  double _pointerMix = 0;

  bool _hovered = false;
  bool _pressed = false;
  double _flashLevel = 0;
  double _flashHold = 0;
  Offset _flashAt = Offset.zero; // from the button's centre
  double _small = 0;

  GlassScopeData? _scope;
  final GlobalKey _boxKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (GlassProgram.program == null) {
      GlassProgram.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = GlassScope.maybeOf(context);
    if (scope?.pointer != _scope?.pointer) {
      _scope?.pointer.removeListener(_wake);
      scope?.pointer.addListener(_wake);
    }
    _scope = scope;
  }

  @override
  void dispose() {
    _scope?.pointer.removeListener(_wake);
    _ticker.dispose();
    super.dispose();
  }

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  bool get _reduceMotion => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 1 / 60 : math.min((now - _last).inMicroseconds / 1e6, 1 / 30);
    _last = now;
    var moving = false;
    final box = _boxKey.currentContext?.size;
    final w = box?.width ?? widget.size.height * 3;
    final maxScale = 1 + 2 * Swell.maxGrowPx / math.max(w, 1);
    final hov = _hovered ? 1.0 : 0.0;
    final target = _pressed ? math.min(Swell.pressScale, maxScale) : (_hovered ? math.min(Swell.hoverScale, maxScale) : 1.0);
    if (_reduceMotion) {
      _press.snap(_pressed ? 1 : 0);
      _growX.snap(hov);
      _growY.snap(hov);
      _scale.snap(target);
    } else {
      moving |= _press.step(_pressed ? 1 : 0, Springs.press, dt);
      moving |= _growX.step(hov, Springs.hoverX, dt);
      moving |= _growY.step(hov, Springs.hoverY, dt);
      moving |= _scale.step(target, Springs.press, dt);
    }

    // The light of a press (GLOW): comes up, holds a moment, fades as it spreads.
    final tune = GlowTune.mixed(_small);
    final lit = _pressed || _flashHold > 0;
    final holding = _flashHold > 0;
    _flashHold = math.max(0, _flashHold - dt);
    final a = _glow.step(lit ? _flashLevel : 0, SpringSpec(lit ? tune.riseSpeed : tune.fadeSpeed, 1), dt);
    final b = _spread.step(lit || _glow.x > 0.004 ? 1 : 0, SpringSpec(tune.spreadSpeed, 1), dt);
    moving |= holding || a || (b && _glow.x > 0.004);

    // White under the press (LIGHT).
    moving |= _shine.step(
      _pressed ? PressLight.press : 0,
      _pressed
          ? SpringSpec(2 * math.pi / PressLight.rise, clamp01(1 - PressLight.riseBounce, 0.05, 1))
          : SpringSpec(2 * math.pi / PressLight.fade, 1),
      dt,
    );

    // The cursor light comes in and goes out smoothly.
    final pointerTarget = _scope?.pointer.value != null && !_reduceMotion ? 1.0 : 0.0;
    final before = _pointerMix;
    _pointerMix += (pointerTarget - _pointerMix) * math.min(1, dt * 6);
    if ((_pointerMix - pointerTarget).abs() < 0.002) _pointerMix = pointerTarget;
    moving |= _pointerMix != pointerTarget;
    final pointerMoved = _scope?.pointer.value != _lastPointer;
    _lastPointer = _scope?.pointer.value;

    if (moving || pointerMoved || before != _pointerMix) {
      setState(() {});
    }
    if (!moving) _ticker.stop();
  }

  Offset? _lastPointer;

  void _down(PointerDownEvent e) {
    final size = _boxKey.currentContext?.size;
    if (size == null) return;
    final c = size.center(Offset.zero);
    _flashAt = Offset(
      (e.localPosition.dx - c.dx).clamp(-size.width / 2, size.width / 2),
      (e.localPosition.dy - c.dy).clamp(-size.height / 2, size.height / 2),
    );
    _small = 1 - smooth(2, 2.4, size.width / math.max(size.height, 1));
    final tune = GlowTune.mixed(_small);
    _flashLevel = math.min(math.max(_glow.x, 0) + 1, tune.stack);
    _flashHold = tune.hold;
    _pressed = true;
    _wake();
  }

  void _up([PointerEvent? _]) {
    if (!_pressed) return;
    _pressed = false;
    _wake();
  }

  @override
  Widget build(BuildContext context) {
    final surfaceColor = GlassScope.surfaceOf(context);
    final surface = rgbOf(surfaceColor);
    final clear = widget.material == GlassMaterial.clear;
    final Rgb glassColor;
    if (clear) {
      glassColor = luminanceOf(surface) > 0.5 ? (r: 1, g: 1, b: 1) : (r: 0, g: 0, b: 0);
    } else {
      final c = widget.color ?? const Color(0xFF2563EB);
      glassColor = mixRgb(surface, rgbOf(c), c.a);
    }
    final light = luminanceOf(glassColor) > 0.5;
    final fg = widget.foregroundColor ?? (light ? const Color(0xFF171717) : Colors.white);
    final size = widget.size;
    final enabled = widget.onPressed != null;

    final label = DefaultTextStyle.merge(
      style: TextStyle(fontSize: size.fontSize, fontWeight: FontWeight.w600, color: fg, height: 1),
      child: IconTheme.merge(
        data: IconThemeData(color: fg, size: size.fontSize + 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.icon != null && widget.iconAtStart) ...[widget.icon!, SizedBox(width: size.gap)],
            widget.child,
            if (widget.icon != null && !widget.iconAtStart) ...[SizedBox(width: size.gap), widget.icon!],
          ],
        ),
      ),
    );

    final program = GlassProgram.program;
    final glass = program == null
        ? _Fallback(clear: clear, color: widget.color, radius: widget.borderRadius)
        : LayoutBuilder(builder: (context, c) => _glass(program, c.biggest, surface, glassColor, clear));

    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
        onEnter: (_) {
          _hovered = true;
          _wake();
        },
        onExit: (_) {
          _hovered = false;
          _wake();
        },
        child: Listener(
          onPointerDown: enabled ? _down : null,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: GestureDetector(
            onTap: widget.onPressed,
            child: Semantics(
              button: true,
              enabled: enabled,
              child: SizedBox(
                key: _boxKey,
                height: size.height,
                width: widget.width,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(child: IgnorePointer(child: glass)),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: widget.padding ?? size.paddingX),
                      child: Transform.scale(scale: _scale.x, child: label),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The glass for a button [box] large, on its canvas (glass-layer.tsx `lens`).
  Widget _glass(ui.FragmentProgram program, Size box, Rgb surface, Rgb color, bool clear) {
    final w = box.width, h = box.height;
    final s = math.max(0.5, _scale.x);
    final p = _press.x.clamp(-0.12, 1.15);
    final pc = clamp01(_press.x);
    final psMax = math.min(Swell.pressScale, 1 + 2 * Swell.maxGrowPx / math.max(w, 1));
    final k = lerp(1, psMax, p);
    final hx = (w / 2) * k + h * Swell.hoverGrow * _growX.x;
    final hy = (h / 2) * k + h * Swell.hoverGrow * _growY.x;
    final unit = s * h / designHeight;

    // Room around the glass on its canvas: beside it, above it, and below for its shadow.
    final padX = 8 + 7 + 0.13 * h;
    final padTop = 16 + 0.13 * h;
    final padBottom = 0.8 * h + 4;
    final cw = w + 2 * padX, ch = h + padTop + padBottom;
    final cx = padX + w / 2, cy = padTop + h / 2;

    // The cursor light: the angle the pointer lies at from the glass, in half-degree steps.
    var aim = -math.pi / 2;
    final pointer = _scope?.pointer.value;
    final ro = _boxKey.currentContext?.findRenderObject() as RenderBox?;
    if (pointer != null && ro != null && ro.attached) {
      final centre = ro.localToGlobal(ro.size.center(Offset.zero));
      final d = pointer - centre;
      if (d.distance > 0.5) aim = (math.atan2(d.dy, d.dx) * (360 / math.pi)).roundToDouble() * math.pi / 360;
    }

    final tune = GlowTune.mixed(_small);
    final pageL = luminanceOf(surface);
    final radius = widget.borderRadius == null ? 999.0 : widget.borderRadius! * (hy / (h / 2));
    final lens = GlassLens(
      width: cw,
      height: ch,
      unit: unit,
      cx: cx,
      cy: cy,
      hx: hx,
      hy: hy,
      radius: radius,
      bevel: widget.borderRadius == null
          ? lerp(designHeight * 0.42, 62, pc)
          : math.min(lerp(designHeight * 0.42, 62, pc), radius / unit * 1.2),
      band: widget.borderRadius == null ? null : lerp(designHeight * 0.42, 62, pc) * 0.35,
      shadow: 0.12 * lerp(0.55, 1, pc),
      shadowSoftness: 34 * lerp(0.6, 1, pc),
      shadowOffset: 22 * lerp(0.5, 1, pc),
      color: color,
      surface: surface,
      border: clear || widget.borderColor == null
          ? null
          : mixRgb(color, rgbOf(widget.borderColor!), widget.borderColor!.a),
      refraction: clear ? GlassRefraction(refract: lerp(44, 37, pc), frost: clamp01(widget.tint)) : null,
      mirrorHeight: clear ? h : null,
      lightAim: aim,
      lightMix: _pointerMix,
      glow: _glow.x > 0.004
          ? GlassGlow(
              x: _flashAt.dx,
              y: _flashAt.dy,
              r: s * h * (tune.reach + tune.spread * clamp01(_spread.x)),
              amount: math.max(0, _glow.x) * tune.amount,
            )
          : null,
      light: _shine.x > 0
          ? (
              x: _flashAt.dx,
              y: _flashAt.dy,
              r: s * clamp01(PressLight.size * 2 * math.max(hx, hy) / s, PressLight.sizeMin, PressLight.sizeMax),
              amount: clamp01(_shine.x) *
                  clamp01(lerp(PressLight.strengthDark, PressLight.strength, smooth(0.25, 0.6, pageL))),
            )
          : null,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -padX,
          top: -padTop,
          width: cw,
          height: ch,
          child: GlassCanvas(program: program, lens: lens),
        ),
      ],
    );
  }
}

/// The look before the glass draws, and the lasting look where it cannot (no Impeller).
class _Fallback extends StatelessWidget {
  const _Fallback({required this.clear, this.color, this.radius});
  final bool clear;
  final Color? color;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius ?? 999);
    if (!clear) {
      return DecoratedBox(decoration: BoxDecoration(color: color ?? const Color(0xFF2563EB), borderRadius: r));
    }
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: dark ? Colors.white.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.6),
            borderRadius: r,
            border: Border.all(color: dark ? Colors.white.withValues(alpha: 0.15) : Colors.black.withValues(alpha: 0.1)),
          ),
        ),
      ),
    );
  }
}
