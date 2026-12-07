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

/// The track's height in each size (controls/Switch.tsx `heights`).
enum GlassSwitchSize {
  sm(22),
  md(28),
  lg(36);

  const GlassSwitchSize(this.height);
  final double height;
}

/// A switch whose white knob swells into a clear lens of glass as it crosses the track
/// (controls/Switch.tsx). Tap it, or drag the knob and let go; a flick goes the way it was
/// flicked. The track fills with [color] as it turns on.
class GlassSwitch extends StatefulWidget {
  const GlassSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.description,
    this.color,
    this.size = GlassSwitchSize.md,
    this.labelSide = TextDirection.ltr,
    this.lensScale = 1.55,
    this.refraction = 26,
    this.knobBounce = 0.3,
    this.focusNode,
    this.semanticLabel,
  });

  final bool value;

  /// Null: disabled.
  final ValueChanged<bool>? onChanged;

  /// Beside the switch (a tap on it toggles too), with [description] under it in grey.
  final String? label, description;

  /// The track while on. Left out: the kit's blue.
  final Color? color;
  final GlassSwitchSize size;

  /// Where the label sits: [TextDirection.ltr] to the right of the switch, rtl to its left.
  final TextDirection labelSide;

  /// The pressed lens's size against the resting knob.
  final double lensScale;
  final double refraction;

  /// How much the knob overshoots as it lands (0–1).
  final double knobBounce;
  final FocusNode? focusNode;

  /// What a screen reader calls it without a [label].
  final String? semanticLabel;

  @override
  State<GlassSwitch> createState() => _GlassSwitchState();
}

// Design units: a 60-unit-tall track with a 51-unit frosted knob (iOS proportions).
const _trackSize = (w: 137.0, h: 60.0);
const _knob = (w: 81.0, h: 51.0);
const double _pad = (60 - 51) / 2;
const _margin = (x: 60.0, top: 50.0, bottom: 130.0);
const _flick = (speed: 0.11, window: 80.0);

class _GlassSwitchState extends State<GlassSwitch> with SingleTickerProviderStateMixin {
  late final _pos = Spring(widget.value ? 1 : 0);
  final _press = Spring();
  bool _pressed = false;
  double? _dragPos;
  ({int id, double startX, double startPos, bool moved, List<({double x, double t})> trail})? _drag;

  final _shine = Spring();
  Offset _shineAt = Offset.zero;
  bool _shineHeld = false;
  double _pointerMix = 0;
  GlassScopeData? _scope;

  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  final _frame = ValueNotifier(0);
  final _key = GlobalKey();
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  bool _focusRing = false;
  bool _keyDown = false;

  double get _unit => widget.size.height / _trackSize.h;
  double get _travel => _trackSize.w - _knob.w - _pad * 2;
  bool get _enabled => widget.onChanged != null;
  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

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
  void didUpdateWidget(GlassSwitch old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _wake();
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
    final moving = _step(dt, _reduced);
    _frame.value++;
    if (!moving) _ticker.stop();
  }

  bool _step(double dt, bool reduced) {
    final target = _dragPos ?? (widget.value ? 1.0 : 0.0);
    final held = _pressed || _keyDown;
    var moving = false;
    if (reduced) {
      _pos.snap(target);
      _press.snap(held ? 1 : 0);
      _shine.snap(_shineHeld ? PressLight.press : 0);
    } else {
      // The knob swells into the clear lens while it crosses the track, then settles.
      final travelling = _dragPos == null && (_pos.x - target).abs() > 0.08;
      final a = _dragPos != null ? _pos.step(target, const SpringSpec(40, 1), dt) : _pos.step(target, SpringSpec(15, 1 - widget.knobBounce), dt);
      final b = _press.step(held || travelling ? 1 : 0, Springs.press, dt);
      final c = _shine.step(
        _shineHeld ? PressLight.press : 0,
        _shineHeld
            ? SpringSpec(2 * math.pi / PressLight.rise, clamp01(1 - PressLight.riseBounce, 0.05, 1))
            : SpringSpec(2 * math.pi / PressLight.fade, 1),
        dt,
      );
      moving = a || b || c;
    }
    final pointerTarget = _scope?.pointer.value != null ? 1.0 : 0.0;
    _pointerMix = reduced ? pointerTarget : _pointerMix + (pointerTarget - _pointerMix) * math.min(1, dt * 6);
    if ((_pointerMix - pointerTarget).abs() < 0.002) _pointerMix = pointerTarget;
    return moving || _pointerMix != pointerTarget;
  }

