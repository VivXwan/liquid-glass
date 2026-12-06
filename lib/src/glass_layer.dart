import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'engine/constants.dart';
import 'engine/glass_lens.dart';
import 'engine/glass_neighbours.dart';
import 'engine/glass_program.dart';
import 'engine/render_glass.dart';
import 'engine/spring.dart';
import 'glass_optics.dart';
import 'glass_scope.dart';

/// Clear glass bends what lies behind it; tinted glass is painted in a colour of its own.
enum GlassMaterial { clear, tinted }

/// Whether the glass came out light or dark, so what sits on it can pick a readable colour
/// (glass-layer.tsx `data-glass-tone`).
enum GlassTone {
  light,
  dark;

  /// The tone of the nearest [GlassLayer] above [context], or null outside glass.
  static GlassTone? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlassLayerScope>()?.tone;
}

/// How much the glass stretches what sits on it during a pulse (glass-layer.tsx `--glass-bend`):
/// a scale each way, 1 when still. Content opts in, as the original's does.
abstract final class GlassBend {
  static Offset of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlassLayerScope>()?.bend ?? const Offset(1, 1);
}

/// Turns any widget into liquid glass (glass-layer.tsx `GlassLayer`): the glass is drawn under
/// [child], sized to it. Hover swells it with wobbly springs and a press grows it, [child]
/// included; `swell: false` keeps it still, as a card's glass is. A press lets light into it.
class GlassLayer extends StatefulWidget {
  const GlassLayer({
    super.key,
    required this.child,
    this.material = GlassMaterial.clear,
    this.tint = 0.6,
    this.blur = 0,
    this.color,
    this.borderColor,
    this.borderRadius,
    this.swell = true,
    this.enabled = true,
    this.pressed = false,
    this.pulse,
    this.pulseHold,
    this.restHeight,
    this.optics = const GlassOptics(),
    this.fallback,
  });

  final Widget child;
  final GlassMaterial material;

  /// Clear glass: how much of the tint covers what lies behind it (0 = invisible, 1 = solid).
  final double tint;

  /// Clear glass: frost what lies behind it with a blur of this many px (default 0: sharp).
  final double blur;

  /// Tinted glass: its colour (default blue). Its alpha mixes it with the page.
  final Color? color;

  /// Tinted glass: a 1 px line just inside its rim; its alpha mixes it with the glass.
  final Color? borderColor;

  /// The corners. Left out: a pill.
  final BorderRadius? borderRadius;

  /// Swell on hover and grow when pressed (default). `false` keeps the glass still.
  final bool swell;

  /// `false`: the glass does not answer the pointer (a disabled control).
  final bool enabled;

  /// Pressed from outside the pointer (a key held on a focused control).
  final bool pressed;

  /// Change it (a counter) and the glass answers once, as if hovered and pressed for a moment.
  /// Nothing happens for the value it was built with, or under reduced motion.
  final Object? pulse;

  /// How long a pulse stays swollen before it lets go, in seconds (default 0.16: a nod).
  final double? pulseHold;

  /// Shade the glass as if it were this tall (default: its own height). Glass that grows keeps
  /// the rim, the bend and the shadow of the height it has at rest.
  final double? restHeight;

  /// Fine-tuning: tint colour, a rim line, frost, bend, light and shadow.
  final GlassOptics optics;

  /// What shows where the glass cannot be drawn (no Impeller), and until it first is.
  /// Left out: a plain frosted or filled shape, as the original's CSS look.
  final Widget? fallback;

  @override
  State<GlassLayer> createState() => _GlassLayerState();
}

/// A pulse: the glass swells as if hovered and pressed for this long (glass-layer.tsx `PULSE`).
const double _pulse = 0.16;

/// Already hovered, a pulse pushes the hover swell's springs instead (per second).
const _pulseKick = (x: 24.0, y: 20.0);

/// Content stretched by a pulse: how much, how fast it comes and goes, evens out and follows back.
const _pulseBend = (amount: 0.5, inRate: 30.0, outRate: 5.0, even: 4.0, back: 12.0);

