import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'glass_page_ripple.dart';
import 'glass_slide_to_confirm.dart';
import 'glass_wave.dart';

/// Where a sweep's wave comes from: a side of the screen, or [center], a ring that opens from the
/// control that was pressed.
enum GlassSweepFrom { top, bottom, left, right, center }

/// A sweep's numbers (glass-sweep.ts `SWEEP`). Times in ms.
///
/// While the work runs the page leans in towards where the wave will come from, to [hold] over
/// [gather] ms (the least the work is given); once it is done it waits [beat] ms and is struck
/// further in, to [strike], in a share of [snap]; then the wave leaves at once and the page lets go
/// of its lean over [letGo]. [wave] changes the wave's own numbers ([GlassWaveStyle]) for the turn.
///
/// While a slide is pulled ([GlassSweepPull]): [drag] is how far in the page has leaned by the end
/// of the track (0: it waits for the slide to end), [dragCurve] how the lean follows the thumb (1:
/// with it, higher: late, lower: early) and [dragHaze] how soft the ring around the point is by then.
@immutable
class GlassSweepTune {
  const GlassSweepTune({
    this.gather = 1500,
    this.hold = 1.35,
    this.strike = 1.8,
    this.snap = 700,
    this.beat = 0,
    this.letGo = 240,
    this.freeze = 200,
    this.drag = 0.2,
    this.dragCurve = 3,
    this.dragHaze = 1,
    this.wave,
  });
  final double gather, hold, strike, snap, beat, letGo;
  final double drag, dragCurve, dragHaze;

  /// How long the next page may take to be there (ms) before the wave runs over it alone.
  final double freeze;
  final void Function(GlassWaveStyle style)? wave;
}

/// Where a sweep comes from, as [GlassSweep.placeOf] works it out from a control.
typedef GlassSweepPlace = ({Offset at, Rect? keep, double keepRadius, double span, GlassSweepFrom from});

/// A sweep's colours: four, from the back of the wake to its front (deep, vivid, light, pale).
/// `null` is the kit's own palette (cyan, blue, indigo, purple).
typedef GlassSweepColors = List<Color>?;

/// Turns a page behind a wave of colour (glass-sweep.ts): for the one moment a page is asked for
/// something and becomes another (a button that pays, a slide that signs in). The page leans in
/// towards where the wave will come from while the work runs and is struck further in when it is
/// done; then a wave crosses the screen, bending and blurring the page as it passes, leaving its
/// colour on the edges, and the next page is there behind it. The wave is Jakub Antalik's
/// Distortion Waves.
///
/// Put it over what turns, the app's navigator for routes:
///
/// ```dart
/// MaterialApp(builder: (context, child) => GlassSweep(child: child!))
/// ...
/// sweepTo(context, GlassSweepRoute(builder: (_) => const Receipt()), work: pay());
/// GlassSweep.turn(context, control: context, from: GlassSweepFrom.center, change: () => setState(() => paid = true));
/// ```
///
/// It is a moment, not a habit: one place in an app, not every link. Nothing plays under reduced
/// motion or where shaders cannot be drawn: [turn] returns false and the caller turns the page
/// itself ([sweepTo] does).
class GlassSweep extends StatefulWidget {
  const GlassSweep({super.key, required this.child, this.from = GlassSweepFrom.top, this.colors, this.tune = const GlassSweepTune()});
  final Widget child;

  /// Where the wave comes from, unless a turn says otherwise.
  final GlassSweepFrom from;

  /// The wave's colours, unless a turn says otherwise: four, from the back of its wake to its
  /// front (deep, vivid, light, pale). `null`: the kit's palette.
  final List<Color>? colors;
  final GlassSweepTune tune;

  /// Turns the page under the nearest [GlassSweep] behind a wave. [change] turns it (a route
  /// pushed, a state set); it is waited for, [GlassSweepTune.freeze] ms at most. [work] is what the
  /// page waits on, leaning in; a [work] that fails lets the page go and nothing turns.
  ///
  /// [control] is what was pressed: the page leans in towards where the wave comes from, in line
  /// with it (for a ring, towards the control itself), and the control is left as it is. A ring
  /// comes out from under it and keeps it clear until the ring has left it behind, unless
  /// [keepClear] is false (glass the page shows through: kept clear, it would be a hole in the
  /// wave). Without [control], [at] (global) or the middle of the side.
  ///
  /// Returns false when nothing plays (reduced motion, no shaders, no [GlassSweep], a sweep
  /// already on the screen): [change] is not called then.
  static bool turn(
    BuildContext context, {
    required FutureOr<void> Function() change,
    Future<Object?>? work,
    BuildContext? control,
    Offset? at,
    GlassSweepFrom? from,
    List<Color>? colors,
    bool useColors = false,
    bool keepClear = true,
    GlassSweepTune? tune,
  }) {
    final host = context.findAncestorStateOfType<_GlassSweepState>();
    if (host == null || !host._can) {
      // A slide's lean is let go: nothing carries it on.
      host?._dropPull();
      return false;
    }
    final side = from ?? host.widget.from;
    final place = control != null ? placeOf(control, side) : host._placeAt(at, side);
    if (place == null) {
      host._dropPull();
      return false;
    }
    return host._start(
      place: place,
      colors: useColors ? colors : (colors ?? host.widget.colors),
      tune: tune ?? host.widget.tune,
      work: work ?? Future<Object?>.value(),
      change: change,
      clearKeep: keepClear,
    );
  }

