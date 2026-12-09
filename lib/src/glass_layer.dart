import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kPressTimeout, kPrimaryButton, kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'engine/constants.dart';
import 'engine/flash.dart';
import 'engine/glass_lens.dart';
import 'engine/glass_neighbours.dart';
import 'engine/glass_program.dart';
import 'engine/outer_shadow.dart';
import 'engine/pull.dart';
import 'engine/render_glass.dart';
import 'engine/spring.dart';
import 'engine/corners.dart';
import 'engine/plain_glass.dart';
import 'glass_backdrop_group.dart';
import 'glass_optics.dart';
import 'glass_painted.dart';
import 'glass_scope.dart';
import 'glass_theme.dart';

/// Clear glass bends what lies behind it; tinted glass is painted in a colour of its own.
enum GlassMaterial { clear, tinted }

/// The glass's droplet (glass-layer.tsx `droplet`), for a [GlassLayer] with a [GlassDrop] in it.
enum GlassDroplet {
  /// No droplet: the glass is one body (default).
  none,

  /// The droplet stands apart from the body (it melts back in while the glass is pressed). With
  /// two to four [GlassDrop]s, they bud off the body's end as a chain, each to where its own
  /// widget is laid out.
  apart,

  /// The droplet has melted into the body.
  merged,
}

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
    this.busy = false,
    this.pressed = false,
    this.pulse,
    this.pulseHold,
    this.restHeight,
    this.optics = const GlassOptics(),
    this.fallback,
    this.droplet = GlassDroplet.none,
    this.pull = true,
    this.choices = true,
  });

  /// Lights the glass layer around [context] once, at its centre, with no press behind it: for
  /// glass that has landed by itself (an item that has opened). A button takes the light of a
  /// press, a surface the soft light of a choice; [press] gives a surface a button's light,
  /// spilling past its edge (a thumb that has ended a slide). Nothing where there is no glass.
  static void light(BuildContext context, {bool press = false}) {
    context.findAncestorStateOfType<_GlassLayerState>()?._lightUp(press: press);
  }

  /// Tests have no shader: set this to have glass move as if it were drawn (its plain look shows).
  @visibleForTesting
  static bool get debugAssumeDrawn => glassAssumeDrawn;
  @visibleForTesting
  static set debugAssumeDrawn(bool value) => glassAssumeDrawn = value;

  /// The press's light on the glass layer around [context] this frame (null: none), for tests.
  /// The optics and frost the glass around [context] was last drawn with, the theme's under its
  /// own; null outside any glass.
  @visibleForTesting
  static ({GlassOptics optics, double blur})? debugLookOf(BuildContext context) {
    final state = context.findAncestorStateOfType<_GlassLayerState>();
    return state == null ? null : (optics: state._optics, blur: state._blur);
  }

  @visibleForTesting
  static GlassGlow? debugGlowOf(BuildContext context) {
    final state = context.findAncestorStateOfType<_GlassLayerState>();
    if (state == null) return null;
    return state._glowNow(state.widget.swell ? math.max(0.5, state._scale.x) : 1.0);
  }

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

  /// A control at work (glass-layer.tsx `aria-disabled`): the glass takes no new hover or press,
  /// but a hover already on it stays, and it still nods and pulses.
  final bool busy;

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

  /// The [GlassDrop] in [child] as a gooey droplet: apart from the body, or melted into it.
  /// Changing it animates the split or the merge, and the glass swells once as it does.
  final GlassDroplet droplet;

  /// Hold the glass and drag: it follows the pointer a little way through a rubber band (small
  /// glass from where it was pressed, larger glass once the pointer is past its edge), stretches
  /// along the pull and thins across it, and swings back like gel when let go (PULL). The
  /// innermost glass under the press is pulled, content and all. `false` keeps it in its place;
  /// glass that does not [swell] is never pulled.
  final bool pull;

  /// A surface (glass that does not [swell]): a [GlassChoice] pressed in it lights it softly
  /// around itself. `false`: it brings that light itself, or wants none.
  final bool choices;

  /// What shows where the glass cannot be drawn (no Impeller), and until it first is.
  /// Left out: a plain frosted or filled shape, as the original's CSS look.
  final Widget? fallback;

  @override
  State<GlassLayer> createState() => _GlassLayerState();
}

