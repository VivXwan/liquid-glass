import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'engine/glass_lens.dart';
import 'engine/glass_program.dart';
import 'engine/render_glass.dart';
import 'glass_scope.dart';

/// A small tinted glass drop with text flowing through it ("New ▪ New ▪ …"), after the original's
/// GlassBadge (glass-badge.tsx). The text runs beneath the glass, so the rim bends the letters
/// as they pass; what lies behind the badge (a card's corner) shows through, softly blurred.
///
/// Put it on a corner of something with a [Stack] and [Positioned]: hovering that stack (the
/// badge's "positioned parent") speeds the text up. Under reduced motion the text stands still,
/// centred. Where glass cannot be drawn a plain pill runs the same text.
class GlassBadge extends StatefulWidget {
  const GlassBadge(
    this.text, {
    super.key,
    this.color = const Color(0xFF3291FF),
    this.textColor = Colors.white,
    this.dotColor,
    this.speed = 0.4,
    this.tint = 0.82,
    this.width = 64,
    this.height = 22,
    this.style,
  });

  final String text;

  /// The badge's colour (the original's CSS background, default `#3291FF`).
  final Color color;
  final Color textColor;

  /// The separator's colour. Left out: [textColor].
  final Color? dotColor;

  /// Loops per second at rest. At 0 the text stands still, centred, and the badge asks for no
  /// frames (a running badge redraws the page under it every frame).
  final double speed;

  /// How much of the colour covers what lies behind (0–1). At 0.6 or less the badge is clear
  /// enough that its rim mirrors the page around it.
  final double tint;

  final double width, height;

  /// The text's style over the default (12 px, semibold, tracking −0.01 em).
  final TextStyle? style;

  @override
  State<GlassBadge> createState() => _GlassBadgeState();
}

/// The badge's glass is shaded as an 80-unit-high option (glass-badge.tsx `OPTION_UNITS`), with
/// its optics scaled to suit (`OPTICS`); hovered, its text runs `_hoverSpeed` times as fast,
/// reaching it at `_hoverAccel` per second.
const double _optionUnits = 80;
const double _optics = _optionUnits * 1.35 / 120;
const double _hoverSpeed = 3.5;
const double _hoverAccel = 1.6;

/// The blur of what lies behind the badge: the original paints it at a quarter of the
/// resolution and draws it back up, about this soft (logical px).
const double _backBlur = 1.5;