class _GlassLayerState extends State<GlassLayer> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  /// Bumped on every frame of the glass's motion: only the glass rebuilds, not the child.
  final _frame = ValueNotifier<int>(0);

  final _press = Spring();
  final _growX = Spring();
  final _growY = Spring();
  final _scale = Spring(1);
  final _glow = Spring();
  final _spread = Spring();
  final _shine = Spring();
  double _pointerMix = 0;
  Offset? _lastPointer;

  bool _hovered = false;
  bool _pointerDown = false;
  Size _size = Size.zero;

  // The light of a press (GLOW): where it landed (from the centre), how much, how long it holds.
  double _flashLevel = 0;
  double _flashHold = 0;
  Offset _flashAt = Offset.zero;
  double _small = 0;

  // A pulse: seconds of its swell left; how much the content bends with it.
  double _settle = 0;
  double _bend = 0;
  double _bendFrom = 0;
  Offset _bendScale = const Offset(1, 1);

  // Tinted glass fades to a new colour over about 70 ms.
  Rgb? _colorFrom;
  Rgb? _colorTo;
  double _colorT = 1;

  GlassScopeData? _scope;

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
  void didUpdateWidget(GlassLayer old) {
    super.didUpdateWidget(old);
    if (old.pressed != widget.pressed) {
      if (widget.pressed) _flash(null);
      _wake();
    }
    if (!identical(old.pulse, widget.pulse) && old.pulse != widget.pulse) _playPulse();
    if (old.enabled && !widget.enabled) {
      _pointerDown = false;
      _wake();
    }
  }

  @override
  void dispose() {
    _scope?.pointer.removeListener(_wake);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  bool get _held => _pointerDown || widget.pressed;

  void _wake() {
    if (!mounted) return;
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  /// A press lets light in where it lands ([at], from the top-left), or at the centre.
  void _flash(Offset? at) {
    if (!widget.swell || _size.isEmpty) return;
    final c = _size.center(Offset.zero);
    final p = at ?? c;
    _flashAt = Offset(
      (p.dx - c.dx).clamp(-_size.width / 2, _size.width / 2),
      (p.dy - c.dy).clamp(-_size.height / 2, _size.height / 2),
    );
    _small = 1 - smooth(2, 2.4, _size.width / math.max(_size.height, 1));
    final tune = GlowTune.mixed(_small);
    _flashLevel = math.min(math.max(_glow.x, 0) + 1, tune.stack);
    _flashHold = tune.hold;
  }

  void _playPulse() {
    if (!widget.swell || !widget.enabled || _reduceMotion) return;
    if (_hovered) {
      _growX.v += _pulseKick.x;
      _growY.v += _pulseKick.y;
    }
    _settle = math.max(0, widget.pulseHold ?? _pulse);
    _flash(null);
    _wake();
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 1 / 60 : math.min((now - _last).inMicroseconds / 1e6, 1 / 30);
    _last = now;
    var moving = false;
    final w = _size.width, h = _size.height;
    final maxScale = 1 + 2 * Swell.maxGrowPx / math.max(w, 1);

    if (_reduceMotion) {
      // Reduced motion freezes every spring at its target.
      _press.snap(0);
      _growX.snap(_hovered && widget.swell ? 1 : 0);
      _growY.snap(_growX.x);
      _scale.snap(1);
      _glow.snap(0);
      _spread.snap(0);
      _settle = _bend = 0;
      _bendScale = const Offset(1, 1);
      _flashHold = 0;
    } else {
      final greeting = _settle > 0;
      _settle = math.max(0, _settle - dt);
      final hov = (_hovered && widget.enabled) || greeting ? 1.0 : 0.0;
      final down = (_held && widget.enabled) || greeting;
      if (widget.swell) {
        final target = down ? math.min(Swell.pressScale, maxScale) : (hov > 0 ? math.min(Swell.hoverScale, maxScale) : 1.0);
        moving |= _press.step(down ? 1 : 0, Springs.press, dt);
        moving |= _growX.step(hov, Springs.hoverX, dt);
        moving |= _growY.step(hov, Springs.hoverY, dt);
        moving |= _scale.step(target, Springs.press, dt);
      }
      // The content follows the glass while a pulse lasts, and lets go as it settles.
      _bend = clamp01(_bend + ((greeting ? 1 : 0) - _bend) * math.min(1, dt * (greeting ? _pulseBend.inRate : _pulseBend.outRate)));
      if (!greeting && _bend < 0.004) _bend = 0;
      _bendFrom = clamp01(_bendFrom + (hov - _bendFrom) * math.min(1, dt * (hov > _bendFrom ? _pulseBend.even : _pulseBend.back)));
      final by = _bend * _pulseBend.amount * 2 * Swell.hoverGrow;
      _bendScale = _bend > 0
          ? Offset(1 + by * (_growX.x - _bendFrom) * h / math.max(w, 1), 1 + by * (_growY.x - _bendFrom))
          : const Offset(1, 1);
      moving |= greeting || _bend > 0;

      // The light of a press (GLOW): comes up, holds a moment, fades as it spreads.
      final tune = GlowTune.mixed(_small);
      final lit = _held || _flashHold > 0;
      final holding = _flashHold > 0;
      _flashHold = math.max(0, _flashHold - dt);
      final a = _glow.step(lit ? _flashLevel : 0, SpringSpec(lit ? tune.riseSpeed : tune.fadeSpeed, 1), dt);
      final b = _spread.step(lit || _glow.x > 0.004 ? 1 : 0, SpringSpec(tune.spreadSpeed, 1), dt);
      moving |= holding || a || (b && _glow.x > 0.004);
    }

    // White under a press (LIGHT), on every glass.
    moving |= _shine.step(
      _held && widget.enabled ? PressLight.press : 0,
      _held
          ? SpringSpec(2 * math.pi / PressLight.rise, clamp01(1 - PressLight.riseBounce, 0.05, 1))
          : SpringSpec(2 * math.pi / PressLight.fade, 1),
      dt,
    );

    // The cursor light comes in and goes out smoothly.
    final pointer = _scope?.pointer.value;
    final pointerTarget = pointer != null && !_reduceMotion ? 1.0 : 0.0;
    _pointerMix += (pointerTarget - _pointerMix) * math.min(1, dt * 6);
    if ((_pointerMix - pointerTarget).abs() < 0.002) _pointerMix = pointerTarget;
    moving |= _pointerMix != pointerTarget;
    final pointerMoved = pointer != _lastPointer;
    _lastPointer = pointer;

    if (_colorT < 1) {
      _colorT = _colorT + (1 - _colorT) * math.min(1, dt * 14);
      if (1 - _colorT <= 0.004) _colorT = 1;
      moving = true;
    }

    _frame.value++;
    if (!moving && !pointerMoved) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    final program = GlassProgram.program;
    final surface = rgbOf(GlassScope.surfaceOf(context));
    final clear = widget.material == GlassMaterial.clear;
    final o = widget.optics;

    // The glass's colour: clear glass takes the tint (white on a light page, black on a dark one).
    final lum = luminanceOf(surface);
    final Rgb color;
    var darkGlass = false;
    if (clear) {
      final custom = o.tintColor ?? (lum > 0.5 ? null : o.dark?.tintColor);
      color = custom != null ? rgbOf(custom) : (lum > 0.5 ? (r: 1.0, g: 1.0, b: 1.0) : (r: 0.0, g: 0.0, b: 0.0));
      darkGlass = luminanceOf(color) <= 0.5;
    } else {
      final fill = widget.color ?? const Color(0xFF155DFC);
      color = mixRgb(surface, rgbOf(fill), fill.a);
    }
    if (_colorTo != color) {
      // A change of colour fades in (glass-layer.tsx `colorT`); the first one is taken as it is.
      _colorFrom = _colorTo == null ? color : _shownColor;
      _colorTo = color;
      _colorT = _colorFrom == color ? 1 : 0;
      if (_colorT < 1) _wake();
    }
    final tone = luminanceOf(color) > 0.5 ? GlassTone.light : GlassTone.dark;

    final hosted = ListenableBuilder(
      listenable: _frame,
      child: widget.child,
      builder: (context, child) {
        final s = widget.swell ? math.max(0.5, _scale.x) : 1.0;
        return _GlassLayerScope(
          tone: tone,
          bend: _bendScale,
          child: Transform.scale(
            scale: s,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: program == null
                        ? widget.fallback ??
                            _Fallback(material: widget.material, color: widget.color, radius: widget.borderRadius)
                        : LayoutBuilder(builder: (context, c) => _canvas(program, c.biggest, surface, clear, darkGlass)),
                  ),
                ),
                child!,
              ],
            ),
          ),
        );
      },
    );

    return MouseRegion(
      onEnter: (_) {
        _hovered = true;
        _wake();
      },
      onExit: (_) {
        _hovered = false;
        _wake();
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (!widget.enabled) return;
          _pointerDown = true;
          _flash(e.localPosition);
          _wake();
        },
        onPointerUp: (_) {
          _pointerDown = false;
          _wake();
        },
        onPointerCancel: (_) {
          _pointerDown = false;
          _wake();
        },
        child: _SizeReporter(onSize: (size) => _size = size, child: hosted),
      ),
    );
  }

  Rgb get _shownColor => mixRgb(_colorFrom ?? _colorTo!, _colorTo!, _colorT);

  /// The glass on its canvas for a host [box] large (glass-layer.tsx `lens`), in the host's own
  /// units: the canvas sits under the same scale as the host, so the numbers are the original's.
  Widget _canvas(ui.FragmentProgram program, Size box, Rgb surface, bool clear, bool darkGlass) {
    final o = widget.optics;
    final w = box.width, h = box.height;
    if (w < 2 || h < 2) return const SizedBox.shrink();
    final s = widget.swell ? math.max(0.5, _scale.x) : 1.0;
    final p = _press.x.clamp(-0.12, 1.15);
    final pc = clamp01(_press.x);
    final psMax = math.min(Swell.pressScale, 1 + 2 * Swell.maxGrowPx / math.max(w, 1));
    final k = lerp(1, psMax, p) / s;
    final grow = h * Swell.hoverGrow / s;
    final sh = math.max(1.0, widget.restHeight ?? h);
    final hy = (h / 2) * k + grow * _growY.x;
    final hx = (w / 2) * k + grow * _growX.x;
    final reach = hx;
    final unit = sh / designHeight;
    final strength = math.max(clamp01(o.light ?? 1, 0, 3), 1e-4);

    // The corners: a pill, one radius, or four.
    final br = widget.borderRadius;
    final double? corner = br?.topLeft.x;
    final uneven = br != null && !(br.topRight.x == corner && br.bottomRight.x == corner && br.bottomLeft.x == corner);
    final radius = corner == null ? 999.0 : corner * (hy / (h / 2));
    final corners = uneven
        ? [br.topLeft.x, br.topRight.x, br.bottomRight.x, br.bottomLeft.x].map((r) => r * (hy / (h / 2))).toList()
        : null;

    // Room on the canvas: beside and above the glass, and below it for its drop shadow.
    final cast = (o.shadow ?? 1) > 0;
    final softly = (widget.swell ? 34 : 34 * 0.6) * math.max(0.05, o.shadowSoftness ?? 1) * 1.5;
    final below = ((widget.swell ? 22 : 22 * 0.5) * math.max(0.0, o.shadowOffset ?? 1) * 1.6 + softly) / designHeight;
    final beside = cast && (o.shadowSoftness ?? 1) > 1 ? (sh * softly / designHeight).ceil() + 8 : 0;
    final bevelWidth = o.bendMode != GlassBendMode.bezel
        ? 0.0
        : o.bendDepth == null
            ? math.min(0.3 * math.min(w, h), 36.0)
            : clamp01(o.bendDepth!) * math.min(w, h) / 2;
    final bezel = bevelWidth > 0
        ? (
            depth: bevelWidth,
            bend: (o.refraction ?? 2) * 0.5 * bevelWidth,
            zoom: o.zoom ?? 1.0,
            split: 0.2 * math.max(0.0, o.dispersion ?? 0.6),
            shine: o.rimShine ?? 0.0,
          )
        : null;
    final outward = bezel != null && bezel.bend < 0 ? (-bezel.bend).ceil() + 2 : 0;
    final padX = [8, (reach - w / 2 + 2).ceil(), beside, outward].reduce(math.max).toDouble();
    final padTop = [10, (hy - h / 2 + 2).ceil(), (beside / 3).ceil(), outward].reduce(math.max).toDouble();
    final padBottom = math.max(
      !cast ? padTop : (sh * math.max(0.8, below + 0.08) + 4).roundToDouble() + (beside > 0 ? 8 : 0),
      outward.toDouble(),
    );

    // The cursor light: the angle the pointer lies at from the glass, in half-degree steps.
    var aim = -math.pi / 2;
    final pointer = _scope?.pointer.value;
    final ro = context.findRenderObject();
    if (o.cursorLight && pointer != null && ro is RenderBox && ro.attached && ro.hasSize) {
      final d = pointer - ro.localToGlobal(ro.size.center(Offset.zero));
      if (d.distance > 0.5) aim = (math.atan2(d.dy, d.dx) * (360 / math.pi)).roundToDouble() * math.pi / 360;
    }

    // The colours: clear glass's line and outline (dark glass may have its own).
    final color = _shownColor;
    Rgb? border;
    var borderAlpha = 1.0;
    ({Rgb color, double alpha, double width})? outline;
    if (clear) {
      final line = darkGlass ? (o.dark?.borderColor ?? o.borderColor) : o.borderColor;
      if (line != null && line.a > 0) {
        border = rgbOf(line);
        borderAlpha = line.a;
      }
      final edge = darkGlass ? (o.dark?.outlineColor ?? o.outlineColor) : o.outlineColor;
      if (edge != null && edge.a > 0) outline = (color: rgbOf(edge), alpha: edge.a, width: math.max(0.0, o.outlineWidth ?? 1));
    } else if (widget.borderColor != null && widget.borderColor!.a > 0.02) {
      border = mixRgb(color, rgbOf(widget.borderColor!), widget.borderColor!.a);
    }

    final tune = GlowTune.mixed(_small);
    final pageL = luminanceOf(surface);
    final bevel = lerp(designHeight * 0.42, 62, pc);
    final viewport = MediaQuery.sizeOf(context);
    final radial = clear && o.bendMode == GlassBendMode.radial ? 0.065 * math.max(0.0, o.refraction ?? 1) : 0.0;
    final lens = GlassLens(
      width: w + 2 * padX,
      height: h + padTop + padBottom,
      unit: unit,
      cx: padX + w / 2,
      cy: padTop + h / 2,
      hx: hx,
      hy: hy,
      radius: radius,
      corners: corners,
      // Shading bands deeper than a square corner would meet in diagonal seams: the bevel stays
      // within the corner, and the bend keeps the depth it has on a pill.
      bevel: (corner == null ? bevel : math.min(bevel, radius / unit * 1.2)) * math.max(0.05, o.bevel ?? 1),
      band: corner == null ? null : bevel * 0.35 * math.max(0.05, o.bendDepth ?? 1),
      shadow: 0.12 * lerp(0.55, 1, pc) * math.max(0.0, o.shadow ?? 1) / strength,
      shadowSoftness: 34 * lerp(0.6, 1, pc) * math.max(0.05, o.shadowSoftness ?? 1),
      shadowOffset: 22 * lerp(0.5, 1, pc) * math.max(0.0, o.shadowOffset ?? 1),
      shadowFlush: o.shadowFlush,
      strength: strength,
      tune: GlassTune(
        rim: o.rim ?? 1,
        rimWidth: o.rimWidth ?? 1,
        fresnel: o.fresnel ?? 1,
        inner: o.inner ?? 1,
        reflection: o.reflection ?? 1,
        caustic: o.caustic ?? 1,
        mirror: o.mirror ?? 1,
        bendCurve: o.bendCurve ?? 1.6,
        bendDepth: o.bendDepth ?? 1,
        saturation: o.saturation ?? 1,
        frostEdge: o.frostEdge ?? 1,
      ),
      color: color,
      surface: surface,
      border: border,
      borderAlpha: clear ? borderAlpha : 1,
      borderWidth: clear ? (o.borderWidth ?? 1) : 1,
      outline: clear ? outline : null,
      radial: Offset(radial * viewport.width, radial * viewport.height),
      refraction: clear
          ? GlassRefraction(
              refract: lerp(44, 37, pc) * math.max(0.0, o.refraction ?? 1),
              magnify: math.max(0.0, o.magnify ?? 0),
              dispersion: math.max(0.0, o.dispersion ?? 0.12),
              blurCenter: math.max(0.0, o.clearBlur ?? 0.35),
              blurEdge: math.max(0.0, o.clearBlurEdge ?? 2.2),
              frost: clamp01(darkGlass ? (o.dark?.tint ?? widget.tint) : widget.tint),
              blur: widget.blur,
              blurMix: o.frostMix ?? 1,
              bezel: bezel,
            )
          : null,
      mirrorHeight: clear ? sh : null,
      lightAim: aim,
      lightMix: o.cursorLight ? _pointerMix : 0,
      glow: _glow.x > 0.004
          ? GlassGlow(
              x: _flashAt.dx / s,
              y: _flashAt.dy / s,
              r: h * (tune.reach + tune.spread * clamp01(_spread.x)),
              amount: math.max(0, _glow.x) * tune.amount,
            )
          : null,
      light: _shine.x > 0
          ? (
              x: _flashAt.dx / s,
              y: _flashAt.dy / s,
              r: clamp01(PressLight.size * 2 * math.max(hx, hy), PressLight.sizeMin, PressLight.sizeMax),
              amount: clamp01(_shine.x) * clamp01(lerp(PressLight.strengthDark, PressLight.strength, smooth(0.25, 0.6, pageL))),
            )
          : null,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -padX,
          top: -padTop,
          width: w + 2 * padX,
          height: h + padTop + padBottom,
          child: GlassCanvas(program: program, lens: lens, cohesive: widget.swell),
        ),
      ],
    );
  }
}

