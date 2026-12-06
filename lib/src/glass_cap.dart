import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'engine/constants.dart';
import 'engine/control_lens.dart';
import 'engine/glass_lens.dart' show luminanceOf, rgbOf;
import 'engine/glass_program.dart' show glassAssumeDrawn;
import 'engine/render_glass.dart' show GlassStats;
import 'engine/spring.dart';
import 'glass_scope.dart';

/// Draws a cap's mark (a check, a dot) at [centre] in a [box]-px box, [progress] 0–1 of the way in;
/// it paints at [progress] opacity, as the fill beneath it does.
typedef GlassCapMark = void Function(Canvas canvas, double progress, Offset centre, double box);

// A 100-unit glass cap over a recessed box (controls/Checkbox.tsx `useGlassCap`).
const double _box = 100;
const _margin = (x: 40.0, top: 40.0, bottom: 120.0);
// The cap overhangs the box and bends it at rest too, so the glass always reads as glass.
const double _cap = 1.2;
const double _restBend = 0.55;

/// Shared by [GlassCheckbox] and the radio group: a glass cap over a recessed box whose fill and
/// mark draw in beneath it as it turns [on], and which swells while [pressed].
class GlassCap extends StatefulWidget {
  const GlassCap({
    super.key,
    required this.box,
    required this.radius,
    required this.on,
    required this.pressed,
    required this.swell,
    required this.mark,
    this.color,
    this.light,
  });

  /// The box's side in logical px.
  final double box;

  /// The box's corner in design units of a 100-unit box (50: a circle).
  final double radius;
  final bool on, pressed;
  final double swell;
  final GlassCapMark mark;

  /// The fill while on. Left out: the kit's blue.
  final Color? color;

  /// Where a held press lights the glass, in logical px from the box's centre (zero for a key);
  /// null: not held.
  final Offset? light;

  @override
  State<GlassCap> createState() => _GlassCapState();
}

class _GlassCapState extends State<GlassCap> with SingleTickerProviderStateMixin {
  late final _fill = Spring(widget.on ? 1 : 0);
  final _press = Spring();
  final _shine = Spring();
  double _pointerMix = 0;
  GlassScopeData? _scope;
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  final _frame = ValueNotifier(0);
  final _key = GlobalKey();
  Offset _shineAt = Offset.zero;

  double get _unit => widget.box / _box;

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
  void didUpdateWidget(GlassCap old) {
    super.didUpdateWidget(old);
    if (old.on != widget.on || old.pressed != widget.pressed || old.light != widget.light) _wake();
  }

  @override
  void dispose() {
    _scope?.pointer.removeListener(_wake);
    _ticker.dispose();
    _frame.dispose();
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
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    var moving = false;
    if (reduced) {
      _fill.snap(widget.on ? 1 : 0);
      _press.snap(widget.pressed ? 1 : 0);
      _shine.snap(widget.light != null ? PressLight.press : 0);
    } else {
      final a = _fill.step(widget.on ? 1 : 0, const SpringSpec(18, 1), dt);
      final b = _press.step(widget.pressed ? 1 : 0, Springs.press, dt);
      // The press light (runtime.ts `pointerLight`): it rises while held and fades once let go.
      final held = widget.light != null;
      final c = _shine.step(
        held ? PressLight.press : 0,
        held ? SpringSpec(2 * math.pi / PressLight.rise, clamp01(1 - PressLight.riseBounce, 0.05, 1)) : SpringSpec(2 * math.pi / PressLight.fade, 1),
        dt,
      );
      moving = a || b || c;
    }
    if (widget.light != null) _shineAt = widget.light!;
    final pointerTarget = _scope?.pointer.value != null ? 1.0 : 0.0;
    _pointerMix = reduced ? pointerTarget : _pointerMix + (pointerTarget - _pointerMix) * math.min(1, dt * 6);
    if ((_pointerMix - pointerTarget).abs() < 0.002) _pointerMix = pointerTarget;
    _frame.value++;
    if (!moving && _pointerMix == pointerTarget) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    final page = GlassScope.surfaceOf(context);
    final dark = ThemeData.estimateBrightnessForColor(page) == Brightness.dark;
    final tokens = dark ? ControlTokens.dark : ControlTokens.light;
    return SizedBox.square(
      key: _key,
      dimension: widget.box,
      child: ValueListenableBuilder<int>(
        valueListenable: _frame,
        builder: (context, _, _) => _draw(tokens, page),
      ),
    );
  }