  /// What a sweep from [control] is given (glass-sweep.ts `sweepFrom`): the point the page leans
  /// in towards (on a side, the place on that side in line with the control; for a ring, its
  /// middle), the control as what is left as it is, and how far the lean reaches (the shorter
  /// side of the screen). Global px.
  static GlassSweepPlace? placeOf(BuildContext control, [GlassSweepFrom from = GlassSweepFrom.top]) {
    final host = control.findAncestorStateOfType<_GlassSweepState>();
    final box = control.findRenderObject();
    final hostBox = host?.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || hostBox is! RenderBox) return null;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final area = hostBox.localToGlobal(Offset.zero) & hostBox.size;
    final middle = rect.center;
    final at = switch (from) {
      GlassSweepFrom.top => Offset(middle.dx, area.top),
      GlassSweepFrom.bottom => Offset(middle.dx, area.bottom),
      GlassSweepFrom.left => Offset(area.left, middle.dy),
      GlassSweepFrom.right => Offset(area.right, middle.dy),
      GlassSweepFrom.center => middle,
    };
    return (at: at, keep: rect, keepRadius: math.min(rect.width, rect.height) / 2, span: area.shortestSide, from: from);
  }

  /// Whether a sweep can play under [context] now.
  static bool canSweep(BuildContext context) => context.findAncestorStateOfType<_GlassSweepState>()?._can ?? false;

  /// Tests: take the wave's program as loaded, and draw nothing of it.
  @visibleForTesting
  static bool debugAssumeProgram = false;

  /// Tests: the turn under [context], or null when none is on the screen.
  @visibleForTesting
  static ({String phase, double gather, double progress, bool old, bool two})? debugTurnOf(BuildContext context) {
    final t = context.findAncestorStateOfType<_GlassSweepState>()?._turn;
    if (t == null) return null;
    return (phase: t.phase.name, gather: t.gather, progress: t.progress, old: t.old != null, two: t.two);
  }

  /// Tests: the lean a slide has the page in under [context] ([GlassSweepPull]), or null.
  @visibleForTesting
  static ({double gather, double haze})? debugPullOf(BuildContext context) {
    final p = context.findAncestorStateOfType<_GlassSweepState>()?._pulled;
    return p == null ? null : (gather: p.gather, haze: p.haze);
  }

  /// Tests: whether the turn's lean is cut to what is ahead of its wave.
  @visibleForTesting
  static bool debugLeanCutOf(BuildContext context) => context.findAncestorStateOfType<_GlassSweepState>()?._turn?.lean?.isCut ?? false;

  @override
  State<GlassSweep> createState() => _GlassSweepState();
}

/// A route that comes in behind a sweep ([sweepTo]): it has no transition of its own.
class GlassSweepRoute<T> extends PageRoute<T> {
  GlassSweepRoute({required this.builder, super.settings, this.maintainState = true, super.fullscreenDialog});
  final WidgetBuilder builder;

  @override
  final bool maintainState;

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  bool get opaque => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => builder(context);
}

/// Pushes [route] behind a sweep ([GlassSweep.turn]), once [work] is done. Where no sweep can
/// play it is pushed as it is (after [work]). Completes with what the route is popped with.
Future<T?> sweepTo<T extends Object?>(
  BuildContext context,
  Route<T> route, {
  Future<Object?>? work,
  BuildContext? control,
  GlassSweepFrom? from,
  List<Color>? colors,
  GlassSweepTune? tune,
}) {
  final navigator = Navigator.of(context);
  final popped = Completer<T?>();
  void push() => popped.complete(navigator.push(route));
  final played = GlassSweep.turn(context, control: control, from: from, colors: colors, tune: tune, work: work, change: push);
  if (!played) {
    (work ?? Future<Object?>.value()).then((_) => push(), onError: (Object e, StackTrace s) => popped.completeError(e, s));
  }
  return popped.future;
}

// ── The turn ──

/// The screen the wave was tuned on: a point is as many px as this screen is larger.
const double _phone = 393 * 852;

/// The most pixels a picture of the page is taken at.
const double _most = 9000000;

