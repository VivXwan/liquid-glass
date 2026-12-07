import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FragmentProgram, ImageFilter;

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
import 'glass_button.dart' show GlassPressCallback;
import 'glass_scope.dart';
import 'glass_swap.dart';
import 'glass_tempo.dart';
import 'glass_haptics.dart';

/// Where a [GlassSlideToConfirm] is in its action.
enum GlassSlideState { idle, pending, success }

/// The sizes of a [GlassSlideToConfirm]: the track's height, the thumb's (inset 4 px), the
/// label's and the icon's (glass-slide-to-confirm.tsx `sizes`).
enum GlassSlideSize {
  sm(height: 40, thumb: 32, fontSize: 13, iconSize: 16),
  md(height: 48, thumb: 40, fontSize: 14, iconSize: 18),
  lg(height: 56, thumb: 48, fontSize: 15, iconSize: 20),
  xl(height: 96, thumb: 88, fontSize: 20, iconSize: 32);

  const GlassSlideSize({required this.height, required this.thumb, required this.fontSize, required this.iconSize});
  final double height, thumb, fontSize, iconSize;
}

/// A slide-to-confirm track whose thumb is a lens of liquid glass (glass-slide-to-confirm.tsx).
/// Drag the thumb to the end to run one deliberate action; let go early and it springs back:
///
/// ```dart
/// GlassSlideToConfirm(
///   label: 'Slide to send \$240',
///   pendingLabel: 'Sending',
///   successLabel: 'Sent',
///   onConfirm: send, // return the Future: pending lasts until it completes
/// )
/// ```
///
/// At rest the thumb is frosted white glass and the label dim, a band of light crossing it.
/// Dragged, the glass clears: it bends the fill and the label it passes and stretches with its
/// speed; the fill trails it on a bridge that thins as they pull apart, and the track swells
/// around it like a membrane. The end confirms as the thumb reaches it, finger still down. While
/// the action runs the track draws in to a ring around the thumb and a spinner turns; on a
/// success the glass takes the fill's colour and the chevron bends into a check. It stays
/// confirmed unless [resetAfter] is set.
///
/// Keyboard: arrow keys move the thumb in tenths, End confirms, Home returns, and holding Space
/// or Enter glides it to the end. Under reduced motion, or where no glass draws, the thumb is a
/// plain white disc that follows the finger. It fills the width it is given.
class GlassSlideToConfirm extends StatefulWidget {
  const GlassSlideToConfirm({
    super.key,
    required this.label,
    required this.onConfirm,
    this.onConfirmError,
    this.pendingLabel,
    this.successLabel,
    this.errorLabel,
    this.threshold = 0.9,
    this.resetAfter,
    this.hint = true,
    this.shimmer = true,
    this.icon,
    this.size = GlassSlideSize.md,
    this.fillColor = const Color(0xFF3291FF),
    this.fillForegroundColor = Colors.white,
    this.fill = true,
    this.mirror = false,
    this.textStyle,
    this.focusNode,
  });

  /// The instruction written in the track, and the slider's name for a screen reader.
  final String label;

  /// Runs once the thumb reaches the end. Return a [Future] to stay pending until it completes.
  /// Null: disabled.
  final GlassPressCallback? onConfirm;

  /// Called when [onConfirm] throws or its Future fails; the thumb springs back to the start.
  final void Function(Object error, StackTrace stack)? onConfirmError;

  /// Written beside the spinner while [onConfirm] runs.
  final String? pendingLabel;

  /// Written beside the check once it succeeds.
  final String? successLabel;

  /// Replaces the instruction after a failure, until the next slide.
  final String? errorLabel;

  /// Share of the track the thumb must pass before letting go confirms. The end itself confirms
  /// without letting go.
  final double threshold;

  /// How long after a success the track opens again. Left out: it stays confirmed.
  final Duration? resetAfter;

  /// Nudge the thumb every few seconds until it has been touched, to show that it moves.
  final bool hint;

  /// The label is dim and a band of light crosses it again and again. `false` leaves it plain.
  final bool shimmer;

  /// The thumb's idle icon. Left out: a chevron, which bends into the check on a success.
  final Widget? icon;

  final GlassSlideSize size;

  /// The fill the thumb pulls behind it, and the success; and the colour written on it.
  final Color fillColor, fillForegroundColor;

  /// `false` leaves the track bare: the thumb pulls no fill, and [fillColor] colours the success alone.
  final bool fill;

  /// The held thumb's rim mirrors the page around the track.
  final bool mirror;

  /// The label's style (its size and colour come from the slider unless given here).
  final TextStyle? textStyle;
  final FocusNode? focusNode;

  @override
  State<GlassSlideToConfirm> createState() => _GlassSlideToConfirmState();
}

/// The thumb is designed 80 units tall; the optics are scaled to the slider's 120-unit lens.
const double _optionUnits = 80;
const double _optics = (_optionUnits * 1.35) / 120;

/// A flick confirms too: let go while the thumb still moves forward this fast (px per ms, over
/// the last `window` ms of the drag) past `from` of the way.
const _flick = (speed: 0.6, from: 0.5, window: 80);