  void _toggle(bool next) {
    if (next != widget.value && widget.onChanged != null) {
      GlassHaptic.toggle.play(context);
      widget.onChanged!(next);
    }
    _wake();
  }

  /// The knob's centre (logical px from the track's top-left).
  Offset get _knobCentre => Offset((_pad + _knob.w / 2 + _pos.x * _travel) * _unit, _trackSize.h / 2 * _unit);

  void _down(PointerDownEvent e) {
    if (!_enabled || e.buttons & kPrimaryButton == 0 || _drag != null) return;
    if (_focusRing) setState(() => _focusRing = false);
    _pressed = true;
    final t = e.timeStamp.inMicroseconds / 1000;
    _drag = (id: e.pointer, startX: e.localPosition.dx, startPos: widget.value ? 1.0 : 0.0, moved: false, trail: [(x: e.localPosition.dx, t: t)]);
    // The press lights the knob where it landed, if it landed on it.
    final at = e.localPosition - _knobCentre;
    if (at.dx.abs() <= _knob.w / 2 * _unit && at.dy.abs() <= _knob.h / 2 * _unit) {
      _shineAt = at;
      _shineHeld = true;
    }
    _wake();
  }

  void _move(PointerMoveEvent e) {
    final d = _drag;
    if (d == null || e.pointer != d.id) return;
    final t = e.timeStamp.inMicroseconds / 1000;
    d.trail.add((x: e.localPosition.dx, t: t));
    while (d.trail.length > 2 && t - d.trail.first.t > _flick.window) {
      d.trail.removeAt(0);
    }
    final dx = e.localPosition.dx - d.startX;
    if (!d.moved && dx.abs() < 3) return;
    _drag = (id: d.id, startX: d.startX, startPos: d.startPos, moved: true, trail: d.trail);
    _dragPos = clamp01(d.startPos + dx / (_travel * _unit));
    _wake();
  }

