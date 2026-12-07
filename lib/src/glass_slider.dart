import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'engine/constants.dart';
import 'engine/control_lens.dart';
import 'engine/glass_lens.dart' show luminanceOf, rgbOf;
import 'engine/glass_program.dart' show glassAssumeDrawn;
import 'engine/render_glass.dart' show GlassStats;
import 'engine/spring.dart';
import 'glass_scope.dart';
import 'glass_haptics.dart';

/// The track's height in each size (controls/RangeSlider.tsx `trackHeights`).
enum GlassSliderSize {
  sm(8),
  md(12),
  lg(18),
  xl(26);

  const GlassSliderSize(this.track);
  final double track;
}

/// A range slider whose thumb is a small white pill at rest that opens into a wide lens of clear
/// glass while it is held (controls/RangeSlider.tsx, after the hero slider). The lens bends the
/// track and its fill, stretches with its speed and leads the finger a little.
///
/// It fills the width it is given; [label] and the value sit above the track, [startIcon] and
/// [endIcon] either side of it.
class GlassSlider extends StatefulWidget {
  const GlassSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.step = 1,
    this.label,
    this.showValue = true,
    this.color,
    this.size = GlassSliderSize.md,
    this.startIcon,
    this.endIcon,
    this.restFrost = 1,
    this.refraction = 37,
    this.dispersion = 0.12,
    this.rimIntensity = 0.55,
    this.magnification = 0,
    this.motionStretch = 3,
    this.motionSmoothing = 30,
    this.pressSpeed = 16,
    this.pressBounce = 0.4,
    this.focusNode,
  });

  final double value;

  /// Null: disabled.
  final ValueChanged<double>? onChanged;
  final double min, max, step;

  /// Written above the track, and what a screen reader calls the slider.
  final String? label;

  /// The value, rounded, at the end of the label's row.
  final bool showValue;

  /// The filled part of the track. Left out: the kit's blue.
  final Color? color;
  final GlassSliderSize size;
  final Widget? startIcon, endIcon;

  /// At rest: 1 a flat white pill, 0 clear glass. Held, it is always clear glass.
  final double restFrost;
  final double refraction, dispersion, rimIntensity, magnification;

  /// How much speed stretches the lens, and how fast it follows the value.
  final double motionStretch, motionSmoothing;

  /// The press spring: its speed, and how much it overshoots (0–1).
  final double pressSpeed, pressBounce;
  final FocusNode? focusNode;

  @override
  State<GlassSlider> createState() => _GlassSliderState();
}

// The hero slider's design units (params.ts / engine.ts).
const double _track = 32;
const _lensSize = (w: 245.0, h: 120.0);
const _restSize = (w: 132.0, h: 68.0);
const double _pressLead = 22;
const _margin = (x: 80.0, top: 80.0, bottom: 220.0);

class _GlassSliderState extends State<GlassSlider> with SingleTickerProviderStateMixin {
  final _value = Spring();
  final _press = Spring();
  double _stretch = 0;
  bool _pressed = false;
  bool _started = false;
  ({int id, double startX, double startFraction, double before, bool moved})? _drag;

  // The pointer light: how bright, and where from the lens centre (logical px).
  final _shine = Spring();
  Offset _shineAt = Offset.zero;
  bool _shineHeld = false;
  double _pointerMix = 0;
  GlassScopeData? _scope;

  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  final _frame = ValueNotifier(0);
  double _w = 0;
  final _areaKey = GlobalKey();
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  bool _focusRing = false;

  double get _unit => widget.size.track / _track;
  double get _length => math.max(_w / _unit, 1);
  double get _fraction => widget.max > widget.min ? clamp01((widget.value - widget.min) / (widget.max - widget.min)) : 0;
  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  bool get _enabled => widget.onChanged != null;

  ControlOptics get _optics => ControlOptics(
        refraction: widget.refraction,
        dispersion: widget.dispersion,
        rimIntensity: widget.rimIntensity,
        magnification: widget.magnification,
      );