/// How far past its box a kept control's glass reaches.
const double _ink = 12;

/// Near copy's blur radius, points.
const double _near = 7;

double _ease(double t) => t * t * (3 - 2 * t);
double _land(double t) => 1 - math.pow(1 - t, 3).toDouble();

enum _Phase { waiting, snap, turn, run }

/// One screen of the wave: sharp, and its near and far blurred copies.
class _Screen {
  _Screen(this.sharp, this.near, this.far);
  final ui.Image sharp, near, far;
  void dispose() {
    sharp.dispose();
    near.dispose();
    far.dispose();
  }
}

class _Turn {
  _Turn({
    required this.place,
    required this.tune,
    required this.style,
    required this.k,
    required this.size,
    required this.src,
    required this.flipX,
    required this.flipY,
    required this.keep,
    required this.keepRadius,
    required this.palette,
  })  : particles = glassWaveParticles(style),
        total = style.duration;
  final GlassSweepPlace place;
  final GlassSweepTune tune;
  final GlassWaveStyle style;
  final double k;
  final Size size;
  final WaveRect src;
  final bool flipX, flipY;

  /// What a ring comes out from under, in the host's px (null: nothing is kept clear).
  final Rect? keep;
  final double keepRadius;
  final Float32List palette;
  final List<GlassWaveParticle> particles;
  final double total;
  final front = GlassWaveFront();

  var phase = _Phase.waiting;
  double began = 0, readyAt = 0, snapFrom = 0, runAt = 0, breakFrom = 1;
  double gather = 0, haze = 0, progress = 0, keptA = 1;

  /// Where a slide's pull left the page ([GlassSweepPull]): the turn goes on from there.
  double leanFrom = 0, hazeFrom = 0;
  bool ready = false;
  GlassPageLean? lean;

  /// What turns the page.
  FutureOr<void> Function()? change;

  /// The old page, ahead of the front, while it is still on the screen.
  ui.Image? old;
  _Screen? content, revealed;

  /// Both pages are in the wave: the old one ahead of the front, the next behind it.
  bool two = false;
  final dots = <(double, double, double, double)>[];

  double get vw => size.width / k;
  double get vh => size.height / k;
}

class _GlassSweepState extends State<GlassSweep> with SingleTickerProviderStateMixin {
  static ui.FragmentProgram? _program;
  static Future<void>? _loading;

  late final Ticker _ticker = createTicker(_tick);
  final _page = GlobalKey();
  final _inner = GlobalKey();
  final _frame = ValueNotifier<int>(0);
  _Turn? _turn;
  double _now = 0;

  /// The lean a slide has the page in before its sweep ([GlassSweepPull]); the next turn takes it.
  _Pulled? _pulled;

  void _dropPull() {
    _pulled?.lean.end();
    _pulled = null;
  }

  @override
  void initState() {
    super.initState();
    _loading ??= ui.FragmentProgram.fromAsset('packages/liquid_glass_ui/shaders/wave.frag').then(
      (p) => _program = p,
      onError: (Object e) => debugPrint('[liquid_glass_ui] wave shader failed to load: $e'),
    );
  }

  @override
  void dispose() {
    _dropPull();
    _finish(quietly: true);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  bool get _can => mounted && _turn == null && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) && (_program != null || GlassSweep.debugAssumeProgram);

  RenderBox? get _box => context.findRenderObject() as RenderBox?;

  GlassSweepPlace? _placeAt(Offset? at, GlassSweepFrom from) {
    final box = _box;
    if (box == null || !box.hasSize) return null;
    final area = box.localToGlobal(Offset.zero) & box.size;
    final point = at ??
        switch (from) {
          GlassSweepFrom.top => area.topCenter,
          GlassSweepFrom.bottom => area.bottomCenter,
          GlassSweepFrom.left => area.centerLeft,
          GlassSweepFrom.right => area.centerRight,
          GlassSweepFrom.center => area.center,
        };
    return (at: point, keep: null, keepRadius: 0, span: area.shortestSide, from: from);
  }