class _GlassLayerScope extends InheritedWidget {
  const _GlassLayerScope({required this.tone, required this.bend, required super.child});
  final GlassTone tone;
  final Offset bend;

  @override
  bool updateShouldNotify(_GlassLayerScope old) => old.tone != tone || old.bend != bend;
}

/// Tells its owner the size its child was laid out at, without a rebuild.
class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onSize, required super.child});
  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSizeReporter(onSize);

  @override
  void updateRenderObject(BuildContext context, _RenderSizeReporter renderObject) => renderObject.onSize = onSize;
}

class _RenderSizeReporter extends RenderProxyBox with GlassHostBox {
  _RenderSizeReporter(this.onSize);
  ValueChanged<Size> onSize;

  @override
  void performLayout() {
    super.performLayout();
    onSize(size);
  }
}

/// The look before the glass draws, and the lasting look where it cannot (glass-button.tsx `fallback`).
class _Fallback extends StatelessWidget {
  const _Fallback({required this.material, this.color, this.radius});
  final GlassMaterial material;
  final Color? color;
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) {
    final r = radius ?? BorderRadius.circular(999);
    if (material == GlassMaterial.tinted) {
      return DecoratedBox(decoration: BoxDecoration(color: color ?? const Color(0xFF155DFC), borderRadius: r));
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
            boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
          ),
        ),
      ),
    );
  }
}