  @override
  void initState() {
    super.initState();
    if (ControlProgram.program == null) {
      ControlProgram.load().then((_) {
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
  void didUpdateWidget(GlassSlider old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value || old.min != widget.min || old.max != widget.max) _wake();
  }

  @override
  void dispose() {
    _scope?.pointer.removeListener(_wake);
    _ticker.dispose();
    _frame.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  void _wake() {
    if (!mounted || _ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration now) {
    final dt = GlassStats.frameDt(_last, now);
    _last = now;
    if (_step(dt, _reduced)) {
      _frame.value++;
    } else {
      _frame.value++;
      _ticker.stop();
    }
  }

  bool _step(double dt, bool reduced) {
    final pressTarget = _pressed ? 1.0 : 0.0;
    var moving = false;
    if (reduced) {
      _value.snap(_fraction);
      _press.snap(pressTarget);
      _stretch = 0;
      _shine.snap(_shineHeld ? PressLight.press : 0);
    } else {
      final a = _value.step(_fraction, SpringSpec(math.max(widget.motionSmoothing, 0.01), 1), dt);
      // Squash and stretch with the speed.
      final speed = _value.v * _length;
      final stretch = clamp01(speed * 3e-5 * widget.motionStretch, -0.04, 0.04);
      _stretch += (stretch - _stretch) * math.min(1, dt * 18);
      final zeta = clamp01(1 - widget.pressBounce, 0.05, 1);
      final b = _press.step(pressTarget, SpringSpec(math.max(widget.pressSpeed, 0.01), zeta), dt);
      final c = _shine.step(
        _shineHeld ? PressLight.press : 0,
        _shineHeld
            ? SpringSpec(2 * math.pi / PressLight.rise, clamp01(1 - PressLight.riseBounce, 0.05, 1))
            : SpringSpec(2 * math.pi / PressLight.fade, 1),
        dt,
      );
      moving = a || b || c || _stretch.abs() > 1e-4;
    }
    final pointerTarget = _scope?.pointer.value != null ? 1.0 : 0.0;
    _pointerMix = reduced ? pointerTarget : _pointerMix + (pointerTarget - _pointerMix) * math.min(1, dt * 6);
    if ((_pointerMix - pointerTarget).abs() < 0.002) _pointerMix = pointerTarget;
    return moving || _pointerMix != pointerTarget;
  }

  /// The lens this frame and where its centre lies along the track (design units).
  ({double x, ({double hx, double hy, double radius, double bevel, double refract, double mag, double disp, double blurCenter, double blurEdge, double frost, double rim, double caustic, double inner, double topRefl, double shadowOpacity, double shadowSoftness, double shadowOffset}) lens}) _glass() {
    final lens = ControlLens.pressed(_press.x, (w: _restSize.w, h: _restSize.h), (w: _lensSize.w, h: _lensSize.h), widget.restFrost, _optics);
    final pc = clamp01(_press.x);
    final inset = lens.hx * (1 - 0.44 * pc);
    final length = _length;
    return (lens: lens, x: math.min(length - inset, math.max(inset, _value.x * length - _pressLead * pc)));
  }

  void _setFraction(double f) {
    final w = widget;
    final raw = w.min + clamp01(f) * (w.max - w.min);
    final next = math.min(w.max, math.max(w.min, (raw / w.step).round() * w.step));
    if (next == w.value || w.onChanged == null) return;
    // Each step is felt where there are few of them; a fine slider clicks only at its ends.
    if ((w.max - w.min) / w.step <= 24 || next == w.min || next == w.max) GlassHaptic.snap.play(context);
    w.onChanged!(next);
  }

  void _down(PointerDownEvent e) {
    if (!_enabled || e.buttons & kPrimaryButton == 0 || _drag != null) return;
    if (!_started) {
      _started = true;
      _value.snap(_fraction);
    }
    _focusRing = false;
    _focus.requestFocus();
    _pressed = true;
    final x = e.localPosition.dx;
    final g = _glass();
    final cx = g.x * _unit;
    // The press lights the glass where it landed, if it landed on the glass.
    final hx = g.lens.hx * (1 + _stretch.abs()) * _unit, hy = g.lens.hy * (1 - _stretch.abs() * 0.45) * _unit;
    final at = Offset(x - cx, e.localPosition.dy - _areaH / 2);
    if (at.dx.abs() <= hx && at.dy.abs() <= hy) {
      _shineAt = at;
      _shineHeld = true;
    }
    var start = _fraction;
    // Pressed on the track rather than the glass: jump there, then drag relative to it.
    if ((x / _unit - g.x).abs() > g.lens.hx + 8) {
      start = x / _w;
      _setFraction(start);
    }
    _drag = (id: e.pointer, startX: x, startFraction: start, before: widget.value, moved: false);
    _wake();
  }

  void _move(PointerMoveEvent e) {
    final d = _drag;
    if (d == null || e.pointer != d.id) return;
    final dx = e.localPosition.dx - d.startX;
    if (dx.abs() > 3 && !d.moved) _drag = (id: d.id, startX: d.startX, startFraction: d.startFraction, before: d.before, moved: true);
    _setFraction(d.startFraction + dx / _w);
  }

  void _up(PointerEvent e, {bool cancel = false}) {
    final d = _drag;
    if (d != null && e.pointer != d.id) return;
    // A touch the page took for a scroll leaves the value as it found it.
    if (d != null && cancel && !d.moved && d.before != widget.value) widget.onChanged?.call(d.before);
    _drag = null;
    _pressed = false;
    _shineHeld = false;
    _wake();
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (!_enabled || e is KeyUpEvent) return KeyEventResult.ignored;
    final w = widget;
    final k = e.logicalKey;
    final large = (w.max - w.min) / 10;
    double? next;
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowUp) next = w.value + w.step;
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowDown) next = w.value - w.step;
    if (k == LogicalKeyboardKey.pageUp) next = w.value + large;
    if (k == LogicalKeyboardKey.pageDown) next = w.value - large;
    if (k == LogicalKeyboardKey.home) next = w.min;
    if (k == LogicalKeyboardKey.end) next = w.max;
    if (next == null) return KeyEventResult.ignored;
    if (Directionality.of(context) == TextDirection.rtl && (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowLeft)) {
      next = 2 * w.value - next;
    }
    _started = true;
    if (!_focusRing) setState(() => _focusRing = true);
    final v = math.min(w.max, math.max(w.min, next));
    if (v != w.value) w.onChanged?.call(v);
    return KeyEventResult.handled;
  }

  double get _areaH => _restSize.h * _unit + 8;

  @override
  Widget build(BuildContext context) {
    if (!_started) _value.snap(_fraction);
    final page = GlassScope.surfaceOf(context);
    final dark = ThemeData.estimateBrightnessForColor(page) == Brightness.dark;
    final tokens = dark ? ControlTokens.dark : ControlTokens.light;
    final w = widget;
    final iconSize = math.max(14.0, w.size.track + 4);
    final muted = const Color(0xFF737373);
    final shown = w.value.round();
    final step = (w.max - w.min) / 10;

    final track = LayoutBuilder(
      builder: (context, c) {
        _w = c.maxWidth;
        return SizedBox(
          key: _areaKey,
          height: _areaH,
          child: ValueListenableBuilder<int>(
            valueListenable: _frame,
            builder: (context, _, _) => _area(tokens, page),
          ),
        );
      },
    );

    return Opacity(
      opacity: _enabled ? 1 : 0.4,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (w.label != null || w.showValue)
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.5, letterSpacing: 0),
                  child: Row(
                    children: [
                      if (w.label != null) Text(w.label!, style: TextStyle(color: dark ? Colors.white : const Color(0xFF171717))),
                      const Spacer(),
                      if (w.showValue) Text('$shown', style: const TextStyle(color: Color(0xFF737373), fontFeatures: [FontFeature.tabularFigures()])),
                    ],
                  ),
                ),
              ),
            ),
          IconTheme.merge(
            data: IconThemeData(color: muted, size: iconSize),
            child: Row(
              spacing: 16,
              children: [
                if (w.startIcon != null) w.startIcon!,
                Expanded(
                  child: Semantics(
                    slider: true,
                    label: w.label,
                    value: '$shown',
                    increasedValue: '${math.min(w.max, w.value + step).round()}',
                    decreasedValue: '${math.max(w.min, w.value - step).round()}',
                    enabled: _enabled,
                    onIncrease: _enabled ? () => w.onChanged!(math.min(w.max, w.value + step)) : null,
                    onDecrease: _enabled ? () => w.onChanged!(math.max(w.min, w.value - step)) : null,
                    child: Focus(
                      focusNode: _focus,
                      canRequestFocus: _enabled,
                      onKeyEvent: _key,
                      onFocusChange: (f) {
                        if (!f && _focusRing) setState(() => _focusRing = false);
                      },
                      child: MouseRegion(
                        cursor: !_enabled ? SystemMouseCursors.forbidden : (_drag != null ? SystemMouseCursors.grabbing : SystemMouseCursors.grab),
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: _down,
                          onPointerMove: _move,
                          onPointerUp: _up,
                          onPointerCancel: (e) => _up(e, cancel: true),
                          child: CustomPaint(foregroundPainter: _focusRing ? _FocusRing() : null, child: track),
                        ),
                      ),
                    ),
                  ),
                ),
                if (w.endIcon != null) w.endIcon!,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _area(ControlTokens tokens, Color page) {
    final unit = _unit, areaH = _areaH;
    final trackH = _track * unit;
    final fillEnd = _value.x * _length * unit;
    final program = GlassScope.plainOf(context) ? null : ControlProgram.program;
    final g = _glass();
    final l = g.lens;
    final canvasW = _w + _margin.x * 2 * unit;
    final canvasH = (_margin.top + _margin.bottom) * unit;
    final stretchX = 1 + _stretch.abs(), stretchY = 1 - _stretch.abs() * 0.45;
    final shine = clamp01(_shine.x);
    final dark = luminanceOf(rgbOf(page)) < 0.5;
    final strength = dark ? PressLight.strengthDark : PressLight.strength;
    final span = math.min(math.max(PressLight.sizeMin, PressLight.sizeMax), math.max(PressLight.sizeMin, PressLight.size * 2 * math.max(l.hx * stretchX, l.hy * stretchY) * unit));
    final lens = ControlLens(
      width: canvasW,
      height: canvasH,
      unit: unit,
      x: _margin.x + g.x,
      y: _margin.top,
      hx: l.hx,
      hy: l.hy,
      radius: l.radius,
      bevel: l.bevel,
      refract: l.refract,
      mag: l.mag,
      disp: l.disp,
      blurCenter: l.blurCenter,
      blurEdge: l.blurEdge,
      frost: l.frost,
      rim: l.rim,
      caustic: l.caustic,
      inner: l.inner,
      topRefl: l.topRefl,
      shadowOpacity: l.shadowOpacity,
      shadowSoftness: l.shadowSoftness,
      shadowOffset: l.shadowOffset,
      stretchX: stretchX,
      stretchY: stretchY,
      shiftX: _stretch * -60,
      // The resting thumb is a white pill in both themes; it turns to glass only while held.
      frostCenter: rgbOf(const Color(0xFFFFFFFF)),
      frostEdge: rgbOf(const Color(0xFFE9EBEF)),
      surface: rgbOf(page),
      lightAim: _aim(g.x * unit),
      lightMix: _pointerMix,
      light: shine > 0 ? (x: _shineAt.dx / unit, y: _shineAt.dy / unit, r: span / unit, amount: shine * clamp01(strength)) : null,
    );
    final drawn = program != null || glassAssumeDrawn;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The track and its fill (draw.ts `drawTrack`).
        Positioned(
          left: 0,
          right: 0,
          top: areaH / 2 - trackH / 2,
          height: trackH,
          child: CustomPaint(painter: _TrackPainter(fillEnd: fillEnd, track: tokens.track, accent: widget.color ?? tokens.accent)),
        ),
        if (program != null)
          Positioned(
            left: -_margin.x * unit,
            top: areaH / 2 - _margin.top * unit,
            width: canvasW,
            height: canvasH,
            child: IgnorePointer(child: ControlCanvas(program: program, lens: lens)),
          )
        else if (!drawn)
          // Where no glass draws: the resting pill, flat.
          Positioned(
            left: (g.x - l.hx * stretchX) * unit,
            top: areaH / 2 - l.hy * stretchY * unit,
            width: 2 * l.hx * stretchX * unit,
            height: 2 * l.hy * stretchY * unit,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(l.radius * unit),
                  boxShadow: const [BoxShadow(color: Color(0x24000000), offset: Offset(0, 1), blurRadius: 3)],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// The way the cursor light comes from: the angle the pointer lies at from the lens, in
  /// half-degree steps.
  double _aim(double cx) {
    final pointer = _scope?.pointer.value;
    final box = _areaKey.currentContext?.findRenderObject() as RenderBox?;
    if (pointer == null || box == null || !box.attached) return -math.pi / 2;
    final d = pointer - box.localToGlobal(Offset(cx, _areaH / 2));
    if (d.distance <= 0.5) return -math.pi / 2;
    return (math.atan2(d.dy, d.dx) * (360 / math.pi)).roundToDouble() * math.pi / 360;
  }
}

/// The inactive pill and the accent fill ending at [fillEnd] (draw.ts `drawTrack`).
class _TrackPainter extends CustomPainter {
  _TrackPainter({required this.fillEnd, required this.track, required this.accent});
  final double fillEnd;
  final Color track, accent;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, r), Paint()..color = track);
    if (fillEnd <= 0) return;
    final end = math.max(size.height, fillEnd);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, end, size.height), r), Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_TrackPainter old) => old.fillEnd != fillEnd || old.track != track || old.accent != accent;
}

class _FocusRing extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).inflate(5), Radius.circular(size.height / 2 + 5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF3291FF),
    );
  }

  @override
  bool shouldRepaint(_FocusRing old) => false;
}