  bool _start({required GlassSweepPlace place, required List<Color>? colors, required GlassSweepTune tune, required Future<Object?> work, required FutureOr<void> Function() change, required bool clearKeep}) {
    final box = _box;
    if (box == null || !box.hasSize) return false;
    final origin = box.localToGlobal(Offset.zero);
    final size = box.size;
    final w = size.width, h = size.height;
    final point = place.at - origin;
    final from = place.from;

    // The wave of this turn: his goes up from the bottom or across from the left; from the top or
    // the right it is that one in a mirror.
    final ring = from == GlassSweepFrom.center;
    final type = ring ? GlassWaveType.center : (from == GlassSweepFrom.left || from == GlassSweepFrom.right ? GlassWaveType.horizontal : GlassWaveType.vertical);
    final flipX = from == GlassSweepFrom.right;
    final flipY = from == GlassSweepFrom.top;
    final k = math.sqrt(w * h / _phone).clamp(0.6, 2.2);
    // The wave leaves at once: the page has leaned in and been struck already.
    final style = GlassWaveStyle.of(type)
      ..anticipation = 0
      ..pull = 0
      ..inhale = 0
      ..gatherGlow = 0
      ..gatherDots = 0;
    tune.wave?.call(style);
    style
      ..palette = _paletteOf(colors)
      ..cornerRadius = 0
      // The hairline and the particles grow with the square root of the scale.
      ..hairlineWidth = style.hairlineWidth / math.sqrt(k)
      ..particleSize = style.particleSize / math.sqrt(k);

    // Where it leaves from, in the wave's own (mirrored) screen: a ring from under what was
    // pressed, a front from the edge of the screen, in line with the point.
    final keepLocal = place.keep?.shift(-origin);
    final px = flipX ? w - point.dx : point.dx;
    final py = flipY ? h - point.dy : point.dy;
    final Rect css;
    if (ring) {
      css = keepLocal != null && keepLocal.width > 0 ? keepLocal : Rect.fromLTWH(px - 29 * k, py - 29 * k, 58 * k, 58 * k);
    } else if (type == GlassWaveType.horizontal) {
      final long = math.min(h * 0.5, 240 * k);
      css = Rect.fromLTWH(-20 * k, py - long / 2, 40 * k, long);
    } else {
      final long = math.min(w - 48 * k, 345 * k);
      css = Rect.fromLTWH(px - long / 2, h - 20 * k, long, 40 * k);
    }
    final t = _Turn(
      place: place,
      tune: tune,
      style: style,
      k: k,
      size: size,
      src: (x: css.left / k, y: css.top / k, w: css.width / k, h: css.height / k),
      flipX: flipX,
      flipY: flipY,
      // With its ink: a control's glass swells and casts a shadow past its box (the kit's layer is
      // the element with its overflow).
      keep: ring && clearKeep && keepLocal != null ? keepLocal.inflate(_ink) : null,
      keepRadius: place.keepRadius + _ink,
      palette: _packPalette(style.palette),
    );
    _turn = t;
    _now = 0;
    t.began = 0;
    final held = _pulled;
    _pulled = null;
    final inner = _inner.currentContext;
    if (held != null) {
      // A slide has the page leaning in already: the turn takes its lean from there.
      t.lean = held.lean;
      t.leanFrom = t.gather = held.gather;
      t.hazeFrom = t.haze = held.haze;
    } else if (inner != null && GlassPageRipple.canGather(inner)) {
      t.lean = GlassPageRipple.leanOf(inner, place.at, span: place.span, keep: place.keep?.inflate(_ink), keepRadius: place.keepRadius + _ink);
    }
    // (The page is given the time it takes to lean in, however soon the work is done.)
    Future.wait<Object?>([work, Future<void>.delayed(Duration(microseconds: (tune.gather * 1000).round()))], eagerError: true).then((_) async {
      if (tune.beat > 0) await Future<void>.delayed(Duration(microseconds: (tune.beat * 1000).round()));
      if (_turn != t) return;
      t.readyAt = _now;
      t.snapFrom = t.gather;
      t.phase = _Phase.snap;
      t.ready = true;
    }, onError: (Object _) {
      // The work failed: the page is let go and nothing turns.
      if (_turn == t) _finish();
    });
    t.change = change;
    _ticker.start();
    setState(() {});
    return true;
  }