  void _up(PointerEvent e, {bool cancel = false}) {
    final d = _drag;
    if (d != null && e.pointer != d.id) return;
    _drag = null;
    _pressed = false;
    _shineHeld = false;
    _wake();
    if (d == null) return;
    // Taken by the system (a scroll, a gesture): nothing is toggled.
    if (cancel) {
      _dragPos = null;
      return;
    }
    final first = d.trail.first;
    final t = e.timeStamp.inMicroseconds / 1000;
    final span = t - first.t;
    final speed = span > 0 && span <= _flick.window * 2 ? (e.localPosition.dx - first.x) / span : 0.0;
    final next = !d.moved ? !widget.value : (speed.abs() >= _flick.speed ? speed > 0 : (_dragPos ?? 0) > 0.5);
    _dragPos = null;
    _toggle(next);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final k = e.logicalKey;
    if (k != LogicalKeyboardKey.space && k != LogicalKeyboardKey.enter) return KeyEventResult.ignored;
    if (!_enabled) return KeyEventResult.handled;
    if (e is KeyDownEvent) {
      if (!_focusRing) _focusRing = true;
      _keyDown = true;
      _shineAt = Offset.zero;
      _shineHeld = true;
      setState(() {});
      _wake();
    } else if (e is KeyUpEvent && _keyDown) {
      _keyDown = false;
      _shineHeld = false;
      _toggle(!widget.value);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final page = GlassScope.surfaceOf(context);
    final dark = ThemeData.estimateBrightnessForColor(page) == Brightness.dark;
    final w = _trackSize.w * _unit, h = _trackSize.h * _unit;
    final control = Focus(
      focusNode: _focus,
      canRequestFocus: _enabled,
      onKeyEvent: _onKey,
      onFocusChange: (f) {
        if (!f) {
          _keyDown = false;
          _shineHeld = false;
          if (_focusRing) setState(() => _focusRing = false);
          _wake();
        }
      },
      child: MouseRegion(
        cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: (e) => _up(e, cancel: true),
          child: CustomPaint(
            key: _key,
            foregroundPainter: _focusRing ? _FocusRing() : null,
            child: SizedBox(
              width: w,
              height: h,
              child: ValueListenableBuilder<int>(
                valueListenable: _frame,
                builder: (context, _, _) => _draw(dark ? ControlTokens.dark : ControlTokens.light, page),
              ),
            ),
          ),
        ),
      ),
    );

    Widget out = control;
    if (widget.label != null) {
      final text = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _enabled ? () => _toggle(!widget.value) : null,
        child: MouseRegion(
          cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.label!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.5, letterSpacing: 0, color: dark ? Colors.white : const Color(0xFF171717))),
              if (widget.description != null) Text(widget.description!, style: const TextStyle(fontSize: 12, height: 1.5, letterSpacing: 0, color: Color(0xFF737373))),
            ],
          ),
        ),
      );
      out = Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: widget.labelSide,
        spacing: 12,
        // The words wrap where the row is narrower than they are.
        children: [control, Flexible(child: ExcludeSemantics(child: text))],
      );
    }
    return Opacity(
      opacity: _enabled ? 1 : 0.4,
      child: Semantics(
        container: true,
        toggled: widget.value,
        enabled: _enabled,
        label: widget.label ?? widget.semanticLabel,
        hint: widget.description,
        onTap: _enabled ? () => _toggle(!widget.value) : null,
        child: out,
      ),
    );
  }

  Widget _draw(ControlTokens tokens, Color page) {
    final unit = _unit;
    final w = _trackSize.w * unit, h = _trackSize.h * unit;
    final program = GlassScope.plainOf(context) ? null : ControlProgram.program;
    final k = (_knob.h * widget.lensScale) / 120;
    final base = ControlOptics.slider.scaled(k);
    final o = ControlOptics(
      refraction: widget.refraction,
      restRefraction: base.restRefraction,
      bevelWidth: base.bevelWidth,
      cornerRadius: 999,
      shadowSoftness: base.shadowSoftness,
      shadowOffset: base.shadowOffset,
    );
    final l = ControlLens.pressed(_press.x, (w: _knob.w, h: _knob.h), (w: _knob.w * widget.lensScale, h: _knob.h * widget.lensScale), 1, o);
    final x = _margin.x + _pad + _knob.w / 2 + _pos.x * _travel;
    final y = _margin.top + _trackSize.h / 2;
    final shine = clamp01(_shine.x);
    final dark = luminanceOf(rgbOf(page)) < 0.5;
    final span = math.min(math.max(PressLight.sizeMin, PressLight.sizeMax), math.max(PressLight.sizeMin, PressLight.size * 2 * math.max(l.hx, l.hy) * unit));
    final canvasW = (_trackSize.w + _margin.x * 2) * unit;
    final canvasH = (_trackSize.h + _margin.top + _margin.bottom) * unit;
    final drawn = program != null || glassAssumeDrawn;
    final accent = widget.color ?? tokens.accent;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The track, its colour fading in as the knob crosses (draw.ts `drawTrack`).
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color.alphaBlend(accent.withValues(alpha: accent.a * clamp01(_pos.x)), tokens.track),
              borderRadius: BorderRadius.circular(h / 2),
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
                  // The resting knob stays a white pill in both themes.
                  frostCenter: rgbOf(const Color(0xFFFFFFFF)),
                  frostEdge: rgbOf(const Color(0xFFE9EBEF)),
                  surface: rgbOf(page),
                  lightAim: _aim(Offset((x - _margin.x) * unit, (y - _margin.top) * unit)),
                  lightMix: _pointerMix,
                  light: shine > 0
                      ? (x: _shineAt.dx / unit, y: _shineAt.dy / unit, r: span / unit, amount: shine * clamp01(dark ? PressLight.strengthDark : PressLight.strength))
                      : null,
                ),
              ),
            ),
          )
        else if (!drawn)
          Positioned(
            left: (x - _margin.x - l.hx) * unit,
            top: (y - _margin.top - l.hy) * unit,
            width: 2 * l.hx * unit,
            height: 2 * l.hy * unit,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(l.hy * unit),
                  boxShadow: const [BoxShadow(color: Color(0x24000000), offset: Offset(0, 1), blurRadius: 3)],
                ),
              ),
            ),
          ),
        SizedBox(width: w, height: h),
      ],
    );
  }

  double _aim(Offset centre) {
    final pointer = _scope?.pointer.value;
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (pointer == null || box == null || !box.attached) return -math.pi / 2;
    final d = pointer - box.localToGlobal(centre);
    if (d.distance <= 0.5) return -math.pi / 2;
    return (math.atan2(d.dy, d.dx) * (360 / math.pi)).roundToDouble() * math.pi / 360;
  }
}

class _FocusRing extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).inflate(3), Radius.circular(size.height / 2 + 3)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF3291FF),
    );
  }

  @override
  bool shouldRepaint(_FocusRing old) => false;
}