/// The lens swells evenly while it is held or travels; speed stretches it like a drop.
const double _swellBy = 0.12, _stretchW = 0.2, _stretchH = 0.12;
const _tailSpring = SpringSpec(17, 0.8);
const double _neckSlope = 0.2, _neckPinch = 0.74;

/// The track's membrane: a bell this share of the track's height tall, this many thumb radii wide.
const double _bulge = 0.043, _bulgeReach = 1.35, _bulgeSpeed = 0.8;
const _membrane = SpringSpec(24, 0.32);
const double _rubberTrack = 0.78, _overflow = 16, _wallGive = 0.75;
const double _squashRate = 1.15, _squash = 0.2, _squashTall = 0.6;
const double _fillBulge = 0.8, _fillShown = 6;
const double _holdSeconds = 0.9;
const _hintEvery = Duration(milliseconds: 4200);
const _shimmer = (seconds: 2.0, spread: 2.0, reach: 0.75);
const double _spinAt = 0.6;
const _spinSpring = SpringSpec(18, 1);
const _dissolveSpring = SpringSpec(40, 1);
const _morphSpring = SpringSpec(20, 1);
const _swapSpring = SpringSpec(30, 1);
const double _swapScale = 0.25, _swapBlur = 4;
const double _reform = 0.75, _reopen = 0.09;
const double _pop = 0.12, _popKickX = 29, _popKickY = 18.7;
const double _drawn = 0.99;
const _drawSpring = SpringSpec(13.4, 1);
const _homeSpring = SpringSpec(22, 0.75);

/// The thumb's mark is one stroke of three points: a chevron at 0, a check at 1.
const _chevron = [9.5, 5.5, 16.0, 12.0, 9.5, 18.5];
const _check = [4.5, 12.75, 10.5, 18.75, 19.5, 5.25];

enum _Input { none, drag, hold, keys }

/// Sent up the tree by a [GlassSlideToConfirm] as its thumb moves and as it is taken and let go:
/// how far along the track the thumb is (0 to 1; the slider's value) and whether a finger or a
/// key holds it. [GlassSweepPull] leans the page in with it.
class GlassSlideNotification extends Notification {
  const GlassSlideNotification({required this.along, required this.held});
  final double along;
  final bool held;
}

class _GlassSlideToConfirmState extends State<GlassSlideToConfirm> with TickerProviderStateMixin {
  var _state = GlassSlideState.idle;
  bool _failed = false;
  bool _alive = true;
  String _lastStatus = '';
  Timer? _reset, _nudge;

  // Geometry (logical px): track width and height, thumb diameter and inset, the thumb's travel.
  double _w = 0;
  double get _h => widget.size.height;
  double get _d => widget.size.thumb;
  double get _pad => (_h - _d) / 2;
  double get _travel => math.max(1, _w - _h);

  // The gesture. `locked`: the thumb's home is the end (the action is running or done).
  var _input = _Input.none;
  bool _locked = false, _arrived = false, _reopening = false, _homing = false;
  double _dragGoal = 0, _grab = 0, _hold = 0, _keyValue = 0;
  int? _finger;
  final _trail = <({double x, double t})>[];
  bool _nudged = false;
  bool _greeted = false;

  final _x = Spring(), _tail = Spring(), _swell = Spring(), _press = Spring(), _collapse = Spring();
  final _spin = Spring(), _dissolve = Spring(), _morph = Spring(), _swap = Spring();
  final _popX = Spring(), _popY = Spring();
  final _flash = GlassFlash();
  final _shine = Spring();
  Offset _shineAt = Offset.zero;
  double _ink = 0; // 0: the icon in its own colour; 1: in the fill's text colour (the lens is clear)
  bool _traveling = false;
  double _pointerMix = 0;

  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  final _frame = ValueNotifier(0);
  late final AnimationController _band = AnimationController(vsync: this, duration: Duration(milliseconds: (_shimmer.seconds * 1000).round()));
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  bool _focusRing = false;
  GlassScopeData? _scope;

  bool get _disabled => widget.onConfirm == null;
  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  bool get _drawnGlass => !GlassScope.plainOf(context) && (GlassProgram.program != null || glassAssumeDrawn);
  bool get _lensOn => _drawnGlass && !_reduced;
  bool get _shimmers => widget.shimmer && !_failed && !_disabled;

  @override
  void initState() {
    super.initState();
    if (GlassProgram.program == null) {
      GlassProgram.load().then((_) {
        if (mounted) setState(() {});
      });
    }
    _nudge = Timer.periodic(_hintEvery, (_) {
      if (_nudged || !widget.hint || !_usable || _input != _Input.none || !mounted || _reduced) return;
      _x.v = 8 * _d;
      _wake();
    });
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
    _syncShimmer();
  }