/// Build with --dart-define=GLASS_SHADER_FROST=true to frost in the shader, as the original
/// does, in place of a blur pass of its own: for comparing the two.
const bool _shaderFrost = bool.fromEnvironment('GLASS_SHADER_FROST');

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
  final _flashing = GlassFlash();
  final _shine = Spring();
  double _pointerMix = 0;
  Offset? _lastPointer;

  bool _hovered = false;
  bool _pointerDown = false;

  // A finger down on glass in a scrolling page: not a press yet, for it may be the start of a
  // scroll (as iOS delays touches in a scroll view). It becomes one if it holds still for
  // kPressTimeout, or lifts within kTouchSlop of where it landed (a tap: lit as it lifts); moved
  // further first, it is a scroll and lights nothing.
  PointerDownEvent? _pending;
  Timer? _pendingTimer;

  // Where a finger held long enough to press, in a scrolling page, landed: past kTouchSlop from
  // there it turns into a scroll after all, and the press lets go.
  Offset? _scrollPressAt;

  // A tap lit as the finger lifts is held pressed this long (s), so it swells and lights as a
  // press does before it lets go.
  double _tapHold = 0;
  static const _tapHoldFor = 0.12;
  Size _size = Size.zero;

  // The light of a press (GLOW, `_flashing`). What holds it: the pointer that pressed
  // (`_flashBy`) or a key on a choice.
  int? _flashBy;
  bool _flashKey = false;

  /// Where the press landed, from the centre: the white of a press (LIGHT) is laid there.
  Offset _shineAt = Offset.zero;

  /// A press already lit by the glass innermost under it.
  static final _lit = Expando<bool>('GlassLayer.flash');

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

  // The droplet (glass-layer.tsx `drop`): how far out it is; how much it is on its way in, eased
  // (its bridge is held flat then). A row of droplets (more than one GlassDrop): where each rests
  // from the centre, its radius and widget; how far the body pulls back for them; a spring each,
  // and the seconds since they were let out (BUD).
  final _drop = Spring();
  double _closing = 1;
  final List<_GlassDropState> _drops = [];
  List<({double x, double y, double r, _GlassDropState drop})> _buds = const [];
  double _budPull = 0;
  double _budClock = 0;
  final List<Spring> _budSprings = [];

  // A nod (a hover's swell alone, the droplet splitting off or melting in): seconds of it left,
  // and one asked for while the droplet is still on its way in (it plays once the two are one).
  double _nod = 0;
  bool _nodDue = false;

  // A pull (PULL): how far the glass has come after the pointer that holds it, each way; that
  // pointer; how fast the glass's own place moves while held (px/s, smoothed); and the stretch
  // and offset it has this frame.
  final _pull = GlassPull();
  Offset get _pulled => _pull.offset;
  double get _px => _pull.sx;
  double get _py => _pull.sy;

  /// A press already taken by the glass innermost under it: the glass around it lets it be.
  static final _claimed = Expando<bool>('GlassLayer.pull');

  bool get _pulls => Pull.on && widget.pull && widget.swell && widget.enabled && !widget.busy;

  bool get _hasDroplet => widget.droplet != GlassDroplet.none && _drops.isNotEmpty;

  void _addDrop(_GlassDropState d) {
    _drops.add(d);
    _wake();
  }

  void _removeDrop(_GlassDropState d) {
    _drops.remove(d);
    _wake();
  }

  void _playNod() {
    _nodDue = false;
    // Hovered, the hover swell is at rest already: its springs are pushed instead.
    if (_hovered) {
      _growX.v += _pulseKick.x;
      _growY.v += _pulseKick.y;
    } else {
      _nod = _pulse;
    }
  }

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
      _scope?.pointer.removeListener(_pointerWake);
      scope?.pointer.addListener(_pointerWake);
    }
    _scope = scope;
  }

  @override
  void didUpdateWidget(GlassLayer old) {
    super.didUpdateWidget(old);
    if (old.pressed != widget.pressed) {
      if (widget.pressed && widget.swell) {
        _flash(null);
        _shineAt = Offset.zero;
      }
      _wake();
    }
    if (!identical(old.pulse, widget.pulse) && old.pulse != widget.pulse) _playPulse();
    if (old.droplet != widget.droplet) {
      // The droplet splitting off or melting in: the glass swells once, as under a hover. Melting
      // in, it swells once the droplet is in: pushed while it is still out, its end would stick out.
      if (old.droplet != GlassDroplet.none && widget.droplet != GlassDroplet.none && widget.swell && widget.enabled) {
        if (_hasDroplet && widget.droplet == GlassDroplet.merged && _drop.x >= Droplet.nodAt) {
          _nodDue = true;
        } else {
          _playNod();
        }
      }
      _wake();
    }
    if (old.enabled && !widget.enabled) {
      _pointerDown = false;
      _wake();
    }
  }

  @override
  void dispose() {
    _pendingTimer?.cancel();
    _scope?.pointer.removeListener(_pointerWake);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// The glass is drawn: its shader has loaded and it is not drawn plainly. Glass that is not
  /// (the original's CSS look) holds still: it does not swell, move or light up.
  bool _drawn = false;

  /// Reduced motion, or glass not drawn: every spring rests at its target.
  bool get _still => _reduceMotion || !_drawn;
  bool get _held => _pointerDown || widget.pressed || _tapHold > 0;

  void _wake() {
    if (!mounted) return;
    _fresh = true;
    _start();
  }

  /// The pointer moved somewhere on the page: the glass looks again, but redraws only if its
  /// cursor light turned (see [_tick]).
  void _pointerWake() {
    if (mounted) _start();
  }

  void _start() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  // Whether the next frame must be drawn whatever moved (something other than the pointer woke
  // the glass), and whether the last one moved (its springs land on their targets a frame later).
  bool _fresh = true;
  bool _wasMoving = false;

  /// The cursor light's angle as last drawn (-π/2 without one), and whether this glass has one.
  double _drawnAim = -math.pi / 2;
  bool _drawnLit = false;

  /// The angle [pointer] lies at from the glass's centre, in half-degree steps: all the cursor
  /// light reads of it. Straight up without a pointer, or with one on the centre.
  double _aimAt(Offset? pointer) => glassLightAim(pointer, context.findRenderObject());

  /// Where the glass rests on screen (its centre, without the pull: that is drawn inside).
  Offset? _restCentre() => glassOnScreen(context.findRenderObject());

  /// A pointer pressed on the glass: it holds it, lights it and is followed by it.
  void _pressDown(PointerDownEvent e) {
    if (!widget.enabled || widget.busy) return;
    _pending = null;
    _pendingTimer?.cancel();
    _pendingTimer = null;
    _pointerDown = true;
    _shineAt = _fromCentre(e.localPosition);
    _pressLight(e);
    _claim(e);
    _wake();
  }

  void _dropPending() {
    _pending = null;
    _pendingTimer?.cancel();
    _pendingTimer = null;
  }

  /// A press holds the innermost glass under it that can be pulled, and it is followed wherever
  /// the pointer goes until it lets go (the press is delivered to the innermost glass first).
  void _claim(PointerDownEvent e) {
    if (!_pulls || _still || e.buttons & kPrimaryButton == 0) return;
    final press = e.original ?? e;
    if (_claimed[press] == true) return;
    _claimed[press] = true;
    if (_pull.pointer != null) return;
    final at = _restCentre();
    if (at == null) return;
    _pull.hold(e.pointer, e.position, at, math.max(_size.width, _size.height));
  }

  /// Advances the pull; true while it still moves (engine.ts `stepPull`).
  bool _stepPull(double dt, double w, double h) {
    if (_pull.pointer != null && !_pulls) _pull.release();
    return _pull.step(dt, w, h, _pull.pointer != null ? _restCentre() : null);
  }

  /// Where [at] (from the top-left) lies from the centre, kept inside the glass; the centre for null.
  Offset _fromCentre(Offset? at) {
    if (at == null) return Offset.zero;
    final c = _size.center(Offset.zero);
    return Offset(
      (at.dx - c.dx).clamp(-_size.width / 2, _size.width / 2),
      (at.dy - c.dy).clamp(-_size.height / 2, _size.height / 2),
    );
  }

  /// Lets light in where a press lands ([at], from the top-left), or at the centre (engine.ts
  /// `flash`). Presses that land before the last has faded add up. [choice]: the height of a
  /// choice pressed in this surface, whose soft light it is. [halo]: it spills past the edge.
  void _flash(Offset? at, {double? choice, bool halo = false}) {
    if (_size.isEmpty) return;
    _flashing.flash(_fromCentre(at), _size, choice: choice, halo: halo);
  }

  /// The press's light as the lens takes it this frame (engine.ts `flashOf`), or none. The canvas
  /// is scaled with the glass ([s]): the light is measured on the host, so it is divided by that.
  GlassGlow? _glowNow(double s) => _flashing.now(s);

  /// Lights the glass once at its centre, with no press behind it (glass-layer.tsx `lightGlass`):
  /// a button takes the light of a press, a surface the soft light of a choice; [press] gives a
  /// surface the button's light instead, spilling past its edge.
  void _lightUp({bool press = false}) {
    if (!widget.enabled || _still) return;
    if (widget.swell) {
      _flash(null);
    } else if (press) {
      _flash(null, halo: true);
    } else {
      _flash(null, choice: _size.height);
    }
    _wake();
  }

  /// A key chose [choice] in this surface: its light starts at the choice's middle, and holds
  /// while the key is down.
  void _keyChoice(RenderBox choice) {
    final box = context.findRenderObject();
    if (widget.swell || !widget.choices || !widget.enabled || _still || box is! RenderBox || !box.attached) return;
    final at = MatrixUtils.transformPoint(choice.getTransformTo(box), choice.size.center(Offset.zero));
    _flash(at, choice: choice.size.height);
    _flashKey = true;
    _wake();
  }

  void _keyUp() {
    if (!_flashKey) return;
    _flashKey = false;
    _wake();
  }

  /// A press lights the innermost glass under it that takes one: a button where it lands, or a
  /// surface around a choice pressed in it ([GlassChoice]).
  void _pressLight(PointerDownEvent e) {
    if (e.buttons & kPrimaryButton == 0 || _still) return;
    final press = e.original ?? e;
    if (_lit[press] == true) return;
    final chosen = GlassChoice._chosen[press];
    if (widget.swell) {
      _flash(e.localPosition);
    } else if (chosen != null && widget.choices && chosen.mounted) {
      final box = chosen.context.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      _flash(e.localPosition, choice: box.size.height);
    } else {
      return;
    }
    _lit[press] = true;
    _flashBy = e.pointer;
  }

  void _playPulse() {
    if (!widget.swell || !widget.enabled || _still) return;
    if (_hovered) {
      _growX.v += _pulseKick.x;
      _growY.v += _pulseKick.y;
    }
    _settle = math.max(0, widget.pulseHold ?? _pulse);
    _flash(null);
    _wake();
  }

  void _tick(Duration now) {
    final dt = GlassStats.frameDt(_last, now);
    _last = now;
    var moving = false;
    final w = _size.width, h = _size.height;
    final maxScale = 1 + 2 * Swell.maxGrowPx / math.max(w, 1);
    if (_tapHold > 0) {
      _tapHold = math.max(0, _tapHold - dt);
      if (_tapHold == 0 && _flashBy == -1) _flashBy = null;
      moving = true;
    }

    while (_budSprings.length < _buds.length) {
      _budSprings.add(Spring());
    }
    if (_still) {
      // Reduced motion freezes every spring at its target; glass not drawn holds still.
      _press.snap(0);
      _growX.snap(_hovered && widget.swell && _drawn ? 1 : 0);
      _growY.snap(_growX.x);
      _scale.snap(1);
      _flashing.snapOut();
      _settle = _bend = _nod = 0;
      _nodDue = false;
      _bendScale = const Offset(1, 1);
      final apart = _hasDroplet && widget.droplet == GlassDroplet.apart;
      _drop.snap(apart ? 1 : 0);
      for (final b in _budSprings) {
        b.snap(_drop.x);
      }
      _closing = _drop.x > 0 ? 0 : 1;
      moving |= _pull.reset();
    } else {
      moving |= _stepPull(dt, w, h);
      final greeting = _settle > 0;
      _settle = math.max(0, _settle - dt);
      final nodding = _nod > 0;
      _nod = math.max(0, _nod - dt);
      final hov = (_hovered && widget.enabled) || greeting || nodding ? 1.0 : 0.0;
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
      moving |= greeting || nodding || _nodDue || _bend > 0;

      // The droplet: apart unless pressed. A row: the body pulls back first, then the droplets
      // come out, one a moment after the other; going back in is one quick motion.
      final apart = widget.droplet == GlassDroplet.apart && !_held;
      final row = _buds.isNotEmpty;
      if (_hasDroplet) {
        moving |= _drop.step(
          apart ? 1 : 0,
          row ? (apart ? Springs.budBody : Springs.budIn) : (apart ? Springs.dropletOut : Springs.dropletIn),
          dt,
        );
      }
      _budClock = row && apart ? _budClock + dt : 0;
      for (var i = 0; i < _buds.length; i++) {
        final out = apart && _budClock >= Bud.wait + (i > 0 ? Bud.lead + (i - 1) * Bud.stagger : 0);
        moving |= _budSprings[i].step(out ? 1 : 0, out ? Springs.budOut : Springs.budIn, dt) || (apart && !out);
      }
      final closing = clamp01(_closing + (apart ? -1 : 1) * dt * 12);
      moving |= closing != _closing;
      _closing = closing;
      if (_nodDue && (apart || _drop.x < Droplet.nodAt)) _playNod();

      // The light of a press (GLOW): comes up, holds a moment, fades as it spreads.
      moving |= _flashing.step(dt, held: _flashBy != null || _flashKey || (widget.pressed && widget.swell));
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

    // Each droplet's widget rides with it: how far it is from its place, its size, how far out.
    for (var i = 0; i < _buds.length; i++) {
      final b = _buds[i];
      final d = math.min(i < _budSprings.length ? _budSprings[i].x : 0.0, 1 + Bud.overshoot);
      final size = lerp(Bud.seed, 1, smooth(0, math.min(1, Bud.grown + i * Bud.grownStep), d));
      final x = lerp(lerp(_buds[0].x, b.x, clamp01(Bud.from)), b.x, d);
      b.drop.ride.value = GlassDropRide(dx: x - b.x, size: size, out: clamp01(d));
    }

    if (_colorT < 1) {
      _colorT = _colorT + (1 - _colorT) * math.min(1, dt * 14);
      if (1 - _colorT <= 0.004) _colorT = 1;
      moving = true;
    }

    // Redrawing every glass on the page whenever the mouse moves is most of its cost on a
    // desktop; the pointer changes nothing but the light's angle, so glass whose angle is still
    // the same half-degree (most of it, away from the pointer) is left as drawn.
    final lightTurned = pointerMoved && _drawnLit && _aimAt(pointer) != _drawnAim;
    if (moving || _wasMoving || _fresh || lightTurned) _frame.value++;
    _fresh = false;
    _wasMoving = moving;
    if (!moving && !pointerMoved) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    final plain = GlassScope.plainOf(context);
    final program = plain ? null : GlassProgram.program;
    final drawn = !plain && (program != null || glassAssumeDrawn);
    if (_drawn != drawn) {
      _drawn = drawn;
      _wake();
    }
    final surface = rgbOf(GlassScope.surfaceOf(context));
    final clear = widget.material == GlassMaterial.clear;
    // The app's glass ([GlassTheme]) under this one's own.
    final theme = GlassTheme.of(context);
    final o = _optics = identical(theme.optics, GlassTheme.clear.optics) ? widget.optics : theme.optics.merge(widget.optics);
    _blur = clear ? math.max(widget.blur, theme.blur) : widget.blur;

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
      // What sits on the glass lies over it, so its glass cannot share the page's picture; it
      // shares one of its own instead, taken with this glass in it.
      child: GlassBackdropGroup(child: widget.child),
      builder: (context, child) {
        final s = widget.swell ? math.max(0.5, _scale.x) : 1.0;
        // A pull moves the glass and stretches it, content and all; the canvas undoes the stretch
        // and the glass draws it itself, so it stays a pill and bends what really lies behind it.
        return _GlassLayerScope(
          tone: tone,
          bend: _bendScale,
          layer: this,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.translationValues(_pulled.dx, _pulled.dy, 0)..scaleByDouble(s * _px, s * _py, 1, 1),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(1 / _px, 1 / _py, 1),
                      child: LayoutBuilder(
                        builder: (context, c) {
                          _measureDrops(context, c.maxWidth, c.maxHeight);
                          return program == null
                              ? widget.fallback ??
                                  _Fallback(
                                      material: widget.material,
                                      color: widget.color,
                                      border: widget.borderColor,
                                      radius: widget.borderRadius,
                                      smoothing: (identical(GlassTheme.of(context).optics, GlassTheme.clear.optics) ? widget.optics : GlassTheme.of(context).optics.merge(widget.optics)).cornerSmoothing ?? 0,
                                    )
                              : _canvas(program, c.biggest, surface, clear, darkGlass);
                        },
                      ),
                    ),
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
        if (widget.busy) return;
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
          if (!widget.enabled || widget.busy) return;
          if (e.kind != PointerDeviceKind.mouse && Scrollable.maybeOf(context) != null) {
            _pendingTimer?.cancel();
            _pending = e;
            _pendingTimer = Timer(kPressTimeout, () {
              final down = _pending;
              if (down != null && mounted) {
                _pressDown(down);
                _scrollPressAt = down.position;
              }
            });
            return;
          }
          _pressDown(e);
        },
        // A held pointer is heard wherever it goes, outside the glass too.
        onPointerMove: (e) {
          final down = _pending;
          if (down != null && down.pointer == e.pointer && (e.position - down.position).distance > kTouchSlop) _dropPending();
          final pressedAt = _scrollPressAt;
          if (pressedAt != null && _pointerDown && (e.position - pressedAt).distance > kTouchSlop) {
            _scrollPressAt = null;
            _pointerDown = false;
            _pull.release(e.pointer);
            if (_flashBy == e.pointer) _flashBy = null;
            _wake();
          }
          if (_pull.move(e.pointer, e.position)) _wake();
        },
        onPointerUp: (e) {
          final down = _pending;
          if (down != null && down.pointer == e.pointer) {
            // A tap: the press plays now, held a moment, then lets go.
            _dropPending();
            _pressDown(down);
            _pull.release(e.pointer);
            _pointerDown = false;
            _tapHold = _tapHoldFor;
            if (_flashBy == e.pointer) _flashBy = -1;
            _wake();
            return;
          }
          _scrollPressAt = null;
          _pointerDown = false;
          _pull.release(e.pointer);
          if (_flashBy == e.pointer) _flashBy = null;
          _wake();
        },
        onPointerCancel: (e) {
          if (_pending?.pointer == e.pointer) _dropPending();
          _scrollPressAt = null;
          _pointerDown = false;
          _pull.release(e.pointer);
          if (_flashBy == e.pointer) _flashBy = null;
          _wake();
        },
        child: _SizeReporter(onSize: (size) => _size = size, child: hosted),
      ),
    );
  }

  /// Where each droplet's widget is laid out, for a row (glass-layer.tsx `buds`): from the glass's
  /// centre, nearest first, four at most. Read as the canvas is laid out, after the child.
  void _measureDrops(BuildContext at, double w, double h) {
    final before = _buds;
    if (widget.droplet == GlassDroplet.none || _drops.length < 2) {
      _buds = const [];
      _budPull = 0;
    } else {
      RenderObject? stack = at.findRenderObject();
      while (stack != null && stack is! RenderStack) {
        stack = stack.parent;
      }
      final buds = <({double x, double y, double r, _GlassDropState drop})>[];
      for (final d in _drops) {
        final box = d.box;
        if (stack == null || box == null || !box.attached || !box.hasSize) continue;
        final c = MatrixUtils.transformPoint(box.getTransformTo(stack), box.size.center(Offset.zero));
        buds.add((x: c.dx - w / 2, y: c.dy - h / 2, r: box.size.width / 2, drop: d));
      }
      buds.sort((a, b) => a.x.compareTo(b.x));
      _buds = buds.length > 1 ? buds.take(4).toList() : const [];
      // The body ends as far before the first droplet as the droplets are from each other.
      _budPull = _buds.isEmpty
          ? 0
          : math.max(0.0, w / 2 - (_buds[0].x - _buds[0].r - math.max(0.0, _buds[1].x - _buds[1].r - _buds[0].x - _buds[0].r)));
    }
    // A row that came, went or moved: its springs and its widgets' places follow on the next frame.
    var changed = before.length != _buds.length;
    for (var i = 0; !changed && i < _buds.length; i++) {
      changed = before[i].x != _buds[i].x || before[i].y != _buds[i].y || before[i].r != _buds[i].r || !identical(before[i].drop, _buds[i].drop);
    }
    if (changed) _wake();
  }

  /// This glass's optics over the theme's, and its frost, as last built.
  GlassOptics _optics = const GlassOptics();
  double _blur = 0;

  Rgb get _shownColor => mixRgb(_colorFrom ?? _colorTo!, _colorTo!, _colorT);

  /// The glass on its canvas for a host [box] large (glass-layer.tsx `lens`), in the host's own
  /// units: the canvas sits under the same scale as the host, so the numbers are the original's.
  Widget _canvas(ui.FragmentProgram program, Size box, Rgb surface, bool clear, bool darkGlass) {
    final o = _optics;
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
    final row = _buds.isNotEmpty;
    final t = _hasDroplet ? _drop.x.clamp(0.0, row ? 1.2 : 1.06) : 0.0;
    final pull = row ? _budPull * t : h * (1 + Droplet.gap) * t;
    final hx = (w / 2 - pull / 2) * k + grow * _growX.x;
    // Swollen, the droplet's end sits a little off the body's. It joins it as the two become one,
    // or the end would jump when the droplet goes.
    final dropX = (w / 2 - h / 2) * k + grow * lerp(_growX.x - _growY.x, _growX.x * 0.5, smooth(0, 0.15, t));
    final reach = math.max((w / 2) * k + grow * _growX.x, !row && t > 0.001 ? dropX + hy : 0.0);
    // A row's droplets rest inside the glass; the canvas keeps room for the furthest one's swing.
    final swing = row ? ((_buds.last.x - (w / 2 - _budPull)) * Bud.overshoot).ceil() + 2 : 0;
    // A button keeps room for its side of a bridge to glass it melts into (COHESION).
    final melt = widget.swell ? (Cohesion.softness(h) / 4).ceil() + 3 : 0;
    final unit = sh / designHeight;
    // A pull's stretch, drawn by the glass (its canvas undoes the host's), and room for the
    // longest it can make it, taken once: a canvas that changed size on every frame of a pull
    // would be drawn from scratch each time.
    final px = _px, py = _py;
    final most = px == 1 && py == 1 ? 0.0 : (math.max(w, h) <= Pull.smallUntil ? Pull.smallStretchMax : Pull.stretchMax);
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
    final padX = [8, (reach * (1 + most) - w / 2 + 2).ceil(), melt, swing, beside, outward].reduce(math.max).toDouble();
    final padTop = [10, (hy * (1 + most) - h / 2 + 2).ceil(), melt, (beside / 3).ceil(), outward].reduce(math.max).toDouble();
    final padBottom = math.max(
      !cast ? padTop : (sh * math.max(0.8, below + 0.08) + 4).roundToDouble() + (beside > 0 ? 8 : 0),
      outward.toDouble(),
    );

    // The cursor light: the angle the pointer lies at from the glass, in half-degree steps.
    final aim = o.cursorLight ? _aimAt(_scope?.pointer.value) : -math.pi / 2;
    _drawnAim = aim;
    _drawnLit = o.cursorLight;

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

    final pageL = luminanceOf(surface);
    final bevel = lerp(designHeight * 0.42, 62, pc);
    final viewport = MediaQuery.sizeOf(context);
    final radial = clear && o.bendMode == GlassBendMode.radial ? 0.065 * math.max(0.0, o.refraction ?? 1) : 0.0;

    // The gooey bridge opens as the droplet leaves and closes once it has snapped. On its way in,
    // the droplet ends up inside the body's end, and a bridge that soft would swell that end past
    // the body: there it only fills the dip between the two.
    final bridge = h * 0.34 * py * smooth(0, 0.15, t) * (1 - smooth(0.8, 1, t));
    final dip = math.sqrt(hy * py * hy * py + (pull * k * px / 2) * (pull * k * px / 2)) - hy * py;
    // A row: the first droplet swells where it belongs, as the body's end passes it; the others
    // leave its far side, small, and grow on the way to their own places.
    final droplets = <({double x, double y, double r, double k})>[];
    for (var i = 0; i < _buds.length; i++) {
      final b = _buds[i];
      final d = math.min(i < _budSprings.length ? _budSprings[i].x : 0.0, 1 + Bud.overshoot);
      if (d <= 0.001) continue;
      final size = lerp(Bud.seed, 1, smooth(0, math.min(1, Bud.grown + i * Bud.grownStep), d));
      final x = lerp(lerp(_buds[0].x, b.x, clamp01(Bud.from)), b.x, d);
      final soft = sh * Bud.softness * smooth(0, 0.15, d) * (1 - smooth(0.8, 1, d));
      // On its way in a droplet is let go of sooner: its bridge would swell the body's end.
      droplets.add((x: x, y: b.y, r: b.r * size, k: soft * (1 - 0.6 * _closing)));
    }
    // A frost over the whole face is blurred in a pass of its own beneath the glass, kept to the
    // body, and the glass bends the blurred picture: the shader's frost reads the backdrop 128
    // times a pixel. A frost mixed with the sharp picture, one that grows towards the rim, or
    // glass with droplets (a body that is not one rounded box) keeps the shader's.
    final preBlur = clear &&
        _blur > 0 &&
        !_shaderFrost &&
        (o.frostMix ?? 1) >= 1 &&
        (o.frostEdge ?? 1) == 1 &&
        !_hasDroplet &&
        _buds.isEmpty;
    // Painted from a picture of the page (GlassPaintedBackground), the frost is the picture blurred:
    // no pass beneath.
    final painted = glassPictureOf(context) != null;
    final lens = GlassLens(
      width: w + 2 * padX,
      height: h + padTop + padBottom,
      unit: unit,
      cx: padX + w / 2,
      cy: padTop + h / 2,
      hx: hx * px,
      hy: hy * py,
      radius: radius,
      corners: corners,
      bodyX: -pull / 2 * k * px,
      droplets: droplets,
      droplet: !row && t > 0.001 ? (x: dropX * px, r: hy * py, k: lerp(bridge, math.min(bridge, 4 * dip), _closing)) : null,
      // Shading bands deeper than a square corner would meet in diagonal seams: the bevel stays
      // within the corner, and the bend keeps the depth it has on a pill.
      bevel: (corner == null ? bevel : math.min(bevel, radius / unit * 1.2)) * math.max(0.05, o.bevel ?? 1),
      band: corner == null || _hasDroplet ? null : bevel * 0.35 * math.max(0.05, o.bendDepth ?? 1),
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
        cornerSmoothing: o.cornerSmoothing ?? 0,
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
              blur: _blur,
              preBlurred: preBlur,
              blurMix: o.frostMix ?? 1,
              bezel: bezel,
            )
          : null,
      mirrorHeight: clear ? sh : null,
      lightAim: aim,
      lightMix: o.cursorLight ? _pointerMix : 0,
      glow: _glowNow(s),
      light: _shine.x > 0
          ? (
              x: _shineAt.dx / s,
              y: _shineAt.dy / s,
              r: clamp01(PressLight.size * 2 * math.max(hx, hy), PressLight.sizeMin, PressLight.sizeMax),
              amount: clamp01(_shine.x) * clamp01(lerp(PressLight.strengthDark, PressLight.strength, smooth(0.25, 0.6, pageL))),
            )
          : null,
    );
    final bw = hx * px, bh = hy * py;
    double fit(double r) => math.min(r, math.min(bw, bh));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (preBlur && !painted)
          Positioned.fromRect(
            rect: Rect.fromCenter(center: Offset(w / 2, h / 2), width: 2 * bw, height: 2 * bh),
            child: clipGlass(
              smoothing: o.cornerSmoothing ?? 0,
              radius: corners == null
                  ? BorderRadius.circular(fit(radius))
                  : BorderRadius.only(
                      topLeft: Radius.circular(fit(corners[0])),
                      topRight: Radius.circular(fit(corners[1])),
                      bottomRight: Radius.circular(fit(corners[2])),
                      bottomLeft: Radius.circular(fit(corners[3])),
                    ),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: _blur, sigmaY: _blur),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        Positioned(
          left: -padX,
          top: -padTop,
          width: w + 2 * padX,
          height: h + padTop + padBottom,
          // With a frost pass beneath, the glass must read the frosted picture, not the group's.
          child: GlassCanvas(program: program, lens: lens, cohesive: widget.swell, shareBackdrop: !preBlur, frost: preBlur ? _blur : 0),
        ),
      ],
    );
  }
}

