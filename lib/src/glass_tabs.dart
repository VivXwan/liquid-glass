import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'engine/constants.dart';
import 'engine/flash.dart';
import 'engine/glass_lens.dart';
import 'engine/glass_program.dart';
import 'engine/render_glass.dart';
import 'engine/spring.dart';
import 'glass_scope.dart';
import 'glass_haptics.dart';

/// One option of [GlassTabs]: its value, its label and an icon before it. [semanticLabel]
/// names an option that shows only an icon.
@immutable
class GlassTabOption<T> {
  const GlassTabOption({required this.value, this.label, this.icon, this.semanticLabel});
  final T value;
  final String? label;
  final Widget? icon;
  final String? semanticLabel;
}

/// The heights of [GlassTabs] (glass-tabs.tsx `sizes`).
enum GlassTabsSize {
  /// 28 px options, 12 px labels.
  sm(height: 28, padX: 12, fontSize: 12, lineHeight: 16, gap: 6, icon: 14),

  /// 32 px options, 13 px labels.
  md(height: 32, padX: 14, fontSize: 13, lineHeight: 19.5, gap: 6, icon: 16),

  /// 40 px options, 14 px labels.
  lg(height: 40, padX: 16, fontSize: 14, lineHeight: 20, gap: 8, icon: 16);

  const GlassTabsSize({
    required this.height,
    required this.padX,
    required this.fontSize,
    required this.lineHeight,
    required this.gap,
    required this.icon,
  });
  final double height, padX, fontSize, lineHeight, gap, icon;
}

/// A segmented control whose selection slides as a liquid glass lens (glass-tabs.tsx and
/// glass-lens.tsx).
///
/// At rest the selected option sits on a flat highlight. When the selection changes, the lens
/// leaves the highlight, swells into clear glass that bends and magnifies the options it passes,
/// then settles into the flat highlight again. A label reads in the selected colour wherever the
/// lens covers it and in its own everywhere else: the colour is cut to the lens's shape.
///
/// Press and hold opens the glass where the press lands: on the selected option the lens opens
/// in place; on another, glass grows out of the press while the highlight fades, and settles
/// there when the press is let go (a quick tap still travels). Drag it and let go to choose.
/// Arrow keys move the selection (the lens is there at once). Under reduced motion, or where
/// glass is not drawn, the highlight simply jumps.
///
/// ```dart
/// GlassTabs<String>(
///   semanticLabel: 'Range',
///   value: range,
///   onChanged: (v) => setState(() => range = v),
///   options: const [GlassTabOption(value: 'day', label: 'Day'), GlassTabOption(value: 'week', label: 'Week')],
/// )
/// ```
class GlassTabs<T> extends StatefulWidget {
  const GlassTabs({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.onReselected,
    this.semanticLabel,
    this.size = GlassTabsSize.md,
    this.highlightColor,
    this.highlightRadius,
    this.trackColor,
    this.trackRadius,
    this.padding = 4,
    this.gap = 4,
    this.labelColor,
    this.selectedLabelColor,
    this.hoverLabelColor,
    this.optionHeight,
    this.optionPadding,
    this.textStyle,
    this.expand = false,
    this.stacked = false,
    this.direction = Axis.horizontal,
  });

  final List<GlassTabOption<T>> options;

  /// The selected value; any change slides the lens. Null: nothing selected.
  final T? value;
  final ValueChanged<T> onChanged;

  /// The chosen option chosen again (a tap on it): to go back to the start of what it shows, say.
  final ValueChanged<T>? onReselected;

  /// What the group is called, for a screen reader.
  final String? semanticLabel;
  final GlassTabsSize size;

  /// The flat highlight under the selected option, and the lens's colour. Default: white, on a
  /// dark page neutral-700.
  final Color? highlightColor;

  /// The highlight's corners: the lens travels as a rounded rectangle with them, and they grow
  /// with it as it swells. Left out: a pill.
  final double? highlightRadius;

  /// The track the options sit on. Default: black at 5%, on a dark page white at 8%.
  final Color? trackColor;

  /// The track's corners. Left out: a pill.
  final double? trackRadius;

  /// Room around the options inside the track, and between them (px).
  final double padding, gap;