class _GlassBadgeState extends State<GlassBadge> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  final _offset = ValueNotifier<double>(0);
  double _rate = 1;
  double _pointerMix = 0;
  GlassScopeData? _scope;

  bool get _still => widget.speed == 0 || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);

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
      _scope?.pointer.removeListener(_pointerMoved);
      scope?.pointer.addListener(_pointerMoved);
    }
    _scope = scope;
    _run();
  }

  @override
  void didUpdateWidget(GlassBadge old) {
    super.didUpdateWidget(old);
    if (old.speed != widget.speed) _run();
  }

  /// The text runs unless it stands still.
  void _run() {
    if (_still) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _pointerMoved() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _scope?.pointer.removeListener(_pointerMoved);
    _ticker.dispose();
    _offset.dispose();
    super.dispose();
  }

  /// Whether the pointer is over the badge's positioned parent (the stack it sits in), or the badge.
  bool get _hovered {
    final at = _scope?.pointer.value;
    if (at == null) return false;
    final RenderObject? self = context.findRenderObject();
    final RenderObject? parent = context.findAncestorRenderObjectOfType<RenderStack>() ?? self;
    if (parent is! RenderBox || !parent.attached || !parent.hasSize) return false;
    return (Offset.zero & parent.size).contains(parent.globalToLocal(at));
  }

  void _tick(Duration now) {
    final dt = GlassStats.frameDt(_last, now);
    _last = now;
    _rate += ((_hovered ? _hoverSpeed : 1) - _rate) * math.min(1, dt * _hoverAccel);
    _offset.value += dt * widget.speed * _rate;
    final target = _scope?.pointer.value != null ? 1.0 : 0.0;
    final mix = _pointerMix + (target - _pointerMix) * math.min(1, dt * 6);
    _pointerMix = (mix - target).abs() < 0.002 ? target : mix;
  }

  TextStyle get _style => TextStyle(
        color: widget.textColor,
        fontSize: 12,
        height: 1,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.12,
      ).merge(widget.style);

  @override
  Widget build(BuildContext context) {
    final w = widget.width, h = widget.height;
    final program = GlassScope.plainOf(context) ? null : GlassProgram.program;
    final pill = BorderRadius.circular(h / 2);
    final marquee = CustomPaint(
      painter: _Marquee(
        text: widget.text,
        style: _style,
        dot: widget.dotColor ?? widget.textColor,
        offset: _offset,
        still: _still,
        gap: program == null ? 8 : 12,
      ),
    );
    final Widget face;
    if (program == null) {
      // The original's look without glass: the pill in its colour, the text running through a
      // mask that fades it in and out at the ends.
      face = DecoratedBox(
        decoration: BoxDecoration(color: widget.color, borderRadius: pill),
        child: ClipRRect(
          borderRadius: pill,
          child: ShaderMask(
            shaderCallback: (r) => const LinearGradient(
              colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
              stops: [0, 0.18, 0.82, 1],
            ).createShader(r),
            child: marquee,
          ),
        ),
      );
    } else {
      // What the glass bends: what lies behind, softly blurred, the colour over it at `tint`,
      // and the text running beneath. The glass samples inwards from its rim, so the picture
      // keeps to the pill and nothing of it shows past the glass.
      final surface = rgbOf(GlassScope.surfaceOf(context));
      const padX = 6.0, padTop = 8.0;
      final padBottom = (h * 0.9 + 6).roundToDouble();
      face = Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: pill,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: _backBlur, sigmaY: _backBlur),
                child: ColoredBox(
                  color: widget.color.withValues(alpha: widget.color.a * widget.tint.clamp(0, 1)),
                  child: marquee,
                ),
              ),
            ),
          ),
          Positioned(
            left: -padX,
            top: -padTop,
            width: w + 2 * padX,
            height: h + padTop + padBottom,
            child: GlassCanvas(
              live: true,
              program: program,
              lens: GlassLens(
                width: w + 2 * padX,
                height: h + padTop + padBottom,
                unit: h / _optionUnits,
                cx: padX + w / 2,
                cy: padTop + h / 2,
                hx: w / 2,
                hy: h / 2,
                radius: 999,
                bevel: _optionUnits * 0.42,
                shadow: 0.1,
                shadowSoftness: 30 * _optics,
                shadowOffset: 12 * _optics,
                color: surface,
                surface: surface,
                edgeClear: 0,
                refraction: const GlassRefraction(
                  refract: 22 * _optics,
                  magnify: 0.1,
                  dispersion: 0.12,
                  blurCenter: 0,
                  blurEdge: 2.2,
                  frost: 0,
                ),
                // A badge in its own colour (tint above a clear button's 0.6) mirrors nothing.
                mirrorHeight: widget.tint > 0.6 ? null : h,
                lightAim: _aim(),
                lightMix: _pointerMix,
              ),
            ),
          ),
        ],
      );
    }
    return Semantics(
      label: widget.text,
      container: true,
      child: ExcludeSemantics(
        child: IgnorePointer(child: SizedBox(width: w, height: h, child: face)),
      ),
    );
  }

  /// The way the cursor light comes from: the angle the pointer lies at, in half-degree steps.
  double _aim() => glassLightAim(_scope?.pointer.value, context.findRenderObject());
}

/// The text flowing through the badge: copies a text's width plus [gap] apart, each followed by
/// a 4 px square dot, moved along by [offset] (in copies); [still] centres one copy instead.
class _Marquee extends CustomPainter {
  _Marquee({
    required this.text,
    required this.style,
    required this.dot,
    required this.offset,
    required this.still,
    required this.gap,
  }) : super(repaint: offset);

  final String text;
  final TextStyle style;
  final Color dot;
  final ValueNotifier<double> offset;
  final bool still;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout();
    final w = size.width, h = size.height;
    // The text's middle on the badge's, half a pixel low, as the original's `middle` baseline.
    final y = h / 2 + 0.5 - tp.height / 2;
    if (still) {
      tp.paint(canvas, Offset((w - tp.width) / 2, y));
      return;
    }
    final tw = tp.width + gap;
    final paint = Paint()..color = dot;
    for (var x = -((offset.value % 1) * tw) - tw; x < w + tw; x += tw) {
      tp.paint(canvas, Offset(x + gap / 2, y));
      canvas.drawRect(Rect.fromLTWH(x - 2, h / 2 - 1.5, 4, 4), paint);
    }
  }

  @override
  bool shouldRepaint(_Marquee old) =>
      old.text != text || old.style != style || old.dot != dot || old.still != still || old.gap != gap;
}