  void _tick(Duration elapsed) {
    final t = _turn;
    if (t == null) {
      _ticker.stop();
      return;
    }
    _now = elapsed.inMicroseconds / 1000;
    final tune = t.tune;
    var gather = t.gather, haze = t.haze;
    if (t.phase == _Phase.waiting || t.phase == _Phase.snap) {
      // (Over the beat as well: the page must not stand still while the blow waits.)
      final pull = ((_now - t.began) / (tune.gather + tune.beat)).clamp(0.0, 1.0);
      // The page goes on leaning in after a slide has ended, from where the slide left it on to
      // `hold`, faster as it goes; a slide that took it further keeps it there.
      gather = t.leanFrom + math.max(0.0, tune.hold - t.leanFrom) * _ease(pull) * pull;
      haze = t.hazeFrom;
      if (t.phase == _Phase.snap) {
        // The blow: the rest of the way in to `strike`, in a share of `snap`.
        final top = math.max(tune.strike, t.snapFrom);
        final length = top > 0 ? tune.snap * (1 - t.snapFrom / top) : 0.0;
        final blow = length > 0 ? ((_now - t.readyAt) / length).clamp(0.0, 1.0) : 1.0;
        gather = t.snapFrom + (top - t.snapFrom) * _land(blow);
        haze = t.hazeFrom + (1 - t.hazeFrom) * _ease(blow);
        if (blow >= 1) {
          t.gather = gather;
          t.haze = haze;
          t.lean?.lean(gather, haze);
          _turnPage(t);
          return;
        }
      }
    } else if (t.phase == _Phase.run) {
      final since = _now - t.runAt;
      final p = (since / (t.total * 1000)).clamp(0.0, 1.0);
      // The wave leaves and the page is let go: what the blow drew in springs back as the front opens.
      final go = math.pow(math.max(0.0, 1 - since / math.max(1, tune.letGo)), 2).toDouble();
      gather = t.breakFrom * go;
      haze = math.min(1.0, t.breakFrom) * go;
      if (p >= 1) {
        _finish();
        return;
      }
      t.progress = p;
      glassWaveFront(p, t.src, t.vw, t.vh, t.style, t.front);
      // Nothing of the old page is left on the screen: it goes, and the lean with it. Until then
      // the lean, a picture of the old page too, is cut where the old page is: the next page
      // behind the front is not bent by it.
      if (t.old != null && t.front.hasCleared) {
        _leave(t);
      } else if (t.old != null) {
        t.lean?.cut(_OldPage._ahead(t));
      }
      // What the ring came out from under stays clear of the wave, live, for as long as the old
      // page is up (the kit's `sweep-keep` layer, over everything until the turn is over).
      t.keptA = t.old != null ? 1 : 0;
      t.dots.clear();
      for (final particle in t.particles) {
        final (x, y, a) = glassWaveParticleAt(particle, t.front, t.src, t.style);
        if (a > 0.002) t.dots.add((x, y, particle.size, a));
      }
    }
    t.gather = gather;
    t.haze = haze;
    t.lean?.lean(gather, haze);
    _frame.value++;
  }

  /// The work is done and the page struck: a picture of it is held over the page while [change]
  /// turns it, then the next page's is taken under it and the wave runs.
  void _turnPage(_Turn t) {
    t.phase = _Phase.turn;
    final page = _pageBoundary;
    final bs = _scale(t);
    t.content = page == null ? null : _screenOf(page.toImageSync(pixelRatio: bs), t);
    t.old = t.content?.sharp;
    setState(() {});
    var late = false, changed = false;
    final change = t.change;
    Future.sync(() => change?.call()).then((_) => changed = true, onError: (Object e) => changed = true).then((_) {
      if (_turn != t || late) return;
      // The next page is there after its first frame: its picture is taken now, under the old one's.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (_turn != t) return;
        final now = _pageBoundary;
        if (now != null) {
          t.revealed = _screenOf(now.toImageSync(pixelRatio: bs), t);
          t.two = true;
        }
        _run(t);
      });
      SchedulerBinding.instance.scheduleFrame();
    });
    Timer(Duration(microseconds: (t.tune.freeze * 1000).round()), () {
      if (_turn != t || changed || t.phase != _Phase.turn) return;
      // The next page took too long: the wave runs over it alone once it is there.
      late = true;
      _leave(t);
      Future.sync(() => change?.call()).ignore();
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (_turn != t) return;
        final now = _pageBoundary;
        if (now != null) {
          t.content?.dispose();
          t.content = _screenOf(now.toImageSync(pixelRatio: bs), t);
        }
        _run(t);
      });
      SchedulerBinding.instance.scheduleFrame();
    });
  }

  void _run(_Turn t) {
    t.runAt = _now;
    t.breakFrom = t.gather;
    t.phase = _Phase.run;
    glassWaveFront(0, t.src, t.vw, t.vh, t.style, t.front);
    if (mounted) setState(() {});
  }

  /// The old page goes, and the lean with it. From here on the wave bends the next page alone.
  void _leave(_Turn t) {
    t.lean?.end();
    t.lean = null;
    if (t.old == null) return;
    t.old = null;
    if (t.two && !t.front.hasCleared) {
      // Ended early: the wave carries the next page alone.
      final was = t.content;
      t.content = t.revealed;
      t.revealed = null;
      t.two = false;
      was?.dispose();
    }
    if (mounted) setState(() {});
  }

  void _finish({bool quietly = false}) {
    final t = _turn;
    if (t == null) return;
    _turn = null;
    t.lean?.end();
    t.lean = null;
    t.old = null;
    t.content?.dispose();
    t.revealed?.dispose();
    _ticker.stop();
    if (mounted && !quietly) setState(() {});
  }

  RenderRepaintBoundary? get _pageBoundary {
    final b = _page.currentContext?.findRenderObject();
    return b is RenderRepaintBoundary && b.hasSize ? b : null;
  }

  /// The pictures' px per logical px: the screen's, two at most, and fewer on a large screen.
  double _scale(_Turn t) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    return math.min(math.min(2.0, dpr), math.sqrt(_most / (t.size.width * t.size.height)));
  }

  /// A picture with its two blurred copies, made on the GPU: downsampled so the blur stays short.
  _Screen _screenOf(ui.Image sharp, _Turn t) {
    final pxPerPt = sharp.width / t.vw;
    ui.Image blurred(double sigmaPt) {
      final sigmaPx = sigmaPt * pxPerPt;
      final f = math.max(1, (sigmaPx / 5).round());
      final dw = math.max(1, (sharp.width / f).round());
      final dh = math.max(1, (sharp.height / f).round());
      final recorder = ui.PictureRecorder();
      final s = sigmaPx / f;
      Canvas(recorder).drawImageRect(
        sharp,
        Offset.zero & Size(sharp.width.toDouble(), sharp.height.toDouble()),
        Rect.fromLTWH(0, 0, dw.toDouble(), dh.toDouble()),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..imageFilter = ui.ImageFilter.blur(sigmaX: s, sigmaY: s, tileMode: TileMode.clamp),
      );
      final picture = recorder.endRecording();
      final image = picture.toImageSync(dw, dh);
      picture.dispose();
      return image;
    }

    return _Screen(sharp, blurred(_near), blurred(math.max(t.style.blur, _near)));
  }

  @override
  Widget build(BuildContext context) {
    final t = _turn;
    return Listener(
      behavior: HitTestBehavior.translucent,
      // A press while the old page is still up ends it at once: the page under it is wanted.
      onPointerDown: (_) {
        final t = _turn;
        if (t != null && t.phase == _Phase.run && t.old != null) _leave(t);
      },
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          GlassPageRipple(
            child: Stack(
              key: _inner,
              fit: StackFit.passthrough,
              children: [
                RepaintBoundary(key: _page, child: widget.child),
                if (t != null && t.old != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: _OldPage(t, _frame)),
                    ),
                  ),
              ],
            ),
          ),
          if (t != null && t.phase == _Phase.run && (_program != null))
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _Wave(t, _program!, _frame)),
              ),
            ),
        ],
      ),
    );
  }
}