  @override
  void dispose() {
    _alive = false;
    _scope?.pointer.removeListener(_wake);
    _reset?.cancel();
    _nudge?.cancel();
    _ticker.dispose();
    _band.dispose();
    _frame.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  void _wake() {
    if (!mounted) return;
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  bool get _usable => !_locked && !_disabled && _state == GlassSlideState.idle;

  Future<void> _run() async {
    GlassHaptic.confirm.play(context);
    setState(() {
      _failed = false;
      _state = GlassSlideState.pending;
    });
    _wake();
    try {
      await Future.sync(widget.onConfirm!);
      if (_alive) {
        setState(() => _state = GlassSlideState.success);
        _wake();
        final after = widget.resetAfter;
        if (after != null && after > Duration.zero) {
          _reset?.cancel();
          _reset = Timer(after, () {
            if (_alive && _state == GlassSlideState.success) _toIdle(false);
          });
        }
      }
    } catch (error, stack) {
      if (_alive) _toIdle(true);
      widget.onConfirmError?.call(error, stack);
    }
  }

  void _toIdle(bool failed) {
    setState(() {
      _state = GlassSlideState.idle;
      _failed = failed;
    });
    // The track opens first; the thumb waits at the end and then goes home.
    if (_locked) {
      _arrived = false;
      _reopening = true;
      _input = _Input.none;
    }
    _syncShimmer();
    _wake();
  }

  void _commit() {
    _locked = true;
    _input = _Input.none;
  }

  void _syncShimmer() {
    final on = _shimmers && !_reduced && _fade > 0.01;
    if (on && !_band.isAnimating) {
      _band.repeat();
    } else if (!on && _band.isAnimating) {
      _band.stop();
    }
  }

  double get _fade {
    final p = clamp01(_x.x / _travel);
    return (1 - 0.7 * p) * (1 - smooth(0, 1 / 3, clamp01(_collapse.x)));
  }

  void _tick(Duration now) {
    final dt = GlassStats.frameDt(_last, now);
    _last = now;
    var moving = _step(dt, _reduced);
    moving |= _flash.step(dt);
    moving |= _shine.step(
      _finger != null ? PressLight.press : 0,
      _finger != null
          ? SpringSpec(2 * math.pi / PressLight.rise, clamp01(1 - PressLight.riseBounce, 0.05, 1))
          : SpringSpec(2 * math.pi / PressLight.fade, 1),
      dt,
    );
    // The icon takes the fill's text colour over 150 ms while the lens is clear.
    final inkGoal = _traveling ? 1.0 : 0.0;
    if (_ink != inkGoal) {
      _ink = inkGoal > _ink ? math.min(inkGoal, _ink + dt / 0.15) : math.max(inkGoal, _ink - dt / 0.15);
      moving = true;
    }
    final pointerTarget = _scope?.pointer.value != null ? 1.0 : 0.0;
    _pointerMix += (pointerTarget - _pointerMix) * math.min(1, dt * 6);
    if ((_pointerMix - pointerTarget).abs() < 0.002) _pointerMix = pointerTarget;
    moving |= _pointerMix != pointerTarget;
    _syncShimmer();
    _frame.value++;
    _tell();
    if (!moving) _ticker.stop();
  }

  double _toldAlong = 0;
  bool _toldHeld = false;

  /// Tells the tree where the thumb is, when that has changed ([GlassSlideNotification]).
  void _tell() {
    final along = clamp01(_x.x / _travel);
    final held = _input != _Input.none;
    if (along == _toldAlong && held == _toldHeld) return;
    _toldAlong = along;
    _toldHeld = held;
    GlassSlideNotification(along: along, held: held).dispatch(context);
  }

  /// One step of every spring (glass-slide-to-confirm.tsx `tick`).
  bool _step(double dt, bool still) {
    final d = _d, travel = _travel, pad = _pad;
    var goal = _locked ? travel : 0.0;
    switch (_input) {
      case _Input.drag:
        // The finger may pass the start: the thumb follows it there ever less. It never passes
        // the end, which confirms as it is reached.
        goal = _dragGoal < 0 ? (pad * _dragGoal) / (d / 2 - _dragGoal) : math.min(_dragGoal, travel);
      case _Input.keys:
        goal = _keyValue * travel;
      case _Input.hold:
        _hold = still ? 1 : math.min(1, _hold + dt / _holdSeconds);
        goal = _hold * travel;
        if (_hold >= 1) _commit();
      case _Input.none:
        break;
    }
    var moving = false;
    final lensOn = _lensOn;
    if (still) {
      _x.snap(goal);
      _tail.snap(goal);
      _swell.snap(0);
      _press.snap(0);
      _traveling = false;
    } else {
      final following = _input == _Input.drag || _input == _Input.hold;
      if (_input != _Input.none) _homing = false;
      final a = _x.step(goal, following ? Springs.drag : (_homing ? _homeSpring : Springs.slide), dt);
      if (!a) _homing = false;
      // The lens stays clear until it is within 6 % of the thumb's width from its target.
      final open = lensOn && (following || (_x.x - goal).abs() > d * 0.06);
      final b = lensOn && _press.step(open ? 1 : 0, Springs.press, dt);
      if (lensOn) {
        // On a bare track a thumb that has landed keeps the clear glass's colour until the lens
        // is half frosted over: the icon then never sits dark on dark glass.
        final landing = _locked && _input == _Input.none && !widget.fill && _press.x > 0.5;
        _traveling = open || landing;
      } else {
        _traveling = false;
      }
      final c = _tail.step(_x.x, _tailSpring, dt);
      final e = _swell.step(following ? 1 : 0, _membrane, dt);
      moving = a || b || c || e;
    }
    // The thumb reached the end: the action starts and the track draws into the thumb.
    if (_locked && !_arrived && !_reopening && (_x.x - travel).abs() <= d * 0.06) {
      _arrived = true;
      _nudged = true;
      scheduleMicrotask(_run);
    }
    final target = _arrived ? 1.0 : 0.0;
    var closing = false;
    if (still) {
      _collapse.snap(target);
    } else {
      closing = _collapse.step(target, _drawSpring, dt);
    }
    var freed = false;
    if (_reopening && _collapse.x <= _reopen) {
      _reopening = _locked = false;
      freed = _homing = true;
    }
    // A success shows once the track has drawn in around the thumb, however soon it came.
    final confirmed = _state == GlassSlideState.success && _input == _Input.none && _collapse.x > _drawn;
    if (confirmed && !_greeted && !still) {
      _popX.v += _popKickX;
      _popY.v += _popKickY;
      // The thumb is lit as it swells, as a button is by a press.
      _flash.flash(Offset.zero, Size(d, d), halo: true);
    }
    _greeted = confirmed;
    final spinGoal = _state == GlassSlideState.pending && _collapse.x > _spinAt ? 1.0 : 0.0;
    final dissolveGoal = confirmed || (_state != GlassSlideState.success && _dissolve.x > 0.5 && _collapse.x > _reform) ? 1.0 : 0.0;
    final morphGoal = confirmed ? 1.0 : 0.0;
    var marking = false;
    if (still) {
      _spin.snap(spinGoal);
      _dissolve.snap(dissolveGoal);
      _swap.snap(dissolveGoal);
      _morph.snap(morphGoal);
      _popX.snap(0);
      _popY.snap(0);
    } else {
      final a = _spin.step(spinGoal, spinGoal > 0 ? _spinSpring : _dissolveSpring, dt);
      final b = _dissolve.step(dissolveGoal, _dissolveSpring, dt);
      final c = _morph.step(morphGoal, _morphSpring, dt);
      final e = _swap.step(dissolveGoal, widget.icon == null ? _dissolveSpring : _swapSpring, dt);
      final f = _popX.step(0, Springs.hoverX, dt);
      final g = _popY.step(0, Springs.hoverY, dt);
      marking = a || b || c || e || f || g;
    }
    return moving || closing || marking || freed || (_input == _Input.hold && !still);
  }

  // ---- input ----

  void _down(PointerDownEvent e) {
    if (e.buttons & kPrimaryButton == 0 || _input == _Input.drag || !_usable) return;
    final at = e.localPosition.dx;
    final left = _pad + _x.x;
    // Only the thumb starts a slide: a press elsewhere on the track does nothing.
    if (at < left - 10 || at > left + _d + 10) return;
    _nudged = true;
    _input = _Input.drag;
    _finger = e.pointer;
    _grab = at - _x.x;
    _dragGoal = _x.x;
    _trail
      ..clear()
      ..add((x: _x.x, t: e.timeStamp.inMicroseconds / 1000));
    _shineAt = Offset(at - (_pad + _x.x + _d / 2), e.localPosition.dy - _h / 2);
    _wake();
  }

  void _move(PointerMoveEvent e) {
    if (_input != _Input.drag || e.pointer != _finger) return;
    _dragGoal = e.localPosition.dx - _grab;
    final t = e.timeStamp.inMicroseconds / 1000;
    _trail.add((x: _dragGoal, t: t));
    while (_trail.length > 2 && t - _trail.first.t > _flick.window) {
      _trail.removeAt(0);
    }
    _shineAt = Offset(e.localPosition.dx - (_pad + _x.x + _d / 2), e.localPosition.dy - _h / 2);
    // The end confirms by itself, without waiting for the finger to lift.
    if (_dragGoal >= _travel) _commit();
    _wake();
  }

  void _up(PointerEvent e, {bool cancel = false}) {
    if (_input != _Input.drag || e.pointer != _finger) return;
    _finger = null;
    final way = clamp01(_dragGoal, 0, _travel) / _travel;
    final t = e.timeStamp.inMicroseconds / 1000;
    final first = _trail.isEmpty ? null : _trail.first;
    final speed = first != null && t - first.t > 0 && t - first.t <= _flick.window * 2 ? (_dragGoal - first.x) / (t - first.t) : 0.0;
    _trail.clear();
    if (!cancel && (way >= widget.threshold || (way >= _flick.from && speed >= _flick.speed))) {
      _commit();
    } else {
      _input = _Input.none;
    }
    _wake();
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    final k = e.logicalKey;
    final holds = k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter;
    if (e is KeyUpEvent) {
      if (_input == _Input.hold && holds) _letGo();
      return holds ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (!_usable) return KeyEventResult.ignored;
    final step = k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowUp
        ? 0.1
        : k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowDown
            ? -0.1
            : k == LogicalKeyboardKey.pageUp
                ? 0.25
                : k == LogicalKeyboardKey.pageDown
                    ? -0.25
                    : 0.0;
    if (step == 0 && !holds && k != LogicalKeyboardKey.home && k != LogicalKeyboardKey.end) return KeyEventResult.ignored;
    if (_input == _Input.drag || (holds && e is KeyRepeatEvent)) return KeyEventResult.handled;
    setState(() => _focusRing = true);
    _nudged = true;
    if (holds) {
      _input = _Input.hold;
      _hold = clamp01(_x.x / _travel);
    } else {
      _keyValue = k == LogicalKeyboardKey.home
          ? 0
          : k == LogicalKeyboardKey.end
              ? 1
              : clamp01((_input == _Input.keys ? _keyValue : 0) + step);
      _input = _Input.keys;
      if (_keyValue >= 0.999) {
        _commit();
      } else if (_keyValue <= 0.001) {
        _input = _Input.none;
      }
    }
    _wake();
    return KeyEventResult.handled;
  }

  void _letGo() {
    if (_input != _Input.hold && _input != _Input.keys) return;
    _input = _Input.none;
    _wake();
  }

  void _stepBy(double step) {
    if (!_usable) return;
    _nudged = true;
    _keyValue = clamp01((_input == _Input.keys ? _keyValue : clamp01(_x.x / _travel)) + step);
    _input = _Input.keys;
    if (_keyValue >= 0.999) {
      _commit();
    } else if (_keyValue <= 0.001) {
      _input = _Input.none;
    }
    _wake();
  }

  // ---- drawing ----

  @override
  Widget build(BuildContext context) {
    final surface = GlassScope.surfaceOf(context);
    final dark = ThemeData.estimateBrightnessForColor(surface) == Brightness.dark;
    final statusText = switch (_state) {
      GlassSlideState.pending => widget.pendingLabel ?? '',
      GlassSlideState.success => widget.successLabel ?? '',
      GlassSlideState.idle => '',
    };
    // The last status stays written while the track opens again, so it leaves with its edge.
    if (statusText.isNotEmpty) _lastStatus = statusText;
    final text = _failed ? (widget.errorLabel ?? widget.label) : widget.label;
    final base = DefaultTextStyle.of(context).style.merge(
          TextStyle(fontSize: widget.size.fontSize, fontWeight: FontWeight.w500, height: 1.5, letterSpacing: 0),
        ).merge(widget.textStyle);

    return LayoutBuilder(
      builder: (context, c) {
        _w = c.maxWidth.isFinite ? c.maxWidth : 288;
        if (_arrived && _input == _Input.none && !_reopening && _collapse.x >= 1) {
          _x.snap(_travel);
          _tail.snap(_travel);
        }
        final percent = (clamp01(_x.x / _travel) * 100).round();
        return Opacity(
          opacity: _disabled ? 0.4 : 1,
          child: Semantics(
            slider: true,
            label: widget.label,
            value: statusText.isNotEmpty ? statusText : (_failed ? (widget.errorLabel ?? '') : '$percent%'),
            enabled: !_disabled,
            increasedValue: _usable ? '${math.min(100, percent + 10)}%' : null,
            decreasedValue: _usable ? '${math.max(0, percent - 10)}%' : null,
            onIncrease: _usable ? () => _stepBy(0.1) : null,
            onDecrease: _usable ? () => _stepBy(-0.1) : null,
            liveRegion: _state != GlassSlideState.idle || _failed,
            child: Focus(
              focusNode: _focus,
              canRequestFocus: !_disabled,
              onKeyEvent: _key,
              onFocusChange: (f) {
                if (!f) {
                  _letGo();
                  if (_focusRing) setState(() => _focusRing = false);
                }
              },
              child: MouseRegion(
                cursor: _disabled
                    ? SystemMouseCursors.forbidden
                    : !_usable
                        ? MouseCursor.defer
                        : _input == _Input.drag
                            ? SystemMouseCursors.grabbing
                            : SystemMouseCursors.grab,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) {
                    if (_focusRing) setState(() => _focusRing = false);
                    if (!_disabled) _focus.requestFocus();
                    _down(e);
                  },
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: (e) => _up(e, cancel: true),
                  child: SizedBox(
                    width: _w,
                    height: _h,
                    child: ExcludeSemantics(
                      child: CustomPaint(
                        foregroundPainter: _focusRing ? _FocusRing() : null,
                        child: ValueListenableBuilder<int>(
                          valueListenable: _frame,
                          builder: (context, _, _) => _draw(context, base, text, dark, surface),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _draw(BuildContext context, TextStyle base, String text, bool dark, Color page) {
    final w = _w, h = _h, d = _d, pad = _pad, travel = _travel, r = d / 2;
    final p = clamp01(_x.x / travel);
    final c = clamp01(_collapse.x);
    final off = c * travel;
    final lensOn = _lensOn;
    // Landing against the start the thumb squashes into the wall; a finger only leans it in.
    final push = _input == _Input.drag ? 0.0 : math.max(0.0, -_x.x);
    final squash = math.min(_squash, (_squashRate * push) / d);
    final shown = math.max(_x.x, -(pad + r * squash));
    // The fill starts at the thumb's squashed edge, so its cap stays under the disc.
    final back = math.min(0.0, shown + r * squash);
    final tailAt = math.max(0.0, _tail.x - off - back);
    final headAt = math.max(0.0, shown - off - back);
    final gap = headAt - tailAt;
    final shift = 12 * p;
    final speed = clamp01(_x.v.abs() / (22 * d));
    final lead = math.min(_overflow, _wallGive * math.min(pad, math.max(0, -shown)));
    final stretch = math.min(_overflow, _rubberTrack * math.max(0, shown - travel));
    final stretchX = (1 + _stretchW * speed) * (1 - squash) * (1 + _pop * _popX.x);
    final stretchY = (1 - _stretchH * speed) * (1 + _squashTall * squash) * (1 + _pop * _popY.x);
    final fade = _fade;
    final amp = math.max(0.0, _swell.x) * _bulge * h * (1 + _bulgeSpeed * speed);
    final reach = (_bulgeReach * d) / 2;
    final trackWidth = w - off + lead + stretch;

    final u = clamp01(_dissolve.x), s = clamp01(_spin.x), k = clamp01(_morph.x), v = clamp01(_swap.x);
    final fillColor = widget.fillColor, ink = widget.fillForegroundColor;
    final markColor = Color.lerp(dark ? Colors.white : const Color(0xFF171717), widget.fill ? ink : (dark ? Colors.white : const Color(0xFF171717)), _ink)!;
    final out = math.max(tailAt, headAt) - 0.5;
    final show = widget.fill ? lerp(lensOn ? clamp01(_press.x) : 0, 1, clamp01(out / _fillShown)) : 0.0;

    final labelColor = _failed
        ? (dark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
        : (dark ? const Color(0xFFD4D4D4) : const Color(0xFF525252));
    final shimmering = _shimmers && !_reduced;
    final labelStyle = base.copyWith(color: shimmering ? (dark ? const Color(0xFF737373) : const Color(0xFFA3A3A3)) : labelColor);
    Widget plain(TextStyle style) => Text(text, style: style, maxLines: 1, softWrap: false, overflow: TextOverflow.clip);
    Widget label = plain(labelStyle);
    if (shimmering) {
      label = Stack(
        children: [
          label,
          AnimatedBuilder(
            animation: _band,
            builder: (context, child) => ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) {
                final mid = rect.width * (0.5 - _shimmer.reach + 2 * _shimmer.reach * _band.value);
                final half = _shimmer.spread * text.characters.length;
                return LinearGradient(
                  colors: const [Color(0x00000000), Color(0xFF000000), Color(0x00000000)],
                ).createShader(Rect.fromLTRB(mid - half, 0, mid + half, rect.height));
              },
              child: child,
            ),
            child: plain(base.copyWith(color: dark ? Colors.white : Colors.black)),
          ),
        ],
      );
    }

    // The status beside the ring, in the track's colour.
    final statusStyle = base.copyWith(color: dark ? Colors.white : const Color(0xFF171717));
    final status = GlassSwap(
      tempo: GlassTempo.app.value,
      turn: _lastStatus,
      child: Text(_lastStatus, style: statusStyle, maxLines: 1, softWrap: false),
    );

    final program = lensOn ? GlassProgram.program : null;
    final glass = program != null || (lensOn && glassAssumeDrawn);

    // The thumb's marks: the chevron (or the icon), the spinner and the check.
    Widget marks() {
      final iconSize = widget.size.iconSize;
      final markOpacity = (1 - s) * (1 - v);
      Widget mark;
      if (widget.icon == null) {
        mark = CustomPaint(size: Size.square(iconSize), painter: _MarkPainter(k, markColor, 2.25));
      } else {
        final leave = v > 0 && v < 1;
        mark = IconTheme.merge(data: IconThemeData(color: markColor, size: iconSize), child: SizedBox.square(dimension: iconSize, child: Center(child: widget.icon)));
        if (leave) {
          mark = Transform.scale(scale: lerp(1, _swapScale, v), child: ImageFiltered(imageFilter: _blur(_swapBlur * v), child: mark));
        }
      }
      Widget check = CustomPaint(size: Size.square(iconSize), painter: _MarkPainter(widget.icon == null ? k : 1, ink, widget.icon == null ? 2.25 : 2.5));
      if (widget.icon != null && v > 0 && v < 1) {
        check = Transform.scale(scale: lerp(_swapScale, 1, v), child: ImageFiltered(imageFilter: _blur(_swapBlur * (1 - v)), child: check));
      }
      return Stack(
        alignment: Alignment.center,
        children: [
          if (markOpacity > 0.001) Opacity(opacity: markOpacity, child: mark),
          if (s > 0.001) Opacity(opacity: s, child: _Spinner(size: iconSize, color: markColor, still: _reduced)),
          if ((1 - s) * v > 0.001) Opacity(opacity: (1 - s) * v, child: check),
        ],
      );
    }

    final bedColor = dark ? const Color(0x1AFFFFFF) : const Color(0x0F000000);
    final copyLeft = h - 4;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The track. Once confirmed its left edge retreats into the thumb, carrying the status.
        Positioned(
          left: off - lead,
          top: 0,
          width: trackWidth,
          height: h,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (u < 1)
                Positioned(
                  left: 0,
                  right: 0,
                  top: -8,
                  bottom: -8,
                  child: CustomPaint(
                    painter: _BedPainter(
                      color: bedColor.withValues(alpha: bedColor.a * (1 - u)),
                      width: trackWidth,
                      h: h,
                      amp: amp,
                      centre: pad + shown + d / 2 - off + lead,
                      reach: reach,
                    ),
                  ),
                ),
              if (!lensOn && u > 0)
                Positioned.fill(
                  child: Opacity(
                    opacity: math.sqrt(u),
                    child: DecoratedBox(decoration: BoxDecoration(color: fillColor, borderRadius: BorderRadius.circular(h / 2))),
                  ),
                ),
              if (_lastStatus.isNotEmpty && c > 0.5)
                Positioned(
                  right: trackWidth,
                  top: 0,
                  bottom: 0,
                  child: Opacity(
                    opacity: smooth(0.5, 1, c),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Align(alignment: Alignment.centerRight, widthFactor: 1, child: status),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // The instruction.
        if (fade > 0.001)
          Positioned(
            left: h,
            right: 0,
            top: 0,
            bottom: 0,
            child: Transform.translate(
              offset: Offset(shift, 0),
              child: Opacity(
                opacity: fade,
                child: ClipRect(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(child: label))),
              ),
            ),
          ),
        // The fill the thumb pulls behind it, with its own copy of the label.
        if (show > 0.01)
          Positioned(
            left: 4 + off + back,
            top: -4,
            width: math.max(tailAt, headAt) + d,
            height: d + 16,
            child: Opacity(
              opacity: show > 0.99 ? 1 : show,
              child: ClipPath(
                clipper: _FillClip(tailAt: tailAt, headAt: headAt, gap: gap, d: d, lift: amp * _fillBulge, reach: reach),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(child: ColoredBox(color: fillColor)),
                    if (fade > 0.001)
                      Positioned(
                        left: copyLeft + shift - off - back,
                        top: 4,
                        width: w - h,
                        height: h,
                        child: Opacity(
                          opacity: fade,
                          child: ClipRect(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Center(child: plain(base.copyWith(color: ink))),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        // The thumb: a lens of glass over all of it, or the flat disc where none draws.
        if (glass && program != null)
          _thumbLens(program, page, shown, stretchX, stretchY, u)
        else if (!glass)
          Positioned(
            left: pad + shown,
            top: pad,
            width: d,
            height: d,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.diagonal3Values(stretchX, stretchY, 1),
              child: Opacity(
                opacity: u > 0 ? 1 - u : 1,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Color(0x24000000), offset: Offset(0, 1), blurRadius: 2),
                      BoxShadow(color: Color(0x1F000000), offset: Offset(0, 3), blurRadius: 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Positioned(left: pad + shown, top: pad, width: d, height: d, child: IgnorePointer(child: marks())),
      ],
    );
  }

  static ImageFilter _blur(double sigma) => ImageFilter.blur(sigmaX: sigma / 2, sigmaY: sigma / 2, tileMode: TileMode.decal);

  /// The thumb's lens this frame (glass-slide-to-confirm.tsx `lens`), on a canvas around the track.
  Widget _thumbLens(FragmentProgram program, Color page, double shown, double stretchX, double stretchY, double u) {
    final d = _d, h = _h, w = _w, pad = _pad;
    final p = clamp01(_press.x, -0.12, 1.15);
    final pc = clamp01(_press.x);
    final frost = 1 - pc;
    // Room for the thumb's shadow, and for the light of a success past its edge.
    final spill = _state != GlassSlideState.idle ? 72.0 : 0.0;
    final padX = (d * 0.75 + 12).roundToDouble() + _overflow + spill;
    final padTop = (d * 0.3 + 6).roundToDouble() + spill;
    final padBottom = (d * 1.1 + 8).roundToDouble() + spill;
    final cx = pad + shown + d / 2;
    final hx = (d / 2) * (1 + _swellBy * p) * stretchX;
    final hy = (d / 2) * (1 + _swellBy * p) * stretchY;
    final surface = rgbOf(page);
    final pageL = luminanceOf(surface);
    final shine = clamp01(_shine.x);
    final lens = GlassLens(
      width: w + 2 * padX,
      height: h + padTop + padBottom,
      unit: d / _optionUnits,
      cx: padX + cx,
      cy: padTop + h / 2,
      hx: hx,
      hy: hy,
      radius: 999,
      bevel: lerp(_optionUnits * 0.42, 62 * _optics, pc),
      shadow: 0.12 * lerp(0.55, 1, pc),
      shadowSoftness: 34 * _optics * lerp(0.6, 1, pc),
      shadowOffset: 22 * _optics * lerp(0.5, 1, pc),
      strength: 1,
      color: mixRgb((r: 1.0, g: 1.0, b: 1.0), rgbOf(widget.fillColor), u),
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
      mirrorHeight: widget.mirror ? d : null,
      lightAim: _aim(cx),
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
    return Positioned(
      left: -padX,
      top: -padTop,
      width: lens.width,
      height: lens.height,
      child: IgnorePointer(child: GlassCanvas(program: program, lens: lens)),
    );
  }

  /// The way the cursor light comes from: the angle the pointer lies at from the thumb, in
  /// half-degree steps.
  double _aim(double cx) {
    final pointer = _scope?.pointer.value;
    final box = context.findRenderObject() as RenderBox?;
    if (pointer == null || box == null || !box.attached) return -math.pi / 2;
    final dd = pointer - box.localToGlobal(Offset(cx, _h / 2));
    if (dd.distance <= 0.5) return -math.pi / 2;
    return (math.atan2(dd.dy, dd.dx) * (360 / math.pi)).roundToDouble() * math.pi / 360;
  }
}

/// The track's bed, 8 px taller than the track on both sides to leave its swell room: a pill
/// whose long edges rise in a bell around the thumb.
class _BedPainter extends CustomPainter {
  _BedPainter({required this.color, required this.width, required this.h, required this.amp, required this.centre, required this.reach});
  final Color color;
  final double width, h, amp, centre, reach;

  @override
  void paint(Canvas canvas, Size size) {
    const margin = 8.0;
    final paint = Paint()..color = color;
    final big = h / 2;
    if (amp <= 0.02 || width - h <= 1) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, margin, width, h), Radius.circular(big)), paint);
      return;
    }
    double rise(double at) => amp * math.exp(-math.pow((at - centre) / reach, 2));
    final steps = math.max(2, ((width - h) / 6).round());
    final path = Path()..moveTo(big, margin - rise(big));
    for (var i = 0; i <= steps; i++) {
      final at = big + ((width - h) * i) / steps;
      path.lineTo(at, margin - rise(at));
    }
    final end = rise(width - big);
    path.arcToPoint(Offset(width - big, margin + h + end), radius: Radius.elliptical(big, big + end));
    for (var i = steps; i >= 0; i--) {
      final at = big + ((width - h) * i) / steps;
      path.lineTo(at, margin + h + rise(at));
    }
    final start = rise(big);
    path.arcToPoint(Offset(big, margin - start), radius: Radius.elliptical(big, big + start));
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_BedPainter old) =>
      old.color != color || old.width != width || old.h != h || old.amp != amp || old.centre != centre || old.reach != reach;
}

/// The fill's outline: the tail's pill and the thumb's disc, joined by a bridge that thins as
/// they pull apart; its long edges rise with the track's bell, a little less. In the fill's box,
/// which is 8 px taller than the thumb on both sides.
class _FillClip extends CustomClipper<Path> {
  _FillClip({required this.tailAt, required this.headAt, required this.gap, required this.d, required this.lift, required this.reach});
  final double tailAt, headAt, gap, d, lift, reach;

  @override
  Path getClip(Size size) {
    const rim = 8.0;
    final r = d / 2;
    if (gap <= 0.5 && lift <= 0.02) {
      return Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, rim, size.width, d), Radius.circular(r)));
    }
    final a = tailAt + r;
    final b = headAt + r;
    double rise(double at) => lift * math.exp(-math.pow((at - b) / reach, 2));
    final steps = math.max(1, ((a - r) / 6).round());
    final path = Path()..moveTo(r, rim - rise(r));
    for (var i = 0; i <= steps; i++) {
      final at = r + ((a - r) * i) / steps;
      path.lineTo(at, rim - rise(at));
    }
    var end = a;
    if (gap > 0.5) {
      final waist = math.min(_neckSlope * gap, _neckPinch * r);
      final mid = a + gap / 2;
      path.cubicTo(mid, rim + waist, mid, rim + waist, b, rim - rise(b));
      end = b;
    }
    final last = rise(end);
    path.arcToPoint(Offset(end, rim + d + last), radius: Radius.elliptical(r, r + last));
    if (gap > 0.5) {
      final waist = math.min(_neckSlope * gap, _neckPinch * r);
      final mid = a + gap / 2;
      path.cubicTo(mid, rim + d - waist, mid, rim + d - waist, a, rim + d + rise(a));
    }
    for (var i = steps; i >= 0; i--) {
      final at = r + ((a - r) * i) / steps;
      path.lineTo(at, rim + d + rise(at));
    }
    final first = rise(r);
    path.arcToPoint(Offset(r, rim - first), radius: Radius.elliptical(r, r + first));
    path.close();
    return path;
  }

  @override
  bool shouldReclip(_FillClip old) =>
      old.tailAt != tailAt || old.headAt != headAt || old.gap != gap || old.d != d || old.lift != lift || old.reach != reach;
}

/// The thumb's mark: a chevron at 0 that bends into a check at 1 (a 24-unit box, round ends).
class _MarkPainter extends CustomPainter {
  _MarkPainter(this.k, this.color, this.stroke);
  final double k, stroke;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = [for (var i = 0; i < 6; i++) lerp(_chevron[i], _check[i], k)];
    canvas.drawPath(
      Path()
        ..moveTo(p[0], p[1])
        ..lineTo(p[2], p[3])
        ..lineTo(p[4], p[5]),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.k != k || old.color != color || old.stroke != stroke;
}

/// The spinner: an arc of 288° that turns once in 0.8 s (breathes under reduced motion).
class _Spinner extends StatefulWidget {
  const _Spinner({required this.size, required this.color, required this.still});
  final double size;
  final Color color;
  final bool still;

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: Duration(milliseconds: widget.still ? 1600 : 800))..repeat();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _t,
        builder: (context, _) {
          final t = _t.value;
          final breathe = widget.still ? 1 - 0.65 * Curves.easeInOut.transform(t < 0.5 ? t * 2 : 2 - t * 2) : 1.0;
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _SpinnerPainter(widget.still ? 0 : t, widget.color.withValues(alpha: widget.color.a * breathe)),
          );
        },
      );
}

class _SpinnerPainter extends CustomPainter {
  _SpinnerPainter(this.turn, this.color);
  final double turn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.translate(12, 12);
    canvas.rotate(turn * 2 * math.pi);
    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: 9),
      0,
      288 * math.pi / 180,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SpinnerPainter old) => old.turn != turn || old.color != color;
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