  /// The labels' colour, the selected one's, and an unselected one's under the pointer.
  /// Default: neutral-500, neutral-900 and neutral-900 (on a dark page neutral-400, white, white).
  final Color? labelColor, selectedLabelColor, hoverLabelColor;

  /// The options' height and side padding, and the labels' style, over [size]'s.
  final double? optionHeight;
  final double? optionPadding;
  final TextStyle? textStyle;

  /// Fill the width given, the options sharing it evenly (a bar across the screen). Default:
  /// as wide as the options.
  final bool expand;

  /// The icon over the label, as on a bar at the bottom of an app (the options then as tall as
  /// both, with 6 px above and below, unless [optionHeight] says). Default: side by side.
  final bool stacked;

  /// How the options are laid out: side by side (default), or one under another, as on a rail
  /// down the side of a window. The lens travels and is dragged along this axis; [expand] then
  /// fills the height given, and the options share the width of the widest.
  final Axis direction;

  @override
  State<GlassTabs<T>> createState() => _GlassTabsState<T>();
}

/// One option is designed 80 units tall; the optics are scaled to the slider's 120-unit lens.
const double _optionUnits = 80;
const double _optics = _optionUnits * 1.35 / 120;

/// The lens swells while it travels: width +12%, height +35%.
const double _travelW = 0.12;
const double _travelH = 0.35;

/// A press on another option is held this long before glass appears under it; a quicker tap
/// sends the lens travelling.
const _hold = Duration(milliseconds: 100);

/// The choice comes right after the press is let go: this long without one, and the glass that
/// appeared goes out.
const _grace = Duration(milliseconds: 80);

/// An option's centre and size, in the control's own px; [r]: its corner radius, null for a pill.
typedef _Box = ({double x, double y, double w, double h, double? r});

class _GlassTabsState<T> extends State<GlassTabs<T>> with TickerProviderStateMixin {
  final _root = GlobalKey();
  List<GlobalKey> _keys = [];
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  final _frame = ValueNotifier<int>(0);
  final _focus = FocusNode(debugLabel: 'GlassTabs');
  bool _focused = false;

  /// The focus came from a pointer: no ring until a key is used (as CSS `:focus-visible`).
  bool _byPointer = false;
  int? _hovered;
  GlassScopeData? _scope;

  _Box? _target;
  bool _active = false;
  bool _pressed = false;
  int? _finger;
  bool _byKey = false;
  double? _dragX, _dragY;
  bool _apart = false;
  bool _leaving = false;
  bool _traveling = false;
  bool _wasTraveling = false;
  Timer? _holdTimer, _graceTimer;
  double _downX = 0, _downY = 0;
  int? _downOn;
  bool _moved = false;
  Offset _pointerAt = Offset.zero;

  bool get _vertical => widget.direction == Axis.vertical;

  /// A point's coordinate along the options' axis, and across it.
  double _along(double x, double y) => _vertical ? y : x;

  final _mx = Spring(), _my = Spring(), _mw = Spring(), _mh = Spring(), _mr = Spring();
  final _press = Spring();
  final _bud = Spring(1);
  final _flash = GlassFlash();
  final _shine = Spring();
  Offset _shineAt = Offset.zero;
  bool _shineHeld = false;
  double _pointerMix = 0;