/// The colours as the wave takes them (glass-sweep.ts `paletteOf`): four of the caller's own read
/// as deep, vivid, light, pale; without them the kit's palette read at seven places.
GlassWavePalette _paletteOf(List<Color>? colors) {
  WaveRgb rgb(Color c) => (c.r * 255, c.g * 255, c.b * 255);
  WaveRgb blend(WaveRgb a, WaveRgb b, double t) => (a.$1 + (b.$1 - a.$1) * t, a.$2 + (b.$2 - a.$2) * t, a.$3 + (b.$3 - a.$3) * t);
  if (colors != null && colors.isNotEmpty) {
    final [deep, vivid, light, pale] = [for (var i = 0; i < 4; i++) rgb(colors[i % colors.length])];
    return GlassWavePalette(colors: [vivid, light, deep, pale, vivid, blend(light, pale, 0.5), blend(vivid, deep, 0.5)], ahead: pale, behind: deep);
  }
  const a = [0.3868, 0.4775, 0.9051], b = [0.3987, 0.2431, 0.0931], c = [0.5, 0.5, 0.5], d = [0.4333, 0.0268, 0.7671];
  WaveRgb at(double t) {
    double ch(int i) => (a[i] + b[i] * math.cos(2 * math.pi * (c[i] * t + d[i]))).clamp(0.0, 1.0) * 255;
    return (ch(0), ch(1), ch(2));
  }

  return GlassWavePalette(colors: [for (var i = 0; i < 7; i++) at(i / 7)], ahead: blend(at(0.2), (255, 255, 255), 0.45), behind: blend(at(0.7), (0, 0, 0), 0.3));
}

/// The palette in Oklab, flat: seven colours, then the fringe ahead and the one behind.
Float32List _packPalette(GlassWavePalette p) {
  final out = Float32List(27);
  final colors = p.colors.take(7).toList();
  for (var i = 0; i < 7; i++) {
    final (l, a, b) = glassWaveOklab(colors[i % colors.length]);
    out[i * 3] = l;
    out[i * 3 + 1] = a;
    out[i * 3 + 2] = b;
  }
  final (al, aa, ab) = glassWaveOklab(p.ahead);
  final (bl, ba, bb) = glassWaveOklab(p.behind);
  out.setAll(21, [al, aa, ab, bl, ba, bb]);
  return out;
}

/// The old page, ahead of the front: the screen with a hole a little behind the front.
class _OldPage extends CustomPainter {
  _OldPage(this.turn, Listenable frame) : super(repaint: frame);
  final _Turn turn;