/// A choice inside a surface: an option, a menu item, a row to pick. Pressed (or chosen with
/// Space or Enter while focus is inside it), the surface it sits on lights up softly around it
/// (GLOW `select`): a wide light that stays inside the glass. A button needs none of this: it
/// takes the light of a press itself.
class GlassChoice extends StatefulWidget {
  const GlassChoice({super.key, this.enabled = true, required this.child});

  /// `false`: a disabled choice lights nothing.
  final bool enabled;
  final Widget child;

  /// The choice a press landed on, for the surface below it (the press reaches it first).
  static final _chosen = Expando<_GlassChoiceState>('GlassChoice');

  @override
  State<GlassChoice> createState() => _GlassChoiceState();
}

class _GlassChoiceState extends State<GlassChoice> {
  _GlassLayerState? _keyed;

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final key = e.logicalKey;
    if (key != LogicalKeyboardKey.space && key != LogicalKeyboardKey.enter && key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (e is KeyDownEvent && widget.enabled) {
      // The surface it sits on: the nearest glass that does not swell.
      _GlassLayerState? surface;
      context.visitAncestorElements((el) {
        if (el is StatefulElement && el.state is _GlassLayerState && !(el.state as _GlassLayerState).widget.swell) {
          surface = el.state as _GlassLayerState;
          return false;
        }
        return true;
      });
      final box = context.findRenderObject();
      if (surface != null && box is RenderBox && box.hasSize) {
        _keyed = surface;
        surface!._keyChoice(box);
      }
    } else if (e is KeyUpEvent) {
      _keyed?._keyUp();
      _keyed = null;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _keyed?._keyUp();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (e) {
      if (widget.enabled) GlassChoice._chosen[e.original ?? e] = this;
    },
    child: Focus(canRequestFocus: false, skipTraversal: true, onKeyEvent: _onKey, child: widget.child),
  );
}

/// Tailwind 4's `shadow-sm` (0 1px 3px 0 and 0 1px 2px -1px, both black at 10%), painted as CSS
/// paints a box shadow: only outside the box, so a see-through box is not darkened by it.
/// Tailwind 4's `shadow-sm`: the plain look's shadow.
const List<ShadowLayer> _shadowSm = [
  (y: 1, blur: 3, spread: 0, color: Color(0x1A000000)),
  (y: 1, blur: 2, spread: -1, color: Color(0x1A000000)),
];

class _GlassLayerScope extends InheritedWidget {
  const _GlassLayerScope({required this.tone, required this.bend, required this.layer, required super.child});
  final GlassTone tone;
  final Offset bend;
  final _GlassLayerState layer;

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
/// The original's look where it cannot draw glass (glass-button.tsx `fallback`): clear glass is
/// white frost over a 12 px blur with a faint line and Tailwind's `shadow-sm`, lighter on a dark
/// page; tinted glass is its colour, with its line.
class _Fallback extends StatelessWidget {
  const _Fallback({required this.material, this.color, this.border, this.radius, this.smoothing = 0});
  final double smoothing;
  final GlassMaterial material;
  final Color? color;
  final Color? border;
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) {
    final r = radius ?? BorderRadius.circular(999);
    // Drawn plainly by choice (reduced transparency, high contrast): flat fills. Where the
    // shader cannot run: a truer look, blurred, lit at the rim and with a sheen.
    final rich = !GlassScope.plainOf(context);
    if (material == GlassMaterial.tinted && rich) {
      final fill = color ?? const Color(0xFF155DFC);
      return PlainGlass(radius: r, smoothing: smoothing, color: fill, dark: ThemeData.estimateBrightnessForColor(fill) == Brightness.dark, blur: fill.a < 1 ? 8 : 0);
    }
    if (material == GlassMaterial.tinted) {
      return DecoratedBox(
        decoration: glassFill(color: color ?? const Color(0xFF155DFC), radius: r, line: border != null && border!.a > 0 ? border : null, smoothing: smoothing),
      );
    }
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    if (rich) {
      return CustomPaint(
        painter: OuterShadow(r, Directionality.maybeOf(context) ?? TextDirection.ltr, _shadowSm),
        child: PlainGlass(radius: r, smoothing: smoothing, dark: dark, color: dark ? const Color(0x24FFFFFF) : const Color(0x80FFFFFF)),
      );
    }
    return CustomPaint(
      painter: OuterShadow(r, Directionality.maybeOf(context) ?? TextDirection.ltr, _shadowSm),
      child: clipGlass(
        radius: r,
        smoothing: smoothing,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: DecoratedBox(
            decoration: glassFill(
              color: dark ? Colors.white.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.6),
              radius: r,
              line: dark ? Colors.white.withValues(alpha: 0.15) : Colors.black.withValues(alpha: 0.1),
              smoothing: smoothing,
            ),
          ),
        ),
      ),
    );
  }
}