  /// The selected highlight fading while glass is apart from it (null: no fade).
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 140));
  bool _fading = false;

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  bool get _drawn => !GlassScope.plainOf(context) && (GlassProgram.program != null || glassAssumeDrawn);
  bool get _lensy => _drawn && !_still;
  int get _selected => widget.options.indexWhere((o) => o.value == widget.value);

  @override
  void initState() {
    super.initState();
    _keys = List.generate(widget.options.length, (_) => GlobalKey());
    _fade.addListener(() => setState(() {}));
    if (GlassProgram.program == null) {
      GlassProgram.load().then((_) {
        if (mounted) setState(() {});
      });
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync(slide: false);
    });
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
    if (_still && _active) _stop();
  }

  @override
  void didUpdateWidget(GlassTabs<T> old) {
    super.didUpdateWidget(old);
    if (widget.options.length != _keys.length) {
      _keys = List.generate(widget.options.length, (_) => GlobalKey());
    }
    if (old.options.length != widget.options.length || old.size != widget.size) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sync(slide: false);
      });
    } else if (old.value != widget.value) {
      // The options stay where they are: the lens sets off in the frame that shows the choice,
      // so the labels change colour at once (no fade while it moves).
      _sync(slide: true);
    }
  }

  @override
  void dispose() {
    _scope?.pointer.removeListener(_pointerMoved);
    _holdTimer?.cancel();
    _graceTimer?.cancel();
    _ticker.dispose();
    _fade.dispose();
    _focus.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _pointerMoved() {
    if (_active) _wake();
  }

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  // ---- Measuring ----------------------------------------------------------------------------

  RenderBox? get _rootBox {
    final ro = _root.currentContext?.findRenderObject();
    return ro is RenderBox && ro.attached && ro.hasSize ? ro : null;
  }

  /// Each option's box in the control (null where it is not laid out).
  List<_Box?> _options() {
    final root = _rootBox;
    return [
      for (final k in _keys)
        () {
          final ro = k.currentContext?.findRenderObject();
          if (root == null || ro is! RenderBox || !ro.attached || !ro.hasSize) return null;
          final c = MatrixUtils.transformPoint(ro.getTransformTo(root), ro.size.center(Offset.zero));
          return (x: c.dx, y: c.dy, w: ro.size.width, h: ro.size.height, r: widget.highlightRadius) as _Box?;
        }(),
    ];
  }

  _Box? _measure() {
    final i = _selected;
    if (i < 0 || i >= _keys.length) return null;
    final b = _options()[i];
    return b == null || b.w < 2 || b.h < 2 ? null : b;
  }

  /// The option nearest a point (across counts four times less than along).
  int? _nearest(double x, double y) {
    int? best;
    var d = double.infinity;
    final all = _options();
    for (var i = 0; i < all.length; i++) {
      final o = all[i];
      if (o == null) continue;
      final dd = _vertical ? (o.y - y).abs() + (o.x - x).abs() * 4 : (o.x - x).abs() + (o.y - y).abs() * 4;
      if (dd < d) {
        d = dd;
        best = i;
      }
    }
    return best;
  }

  /// The option under a point, or none.
  int? _optionAt(Offset p) {
    final all = _options();
    for (var i = 0; i < all.length; i++) {
      final o = all[i];
      if (o != null && (p.dx - o.x).abs() <= o.w / 2 && (p.dy - o.y).abs() <= o.h / 2) return i;
    }
    return null;
  }

  // ---- The lens -----------------------------------------------------------------------------

  void _place(_Box b) {
    _mx.snap(b.x);
    _my.snap(b.y);
    _mw.snap(b.w);
    _mh.snap(b.h);
    _mr.snap(b.r ?? math.min(b.w, b.h) / 2);
  }

  void _start() {
    if (_active || _target == null) return;
    _place(_target!);
    _active = true;
    _wake();
    _rebuild();
  }

  /// Builds again, unless a build is under way (a choice arriving from the parent).
  void _rebuild() {
    if (!mounted) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  void _stop() {
    _active = false;
    _press.snap(0);
    _apart = _leaving = false;
    _bud.snap(1);
    _fading = false;
    _fade.value = 0;
    _traveling = _wasTraveling = false;
    if (_target != null) _place(_target!);
    _rebuild();
  }

  void _sync({required bool slide}) {
    final old = _target;
    final next = _measure();
    final same = next != null &&
        old != null &&
        (next.x - old.x).abs() < 0.5 &&
        (next.y - old.y).abs() < 0.5 &&
        (next.w - old.w).abs() < 0.5 &&
        (next.h - old.h).abs() < 0.5 &&
        next.r == old.r;
    if (same) return;
    // Glass that appeared under the press is the selection's lens from here on: it settles.
    if (_apart) {
      _apart = _leaving = false;
      _graceTimer?.cancel();
      _fading = false;
      _fade.value = 0;
    }
    if (!slide || _byKey || next == null || old == null || !_lensy) {
      _target = next;
      if (_active && !_pressed) _stop();
      return;
    }
    _start();
    _target = next;
    // From its first frame the selected label reads as unselected: the lens has left it.
    _traveling = true;
    // The frame that shows the choice is the lens's first step, as the original's first
    // animation frame after it (the ticker only runs from the next one).
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) _step(1 / 60);
    _wake();
  }

  void _tick(Duration now) {
    final dt = GlassStats.frameDt(_last, now);
    _last = now;
    var moving = _step(dt);

    // The light of a lens that lands by itself, and of a press held on it.
    moving |= _flash.step(dt);
    moving |= _shine.step(
      _shineHeld ? PressLight.press : 0,
      _shineHeld
          ? SpringSpec(2 * math.pi / PressLight.rise, clamp01(1 - PressLight.riseBounce, 0.05, 1))
          : SpringSpec(2 * math.pi / PressLight.fade, 1),
      dt,
    );
    final pointerTarget = _scope?.pointer.value != null ? 1.0 : 0.0;
    _pointerMix += (pointerTarget - _pointerMix) * math.min(1, dt * 6);
    if ((_pointerMix - pointerTarget).abs() < 0.002) _pointerMix = pointerTarget;
    moving |= _pointerMix != pointerTarget;

    // Landed and lit no more: the flat highlight takes over again.
    if (_active && !_landing && !_pressed && !_apart && _flash.out && _shine.x <= 0.004) _stop();
    _frame.value++;
    if (!moving && !_active && _flash.out && _shine.x <= 0.004) _ticker.stop();
  }

  /// Whether the lens's springs still move (set by [_step]).
  bool _landing = false;

  bool _step(double dt) {
    final target = _target;
    if (!_active || target == null) return _landing = false;
    if (_still || !_drawn) {
      _stop();
      return _landing = false;
    }
    var goal = target;
    final drag = _dragX;
    if (drag != null) {
      final all = _options().whereType<_Box>().toList();
      final near = _nearest(drag, _dragY ?? _my.x);
      if (near != null && all.isNotEmpty) {
        final o = _options()[near]!;
        if (_vertical) {
          final ys = all.map((o) => o.y);
          goal = (x: o.x, y: (_dragY ?? o.y).clamp(ys.reduce(math.min), ys.reduce(math.max)), w: o.w, h: o.h, r: target.r);
        } else {
          final xs = all.map((o) => o.x);
          goal = (x: drag.clamp(xs.reduce(math.min), xs.reduce(math.max)), y: o.y, w: o.w, h: o.h, r: target.r);
        }
      }
    } else if (_apart) {
      // Let go, it stays where it appeared.
      goal = (x: _mx.x, y: _my.x, w: _mw.x, h: _mh.x, r: target.r);
    }
    final spring = drag != null ? Springs.drag : Springs.slide;
    final a = _mx.step(goal.x, spring, dt);
    final b = _my.step(goal.y, spring, dt);
    final c = _mw.step(goal.w, spring, dt);
    final d = _mh.step(goal.h, spring, dt);
    final f = goal.r != null && _mr.step(goal.r!, spring, dt);
    // The lens stays clear until it is within 6% of an option's width from its target.
    final traveling = drag == null && math.sqrt(math.pow(_mx.x - goal.x, 2) + math.pow(_my.x - goal.y, 2)) > target.w * 0.06;
    // A lens that arrives by itself is lit softly as it lands (a surface's light of a choice).
    if (_wasTraveling && !traveling && !_pressed && !_apart && !_leaving) {
      final size = _rootBox?.size ?? Size(_mw.x, _mh.x);
      _flash.flash(Offset.zero, size, choice: size.height);
    }
    _wasTraveling = traveling;
    // Glass apart from the selection stays clear, on its way out too.
    final open = _pressed || traveling || _apart;
    final travelingNow = open && !_leaving;
    if (travelingNow != _traveling) {
      _traveling = travelingNow;
      setState(() {});
    }
    final e = _press.step(open ? 1 : 0, Springs.press, dt);
    final g = _bud.step(_leaving ? 0 : 1, Springs.press, dt);
    if (_leaving && _bud.x < 0.02) {
      _stop();
      return _landing = false;
    }
    return _landing = a || b || c || d || e || f || g;
  }

  // ---- Pointer --------------------------------------------------------------------------------

  void _choose(int i) {
    if (i < 0 || i >= widget.options.length) return;
    final v = widget.options[i].value;
    if (v == widget.value) {
      widget.onReselected?.call(v);
      return;
    }
    GlassHaptic.snap.play(context);
    widget.onChanged(v);
  }

  /// Glass appears under a press held on another option: it grows out of the press, already
  /// clear, while the selected highlight fades. Nothing is chosen until the press is let go.
  void _appear() {
    _holdTimer = null;
    final target = _target;
    if (!_pressed || _active || target == null || !_lensy) return;
    final x = _dragX ?? _downX;
    final y = _dragY ?? _downY;
    final near = _nearest(x, y);
    if (near == null) return;
    final boxes = _options().whereType<_Box>();
    final o = _options()[near]!;
    if (_vertical) {
      final ys = boxes.map((o) => o.y);
      _place((x: o.x, y: y.clamp(ys.reduce(math.min), ys.reduce(math.max)), w: o.w, h: o.h, r: target.r));
    } else {
      final xs = boxes.map((o) => o.x);
      _place((x: x.clamp(xs.reduce(math.min), xs.reduce(math.max)), y: o.y, w: o.w, h: o.h, r: target.r));
    }
    _bud.snap(0);
    _press.snap(1);
    _apart = _active = true;
    _dragX = x;
    _dragY = y;
    _fading = true;
    _fade.animateTo(1, curve: Curves.easeOut);
    _lightUnder();
    _wake();
    setState(() {});
  }

  /// The press chose nothing: the glass goes back into the point it grew from, and the
  /// highlight returns.
  void _leave() {
    _graceTimer = null;
    if (!_apart || _pressed) return;
    _leaving = true;
    _fade.animateBack(0, curve: Curves.easeOut);
    _wake();
  }

  /// A held pointer lights the lens it is on, where it is, until it lets go.
  void _lightUnder() {
    if (_finger == null || !_active) return;
    final lx = _pointerAt.dx - _mx.x, ly = _pointerAt.dy - _my.x;
    if (lx.abs() > _mw.x / 2 || ly.abs() > _mh.x / 2) return;
    _shineAt = Offset(lx, ly);
    _shineHeld = true;
  }

  void _down(PointerDownEvent e) {
    _byKey = false;
    if (e.buttons & kPrimaryButton == 0 || _finger != null) return;
    final on = _optionAt(e.localPosition);
    if (on == null) return;
    _finger = e.pointer;
    _downOn = on;
    _moved = false;
    _downX = e.localPosition.dx;
    _downY = e.localPosition.dy;
    _pointerAt = e.localPosition;
    if (!_lensy || _target == null) return;
    _holdTimer?.cancel();
    _graceTimer?.cancel();
    // A new press ends glass that was on its way out.
    if (_leaving) _stop();
    _pressed = true;
    // The glass opens where the press lands. On the selected option the lens opens in place,
    // at once. On another, a quick tap sends the lens travelling as ever; held or dragged, the
    // press has glass appear under it.
    final other = !_active && on != _selected;
    if (other) {
      _holdTimer = Timer(_hold, _appear);
    } else {
      _start();
      _lightUnder();
    }
    _wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _finger) return;
    _pointerAt = e.localPosition;
    if (!_lensy || _target == null) return;
    final x = e.localPosition.dx, y = e.localPosition.dy;
    if (!_moved && (_along(x, y) - _along(_downX, _downY)).abs() < 4) return;
    _moved = true;
    _dragX = x;
    _dragY = y;
    // Dragged before it was held long enough: the glass appears now.
    if (_holdTimer != null) {
      _holdTimer!.cancel();
      _appear();
    }
    _wake();
  }

  void _up(PointerEvent e, {bool cancel = false}) {
    if (e.pointer != _finger) return;
    _finger = null;
    _shineHeld = false;
    _holdTimer?.cancel();
    _holdTimer = null;
    final was = _pressed;
    _pressed = false;
    final on = _downOn;
    _downOn = null;
    if (!was) {
      // Glass is not drawn here: a tap chooses the option it began and ended on.
      if (!cancel && on != null && _optionAt(e.localPosition) == on) _choose(on);
      _wake();
      return;
    }
    if (_moved && _dragX != null && !cancel) {
      final near = _nearest(_dragX!, _dragY ?? _my.x);
      if (near != null && near != _selected) {
        _choose(near);
      } else {
        // Dragged back over the selected option, the glass settles on it like any dragged lens.
        _apart = false;
      }
    } else if (!cancel && on != null && _optionAt(e.localPosition) == on) {
      // A tap (or a press held where glass appeared): the option it was on is chosen.
      _choose(on);
    }
    // Let go where it appeared: the choice that follows settles it. A press that is cancelled,
    // or one no choice follows, chooses nothing.
    if (_apart) {
      if (cancel) {
        _leave();
      } else {
        _graceTimer = Timer(_grace, _leave);
      }
    }
    _dragX = _dragY = null;
    _wake();
  }

  // ---- Keys -----------------------------------------------------------------------------------

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (_byPointer) setState(() => _byPointer = false);
    final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    final k = e.logicalKey;
    int? step;
    if (k == LogicalKeyboardKey.arrowRight) step = rtl ? -1 : 1;
    if (k == LogicalKeyboardKey.arrowLeft) step = rtl ? 1 : -1;
    if (k == LogicalKeyboardKey.arrowDown) step = 1;
    if (k == LogicalKeyboardKey.arrowUp) step = -1;
    final n = widget.options.length;
    if (n == 0) return KeyEventResult.ignored;
    if (step != null) {
      _byKey = true;
      final i = _selected;
      _choose(i < 0 ? 0 : (i + step) % n);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.home || k == LogicalKeyboardKey.end) {
      _byKey = true;
      _choose(k == LogicalKeyboardKey.home ? 0 : n - 1);
      return KeyEventResult.handled;
    }
    if ((k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.enter) && _selected < 0) {
      _byKey = true;
      _choose(0);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---- Building -------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final surface = GlassScope.surfaceOf(context);
    final dark = ThemeData.estimateBrightnessForColor(surface) == Brightness.dark;
    final size = widget.size;
    final own = widget.labelColor ?? (dark ? const Color(0xFFA3A3A3) : const Color(0xFF737373));
    final selectedColor = widget.selectedLabelColor ?? (dark ? Colors.white : const Color(0xFF171717));
    final hover = widget.hoverLabelColor ?? (dark ? Colors.white : const Color(0xFF171717));
    final highlight = widget.highlightColor ?? (dark ? const Color(0xFF404040) : Colors.white);
    final trackColor = widget.trackColor ?? (dark ? const Color(0x14FFFFFF) : const Color(0x0D000000));
    final track = Color.alphaBlend(trackColor, surface);
    // Beneath the clear lens a label takes the selected colour too, so the colour changes at the
    // lens's edge. Not where the label would be lost on the track: there it keeps its own.
    double reads(Color c) {
      final a = Color.alphaBlend(c, track).computeLuminance(), b = track.computeLuminance();
      return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
    }

    Color through(Color c) => reads(selectedColor) >= reads(c) ? selectedColor : c;
    final selected = _selected;
    final style = TextStyle(
      fontSize: size.fontSize,
      height: size.lineHeight / size.fontSize,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    ).merge(widget.textStyle);
    final trackRadius = widget.trackRadius == null ? BorderRadius.circular(999) : BorderRadius.circular(widget.trackRadius!);
    final optionRadius = widget.highlightRadius == null ? BorderRadius.circular(999) : BorderRadius.circular(widget.highlightRadius!);
    final keyboard = _focused && !_byPointer && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final moving = _active;

    // An option's colour at rest: the selected one's (painted as unselected while the lens
    // travels, so it reads under clear glass), or its own, darker under the pointer.
    Color colourOf(int i) {
      if (i == selected) return _traveling ? own : selectedColor;
      return _hovered == i ? hover : own;
    }

    Widget label(int i, Color colour, {bool keyed = false, bool animate = false}) {
      final o = widget.options[i];
      Widget content(Color c) => IconTheme.merge(
            data: IconThemeData(color: c, size: size.icon),
            child: DefaultTextStyle.merge(
              style: style.copyWith(color: c),
              child: Flex(
                direction: widget.stacked ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                spacing: widget.stacked ? 2 : size.gap,
                children: [
                  if (o.icon != null) o.icon!,
                  if (o.label != null && o.label!.isNotEmpty)
                    // Given a share of the bar (or the rail's width), a label gives way to its icon
                    // and ellipsizes rather than overflow.
                    if (widget.expand || _vertical)
                      Flexible(child: Text(o.label!, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis))
                    else
                      Text(o.label!, maxLines: 1, softWrap: false, overflow: TextOverflow.clip),
                ],
              ),
            ),
          );
      return SizedBox(
        key: keyed ? _keys[i] : null,
        // Filling the bar, an option takes its share whole (the stack around it would loosen it).
        width: widget.expand || _vertical ? double.infinity : null,
        height: widget.optionHeight ?? (widget.stacked ? size.icon + 2 + size.lineHeight + 12 : size.height),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.optionPadding ?? size.padX),
          child: Center(
            widthFactor: 1,
            child: animate
                ? TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: colour),
                    duration: moving ? Duration.zero : const Duration(milliseconds: 200),
                    builder: (context, c, _) => content(c ?? colour),
                  )
                : content(colour),
          ),
        ),
      );
    }

    Widget row(Widget Function(int i) option) {
      Widget line = Flex(
        direction: widget.direction,
        mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: _vertical ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
        spacing: widget.gap,
        children: [
          for (var i = 0; i < widget.options.length; i++) widget.expand ? Expanded(child: option(i)) : option(i),
        ],
      );
      // Down a rail the options share the width of the widest.
      if (_vertical) line = IntrinsicWidth(child: line);
      return Padding(padding: EdgeInsets.all(widget.padding), child: line);
    }

    // The options as they rest: the flat highlight under the selected one.
    final options = row((i) {
      final o = widget.options[i];
      final isSelected = i == selected;
      final hl = !isSelected ? 0.0 : (!moving ? 1.0 : (_fading ? 1 - _fade.value : 0.0));
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = i),
        onExit: (_) => setState(() => _hovered = _hovered == i ? null : _hovered),
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: isSelected,
          button: true,
          label: o.semanticLabel ?? o.label,
          onTap: () => _choose(i),
          child: Stack(
            children: [
              if (hl > 0)
                Positioned.fill(
                  child: Opacity(
                    opacity: hl,
                    child: DecoratedBox(decoration: BoxDecoration(color: highlight, borderRadius: optionRadius)),
                  ),
                ),
              if (isSelected && keyboard)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: optionRadius,
                      border: Border.all(color: const Color(0xFF3291FF), width: 2, strokeAlign: BorderSide.strokeAlignOutside),
                    ),
                  ),
                ),
              ExcludeSemantics(child: label(i, colourOf(i), keyed: true, animate: true)),
            ],
          ),
        ),
      );
    });

    final program = _drawn ? GlassProgram.program : null;
    Widget lensLayers = const SizedBox.shrink();
    if (_active && program != null) {
      lensLayers = ValueListenableBuilder<int>(
        valueListenable: _frame,
        builder: (context, _, _) {
          final lens = _lens(highlight, surface);
          if (lens == null) return const SizedBox.shrink();
          final body = RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(_mx.x, _my.x), width: 2 * lens.hx, height: 2 * lens.hy),
            Radius.circular(math.min(lens.radius, math.min(lens.hx, lens.hy))),
          );
          final frost = 1 - clamp01(_press.x);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              // What the clear lens bends: the labels in the colour they take beneath it, cut
              // to its shape (the original's back picture).
              Positioned.fill(
                child: ClipRRect(
                  clipper: _RRectClip(body),
                  child: IgnorePointer(child: row((i) => label(i, through(i == selected && !_traveling ? selectedColor : own)))),
                ),
              ),
              Positioned(
                left: -lens.cx + _mx.x,
                top: -lens.cy + _my.x,
                width: lens.width,
                height: lens.height,
                child: GlassCanvas(program: program, lens: lens, live: true),
              ),
              // The labels in the selected colour on the frosted lens, fading as it clears
              // (the original's front layer).
              if (frost > 0.004)
                Positioned.fill(
                  child: ClipRRect(
                    clipper: _RRectClip(body),
                    child: IgnorePointer(
                      child: Opacity(opacity: frost, child: row((i) => label(i, selectedColor))),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }

    return Semantics(
      label: widget.semanticLabel,
      container: true,
      explicitChildNodes: true,
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _key,
        onFocusChange: (f) => setState(() {
          _focused = f;
          if (!f) _byPointer = false;
        }),
        child: Listener(
          onPointerDown: (e) {
            _byPointer = true;
            _focus.requestFocus();
            _down(e);
          },
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: (e) => _up(e, cancel: true),
          child: Stack(
            key: _root,
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: trackColor, borderRadius: trackRadius))),
              options,
              Positioned.fill(child: IgnorePointer(child: lensLayers)),
            ],
          ),
        ),
      ),
    );
  }

  /// The lens this frame (glass-lens.tsx `lens`), on a canvas around the whole control, or none.
  GlassLens? _lens(Color highlight, Color page) {
    final target = _target;
    final root = _rootBox;
    if (target == null || root == null) return null;
    // Glass that appears apart from the selection grows out of the press, whole and already
    // clear: the open lens, scaled about its centre.
    final s = clamp01(_bud.x, 0, 1.15);
    if (s < 0.02) return null;
    final p = clamp01(_press.x, -0.12, 1.15);
    final pc = clamp01(_press.x);
    final frost = 1 - pc;
    const padX = 16.0;
    // Room for the larger of the lens and its target: it may travel between sizes.
    final tall = math.max(target.h, _mh.x);
    final padTop = (tall * 0.3 + 6).roundToDouble();
    final padBottom = (tall * 1.1 + 8).roundToDouble();
    final unit = (_mh.x / _optionUnits) * s;
    // The lens swells across its travel and stretches a little along it.
    final swell = 1 + _travelH * p;
    final along = 1 + _travelW * p;
    final hx = (_mw.x / 2) * (_vertical ? swell : along) * s;
    final hy = (_mh.x / 2) * (_vertical ? along : swell) * s;
    final bevel = lerp(_optionUnits * 0.42, 62 * _optics, pc);
    final pill = target.r == null;
    // The highlight's corners, growing with the glass; a pill stays a pill.
    final radius = pill ? 999.0 : math.min(_mr.x * swell * s, math.min(hx, hy));
    final surface = rgbOf(page);
    final pageL = luminanceOf(surface);
    final shine = clamp01(_shine.x);
    return GlassLens(
      width: root.size.width + 2 * padX,
      height: root.size.height + padTop + padBottom,
      unit: unit,
      cx: padX + _mx.x,
      cy: padTop + _my.x,
      hx: hx,
      hy: hy,
      radius: radius,
      // Shading deeper than a square corner would meet in diagonal seams: the bevel stays
      // within the corner, and the bend keeps the depth it has on a pill.
      bevel: pill ? bevel : math.min(bevel, radius / unit * 1.2),
      band: pill ? null : bevel * 0.35,
      shadow: 0.12 * lerp(0.55, 1, pc),
      shadowSoftness: 34 * _optics * lerp(0.6, 1, pc),
      shadowOffset: 22 * _optics * lerp(0.5, 1, pc),
      strength: pc,
      color: rgbOf(highlight),
      surface: surface,
      edgeClear: 0,
      refraction: GlassRefraction(
        refract: lerp(6, 37, pc) * _optics * lerp(0.06, 1, pc),
        magnify: 0.12 * pc,
        dispersion: 0.12 * pc,
        blurCenter: lerp(0.35, 4, frost),
        blurEdge: lerp(2.2, 4, frost),
        frost: frost,
      ),
      // What the rim mirrors while the lens travels (clear): the page around the options.
      mirrorHeight: tall,
      lightAim: _aim(root),
      lightMix: _pointerMix,
      glow: _flash.now(),
      light: shine > 0
          ? (
              x: _shineAt.dx,
              y: _shineAt.dy,
              r: clamp01(PressLight.size * 2 * math.max(hx, hy), PressLight.sizeMin, PressLight.sizeMax),
              amount: shine * clamp01(lerp(PressLight.strengthDark, PressLight.strength, smooth(0.25, 0.6, pageL))),
            )
          : null,
    );
  }

  /// The way the cursor light comes from: the angle the pointer lies at from the lens, in
  /// half-degree steps.
  double _aim(RenderBox root) => glassLightAim(_scope?.pointer.value, root, Offset(_mx.x, _my.x));
}

class _RRectClip extends CustomClipper<RRect> {
  _RRectClip(this.rrect);
  final RRect rrect;

  @override
  RRect getClip(Size size) => rrect;

  @override
  bool shouldReclip(_RRectClip old) => old.rrect != rrect;
}