  @override
  void paint(Canvas canvas, Size size) {
    final t = turn;
    final old = t.old;
    if (old == null) return;
    final ahead = _ahead(t);
    canvas.save();
    if (ahead != null) canvas.clipPath(ahead);
    // What a ring comes out from under is the next page's, live.
    final keep = t.keep;
    if (keep != null) {
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRRect(RRect.fromRectAndRadius(keep, Radius.circular(t.keepRadius))),
      );
    }
    canvas.drawImageRect(old, Offset.zero & Size(old.width.toDouble(), old.height.toDouble()), Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  /// What is still ahead of the wave: the screen, less the front's own shape (a circle, or one
  /// drawn out along the edge it left and squashed) [glassWaveCoverZone] in from the front.
  static Path? _ahead(_Turn t) {
    if (t.phase != _Phase.run) return null;
    final f = t.front;
    final l = f.radius - glassWaveCoverZone;
    if (l <= 0) return null;
    final w = t.size.width, h = t.size.height, k = t.k;
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTRB(-0.02 * w, -0.02 * h, 1.02 * w, 1.02 * h));
    final cs = math.cos(f.tilt), sn = math.sin(f.tilt);
    final points = <Offset>[];
    for (var i = 0; i <= 56; i++) {
      final turn = i / 56 * math.pi * 2;
      final qx = ((math.cos(turn) >= 0 ? f.spine : -f.spine) + l * math.cos(turn)) / f.squash;
      final qy = l * math.sin(turn);
      final x = (f.ox + cs * qx - sn * qy) * k;
      final y = (f.oy + sn * qx + cs * qy) * k;
      points.add(Offset(t.flipX ? w - x : x, t.flipY ? h - y : y));
    }
    path.addPolygon(points, true);
    return path;
  }

  @override
  bool shouldRepaint(_OldPage old) => old.turn != turn;
}

/// The wave itself, over everything (glass-wave-renderer.ts `render`), and its specks of light.
class _Wave extends CustomPainter {
  _Wave(this.turn, this.program, Listenable frame) : super(repaint: frame);
  final _Turn turn;
  final ui.FragmentProgram program;

  @override
  void paint(Canvas canvas, Size size) {
    final t = turn;
    final content = t.content;
    if (content == null || t.phase != _Phase.run) return;
    final revealed = t.two ? (t.revealed ?? content) : content;
    final f = t.front;
    final s = t.style;
    final shader = program.fragmentShader();
    var i = 0;
    void set(double v) => shader.setFloat(i++, v);
    void vec4(double a, double b, double c, double d) {
      set(a);
      set(b);
      set(c);
      set(d);
    }

    final acting = f.energy > 0;
    // uView, uMode, uMode2
    vec4(t.vw, t.vh, t.k, 0);
    vec4(f.hasCleared ? 0 : 1, f.launched ? 1 : 0, acting || f.gravity > 0 ? 1 : 0, t.two ? 0 : 1);
    vec4(t.flipX ? 1 : 0, t.flipY ? 1 : 0, 1, t.two ? glassWaveCoverZone + s.swell + 12 : 0);
    // uF0..uF4: the front.
    for (final v in [
      f.ox, f.oy, f.spine, f.radius, f.squash, f.time, f.energy, f.swell, f.width, f.height, //
      f.gravity, f.glow, f.clearRadius, f.rim, f.tilt, f.ring ? 1.0 : 0.0, f.hold, f.launched ? 1.0 : 0.0, f.hairClearRadius, 0.0,
    ]) {
      set(v);
    }
    // uP0..uP4
    vec4(s.amplitude, s.lensWidth, s.aberration, acting ? math.max(s.blur, _near) : 0);
    vec4(s.blurAhead, s.blurBehind, _near, s.lead);
    vec4(s.tail, s.strength, s.rimWidth, s.rimSoftness);
    vec4(s.cornerRadius, s.rimUnevenness, s.rimPulse, s.hairlineWidth);
    vec4(s.hairlineOpacity, s.hairlineWhite, 7, t.keepRadius / t.k);
    // uAh, uBh: the fringes, and how much of what is kept is still clear.
    final p = t.palette;
    vec4(p[21], p[22], p[23], p[24]);
    vec4(p[25], p[26], t.keptA, 0);
    // uKeep
    final keep = t.keep;
    if (keep != null) {
      vec4(keep.center.dx / t.k, keep.center.dy / t.k, keep.width / 2 / t.k, keep.height / 2 / t.k);
    } else {
      vec4(0, 0, 0, 0);
    }
    // uPal0..uPal5: seven colours, 21 values in 24.
    for (var j = 0; j < 24; j++) {
      set(j < 21 ? p[j] : 0);
    }
    // uL0..uL5: the lumps, 21 values in 24.
    final lumps = glassWaveRimLumps(t.progress * t.total, t.vw, t.vh, 0, s.rimPulse);
    for (var j = 0; j < 24; j++) {
      set(j < 21 ? lumps[j] : 0);
    }
    shader
      ..setImageSampler(0, content.sharp)
      ..setImageSampler(1, content.near)
      ..setImageSampler(2, content.far)
      ..setImageSampler(3, revealed.sharp)
      ..setImageSampler(4, revealed.near)
      ..setImageSampler(5, revealed.far);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    shader.dispose();

    // The specks of light, white, their opacity and size each their own.
    final dot = Paint()..isAntiAlias = true;
    final kept = t.keptA > 0 ? t.keep : null;
    for (final (x, y, sz, a) in t.dots) {
      final px = x * t.k, py = y * t.k;
      if (kept != null && kept.contains(Offset(px, py))) continue;
      dot.color = Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0));
      canvas.drawCircle(Offset(t.flipX ? size.width - px : px, t.flipY ? size.height - py : py), sz * t.k / 2, dot);
    }
  }

  @override
  bool shouldRepaint(_Wave old) => old.turn != turn;
}