  Widget _draw(ControlTokens tokens, Color page) {
    final unit = _unit, box = widget.box;
    final program = GlassScope.plainOf(context) ? null : ControlProgram.program;
    final lensSide = _box * _cap * widget.swell;
    final scaled = ControlOptics.slider.scaled(lensSide / 120);
    final o = ControlOptics(
      refraction: scaled.refraction,
      restRefraction: scaled.refraction * _restBend,
      bevelWidth: scaled.bevelWidth,
      cornerRadius: widget.radius * _cap * widget.swell,
      shadowSoftness: scaled.shadowSoftness,
      shadowOffset: scaled.shadowOffset,
    );
    final l = ControlLens.pressed(_press.x, (w: _box * _cap, h: _box * _cap), (w: lensSide, h: lensSide), 0, o);
    final canvasW = (_box + _margin.x * 2) * unit;
    final canvasH = (_box + _margin.top + _margin.bottom) * unit;
    final x = _margin.x + _box / 2, y = _margin.top + _box / 2;
    final drawn = program != null || glassAssumeDrawn;
    final shine = clamp01(_shine.x);
    final dark = luminanceOf(rgbOf(page)) < 0.5;
    final span = math.min(math.max(PressLight.sizeMin, PressLight.sizeMax), math.max(PressLight.sizeMin, PressLight.size * 2 * math.max(l.hx, l.hy) * unit));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The recessed box, the fill and the mark: all beneath the glass.
        Positioned.fill(
          child: CustomPaint(
            painter: _BoxPainter(
              radius: widget.radius / _box * box,
              well: tokens.well,
              fill: widget.color ?? tokens.accent,
              progress: clamp01(_fill.x),
              mark: widget.mark,
            ),
          ),
        ),
        if (program != null)
          Positioned(
            left: -_margin.x * unit,
            top: -_margin.top * unit,
            width: canvasW,
            height: canvasH,
            child: IgnorePointer(
              child: ControlCanvas(
                program: program,
                lens: ControlLens(
                  width: canvasW,
                  height: canvasH,
                  unit: unit,
                  x: x,
                  y: y,
                  hx: l.hx,
                  hy: l.hy,
                  radius: widget.radius * (l.hy / (_box / 2)),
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
                  frostCenter: rgbOf(tokens.frostCenter),
                  frostEdge: rgbOf(tokens.frostEdge),
                  surface: rgbOf(page),
                  lightAim: _aim(Offset(box / 2, box / 2)),
                  lightMix: _pointerMix,
                  light: shine > 0
                      ? (x: _shineAt.dx / unit, y: _shineAt.dy / unit, r: span / unit, amount: shine * clamp01(dark ? PressLight.strengthDark : PressLight.strength))
                      : null,
                ),
              ),
            ),
          )
        else if (!drawn)
          // No shader yet: a faint rim stands in for the cap.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.radius / _box * box),
                  border: Border.all(color: const Color(0x1A000000)),
                ),
              ),
            ),
          ),
      ],
    );
  }

  double _aim(Offset centre) {
    final pointer = _scope?.pointer.value;
    final b = _key.currentContext?.findRenderObject() as RenderBox?;
    if (pointer == null || b == null || !b.attached) return -math.pi / 2;
    final d = pointer - b.localToGlobal(centre);
    if (d.distance <= 0.5) return -math.pi / 2;
    return (math.atan2(d.dy, d.dx) * (360 / math.pi)).roundToDouble() * math.pi / 360;
  }
}

class _BoxPainter extends CustomPainter {
  _BoxPainter({required this.radius, required this.well, required this.fill, required this.progress, required this.mark});
  final double radius, progress;
  final Color well, fill;
  final GlassCapMark mark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas.drawRRect(r, Paint()..color = well);
    if (progress <= 0) return;
    // Each at the fill's opacity, as a 2D canvas's globalAlpha paints them (not as one group).
    canvas.drawRRect(r, Paint()..color = fill.withValues(alpha: fill.a * progress));
    mark(canvas, progress, size.center(Offset.zero), size.width);
  }

  @override
  bool shouldRepaint(_BoxPainter old) =>
      old.radius != radius || old.progress != progress || old.well != well || old.fill != fill || old.mark != mark;
}