/// How a droplet's widget rides with its droplet in a row (glass-layer.tsx `--glass-drop-x`,
/// `--glass-drop-size`, `--glass-drop-out`): how far it is from its place (px), its size (× its
/// own) and how far out it is (0–1).
@immutable
class GlassDropRide {
  const GlassDropRide({this.dx = 0, this.size = 1, this.out = 1});
  final double dx, size, out;

  @override
  bool operator ==(Object other) => other is GlassDropRide && other.dx == dx && other.size == size && other.out == out;

  @override
  int get hashCode => Object.hash(dx, size, out);
}

/// Marks what sits on a droplet of the nearest [GlassLayer] (glass-layer.tsx `data-glass-drop`).
/// One is a single droplet at the glass's end; lay it out there yourself. Two to four bud off the
/// body's end as a chain, each to where it is laid out, nearest first; each then moves and scales
/// with its droplet as it comes out (or as [builder] says).
class GlassDrop extends StatefulWidget {
  const GlassDrop({super.key, required this.child, this.builder});

  final Widget child;

  /// Shows [child] as its droplet is ([GlassDropRide]). Left out: moved by `dx` and scaled by `size`.
  final Widget Function(BuildContext context, GlassDropRide ride, Widget child)? builder;

  @override
  State<GlassDrop> createState() => _GlassDropState();
}

class _GlassDropState extends State<GlassDrop> {
  final ride = ValueNotifier(const GlassDropRide());
  _GlassLayerState? _layer;
  final _key = GlobalKey();

  // (Read off the element as it is: a droplet whose element has just gone, mid-frame, is measured
  // as unattached and passed over, where findRenderObject would assert.)
  RenderBox? get box {
    final r = (_key.currentContext as Element?)?.renderObject;
    return r is RenderBox ? r : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer = context.getInheritedWidgetOfExactType<_GlassLayerScope>()?.layer;
    if (!identical(layer, _layer)) {
      _layer?._removeDrop(this);
      _layer = layer?.._addDrop(this);
    }
  }

  @override
  void dispose() {
    _layer?._removeDrop(this);
    ride.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: _key,
      child: ValueListenableBuilder<GlassDropRide>(
        valueListenable: ride,
        child: widget.child,
        builder: (context, r, child) {
          if (widget.builder != null) return widget.builder!(context, r, child!);
          if (r.dx == 0 && r.size == 1) return child!;
          return Transform.translate(offset: Offset(r.dx, 0), child: Transform.scale(scale: r.size, child: child));
        },
      ),
    );
  }
}