/// The lean a slide has the page in before its sweep, and how far in and how soft.
class _Pulled {
  _Pulled(this.lean);
  final GlassPageLean lean;
  double gather = 0, haze = 0;
}

/// Lets the page lean in while a [GlassSlideToConfirm] inside it is pulled, before its sweep
/// (glass-sweep.ts `pullPage`): [GlassSweepTune.drag] of the way by the end of the track, back
/// with the thumb when it is let go early. The [GlassSweep.turn] that the slide's `onConfirm`
/// calls takes the lean from where the slide left it.
///
/// It is the box the page leans in around (`data-sweep-keep`): give it room for the held
/// thumb's shadow, or the picture of the page cuts it off at the track.
///
/// ```dart
/// GlassSweepPull(
///   from: GlassSweepFrom.center,
///   child: Padding(
///     padding: const EdgeInsets.fromLTRB(32, 12, 32, 64),
///     child: GlassSlideToConfirm(label: 'Slide to open', onConfirm: () => open(context)),
///   ),
/// )
/// ```
///
/// Nothing leans where no sweep would play (reduced motion, no shaders, a sweep on the screen).
class GlassSweepPull extends StatefulWidget {
  const GlassSweepPull({super.key, required this.child, this.from, this.tune});
  final Widget child;

  /// Where the wave will come from: the page leans in towards it. Default: the [GlassSweep]'s.
  final GlassSweepFrom? from;

  /// The drag's numbers. Default: the [GlassSweep]'s.
  final GlassSweepTune? tune;

  @override
  State<GlassSweepPull> createState() => _GlassSweepPullState();
}

class _GlassSweepPullState extends State<GlassSweepPull> {
  _Pulled? _mine;
  _GlassSweepState? _host;

  /// A press has come since the last lean was taken or let go: only then is a new one begun
  /// (the site's watch runs from a press until its lean is gone).
  bool _armed = false, _wasHeld = false;

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  void _drop() {
    final host = _host, mine = _mine;
    if (mine != null && host != null && host._pulled == mine) host._dropPull();
    _mine = null;
  }

  bool _heard(GlassSlideNotification n) {
    final host = _host = context.findAncestorStateOfType<_GlassSweepState>();
    if (host == null) return false;
    // The sweep has taken the lean: it is no longer this one's to move.
    if (_mine != null && host._pulled != _mine) {
      _mine = null;
      _armed = false;
    }
    if (n.held && !_wasHeld) _armed = true;
    _wasHeld = n.held;
    final tune = widget.tune ?? host.widget.tune;
    final along = n.along.clamp(0.0, 1.0);
    // The picture of the page is taken as the thumb first moves, not on the press.
    if (_mine == null && _armed && along > 0 && tune.drag > 0 && host._can && host._pulled == null) {
      final place = GlassSweep.placeOf(context, widget.from ?? host.widget.from);
      final inner = host._inner.currentContext;
      if (place != null && inner != null && GlassPageRipple.canGather(inner)) {
        final lean = GlassPageRipple.leanOf(inner, place.at, span: place.span, keep: place.keep?.inflate(_ink), keepRadius: place.keepRadius + _ink);
        if (lean != null) _mine = host._pulled = _Pulled(lean);
      }
      if (_mine == null) _armed = false;
    }
    final mine = _mine;
    if (mine == null) return false;
    // Let go and back at the start: the page is the page again.
    if (along <= 0 && !n.held) {
      _drop();
      _armed = false;
      return false;
    }
    final k = math.pow(along, math.max(0.05, tune.dragCurve)).toDouble();
    mine.gather = tune.drag * k;
    mine.haze = tune.dragHaze * k;
    mine.lean.lean(mine.gather, mine.haze);
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<GlassSlideNotification>(onNotification: _heard, child: widget.child);
}
