import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'engine/render_glass.dart' show GlassBackdropLayer, glassPassOrigin, glassScreenOf;

/// The page lean and ripple's numbers (glass-gather.ts `GATHER`, from glimm's GlimmScope).
///
/// [span] is the length the field is measured by (px): the lean is strongest 0.45 × span from the
/// point and the field ends [reach] × span from it. [lean] is how long the page leans in,
/// [release] how long it takes to let go, [run] how long the crest takes to reach the end of the
/// field (ms). [peek] is where the crest starts, as a share of the reach, and [tight] how narrow
/// it is. [pull] is the share of its distance from the point a place is read further out by, and
/// [falloff] the share of the span over which that fades to 1/e; [haze] is the blur of the ring
/// around the point, [crest] and [trough] how far the ripple pushes the page on and pulls it
/// back, [wake] the blur behind the crest and [split] how far apart the colours are read at it
/// (px on a span of 600 or more, less on a shorter one).
abstract final class GlassGather {
  static const span = 420.0;
  static const reach = 1.15;
  static const lean = 360.0;
  static const release = 220.0;
  static const run = 1100.0;
  static const ramp = 140.0;
  static const ringIn = 120.0;
  static const peek = 0.08;
  static const tight = 28.0;
  static const pull = 0.16;
  static const falloff = 0.45;
  static const haze = 16.0;
  static const crest = 22.0;
  static const trough = 8.0;
  static const wake = 14.0;
  static const split = 2.0;

  /// The furthest a lean goes: twice the gather's own.
  static const deepest = 2.0;

  static double _ease(double t) => t * t * (3 - 2 * t);

  /// Where the page is [t] ms into a gather that took over from one that had it [from] in, on a
  /// field that ends [reach] px from the point; null once it has finished. [top] is how far in it
  /// was when it was let go (the lean's last value).
  static GlassGatherFrame? frame(double t, double from, double reach, double top) {
    if (t < lean) {
      final p = t / lean;
      final g = from + (1 - from) * _ease(p) * p;
      return (gather: g, haze: g, front: 0, ring: 0);
    }
    final since = t - lean;
    final k = (since / run).clamp(0.0, 1.0);
    if (k >= 1) return null;
    final g = top * math.pow(math.max(0.0, 1 - since / release), 2);
    final front = (peek + (1 - peek) * (1 - math.pow(1 - k, 2.4))) * reach;
    final ring = math.pow(1 - k, 1.2) * _ease((since / ramp).clamp(0.0, 1.0)) * _ease((since / ringIn).clamp(0.0, 1.0));
    return (gather: g, haze: g, front: front, ring: ring.toDouble());
  }
}

/// One frame of the page: how far in (0–1, up to 2 for a lean), how soft the ring around the
/// point is, where the crest is (px from the point) and how strong.
typedef GlassGatherFrame = ({double gather, double haze, double front, double ring});

/// Loads gather.frag once for the app.
abstract final class _GatherProgram {
  static ui.FragmentProgram? program;
  static Future<ui.FragmentProgram?>? _loading;

  static Future<ui.FragmentProgram?> load() {
    if (!ui.ImageFilter.isShaderFilterSupported) return SynchronousFuture(null);
    return _loading ??= ui.FragmentProgram.fromAsset('packages/liquid_glass_ui/shaders/gather.frag').then(
      (p) => program = p,
      onError: (Object e) {
        debugPrint('[liquid_glass_ui] gather shader failed to load: $e');
        return null;
      },
    );
  }
}

/// The lean alone, for a page that waits on something it was asked for: its caller keeps the
/// time ([GlassPageRipple.leanOf]). No ripple follows unless its caller runs one.
class GlassPageLean {
  GlassPageLean._(this._run);
  final _Run _run;

  /// How far in the page is (0–1 is a gather's own; up to 2 further in still), and how soft the
  /// ring around the point is (as far as the page is in, when left out).
  void lean(double gather, [double? haze]) {
    _run.gather = gather.clamp(0.0, GlassGather.deepest);
    _run.haze = (haze ?? gather).clamp(0.0, 1.0);
    _run.host?._changed();
  }

  /// The crest of the ripple: how far out of the point it is, as a share of the field (0–1), and
  /// how strong (0: none; 1: a gather's own).
  void ripple(double along, double strength) {
    _run.front = along.clamp(0.0, 1.0) * _run.reach;
    _run.ring = strength.clamp(0.0, GlassGather.deepest);
    _run.host?._changed();
  }

  /// Keeps the field to [path] (the host's px), or lets it reach as far as it does (null): a
  /// sweep cuts the lean to what is still ahead of its wave, the old page, as it cuts the page.
  void cut(Path? path) {
    if (identical(path, _run.cut)) return;
    _run.cut = path;
    _run.host?._changed();
  }

  /// The field is taken away at once.
  void end() => _run.host?._end(_run);

  /// Whether the field is still on the page.
  bool get active => _run.host?._running == _run;

  /// Whether the field is kept to a path ([cut]).
  bool get isCut => _run.cut != null;
}

class _Run {
  _Run({required this.point, required this.field, required this.span, required this.hazePx, required this.keep, required this.keepRadius, required this.from, this.timed = true});
  _GlassPageRippleState? host;

  /// The point and the field, in the host's px.
  final Offset point;
  final Rect field;
  final double span, hazePx, from;
  final Rect? keep;
  final double keepRadius;

  /// A gather runs on its own clock; a lean is told.
  final bool timed;
  Duration? began;
  double top = 1;
  double gather = 0, haze = 0, front = 0, ring = 0;

  /// What the field is kept to ([GlassPageLean.cut]); null: all of it.
  Path? cut;

  double get reach => span * GlassGather.reach;
  double get scale => (span / 600).clamp(0.25, 1.0);
}

/// Hosts the page lean and ripple (glass-gather.ts) over [child]: what arrives on a page nobody
/// pressed (a toast) is met by the page itself. For a third of a second the page around the place
/// it lands is drawn in towards that place, softening in a ring around it; then it lets go, and
/// one crest runs outwards and leaves the page flat again.
///
/// ```dart
/// MaterialApp(builder: (context, child) => GlassPageRipple(child: child!))
/// ...
/// final stop = GlassPageRipple.gather(context, globalPoint);
/// ```
///
/// It moves the page painted under it: what is painted over this widget (a toast in a layer of
/// its own above it) is not moved. One run at a time: a second takes over from the first where it
/// had the page. Nothing happens under reduced motion, or where backdrop shaders cannot be drawn
/// (Skia, the web's HTML renderer).
class GlassPageRipple extends StatefulWidget {
  const GlassPageRipple({super.key, required this.child});
  final Widget child;

  /// Gathers the page under the nearest [GlassPageRipple] towards [point] (global px), then lets
  /// it go. [span] (default 420) is the length the field is measured by; [haze] the blur of the
  /// ring around the point (default 16; a toast asks for 40); [keep] a box (global px, corners of
  /// [keepRadius]) left as it is; [above] a line (global px) the field does not reach above.
  /// Returns what ends it at once, or null when nothing was started.
  static VoidCallback? gather(BuildContext context, Offset point, {double? span, double? haze, Rect? keep, double keepRadius = 0, double? above}) {
    final state = context.findAncestorStateOfType<_GlassPageRippleState>();
    final run = state?._start(point, span: span, haze: haze, keep: keep, keepRadius: keepRadius, above: above, timed: true);
    return run == null ? null : () => state!._end(run);
  }

  /// The lean alone, for as long as its caller says and as far ([GlassPageLean]). Starts flat.
  static GlassPageLean? leanOf(BuildContext context, Offset point, {double? span, double? haze, Rect? keep, double keepRadius = 0, double? above}) {
    final state = context.findAncestorStateOfType<_GlassPageRippleState>();
    final run = state?._start(point, span: span, haze: haze, keep: keep, keepRadius: keepRadius, above: above, timed: false);
    return run == null ? null : GlassPageLean._(run);
  }

  /// Whether the page under [context] can lean now: a [GlassPageRipple] above it, motion allowed,
  /// and backdrop shaders.
  static bool canGather(BuildContext context) =>
      context.findAncestorStateOfType<_GlassPageRippleState>() != null &&
      !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) &&
      (ui.ImageFilter.isShaderFilterSupported || debugAssumeShader);

  /// Tests: start runs as if the shader could draw (nothing is drawn).
  @visibleForTesting
  static bool debugAssumeShader = false;

  /// Tests: the frame the page under [context] is at, or null when nothing runs.
  @visibleForTesting
  static GlassGatherFrame? debugFrameOf(BuildContext context) {
    final run = context.findAncestorStateOfType<_GlassPageRippleState>()?._running;
    return run == null ? null : (gather: run.gather, haze: run.haze, front: run.front, ring: run.ring);
  }

  @override
  State<GlassPageRipple> createState() => _GlassPageRippleState();
}

class _GlassPageRippleState extends State<GlassPageRipple> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _field = GlobalKey();
  _Run? _running;

  @override
  void initState() {
    super.initState();
    if (_GatherProgram.program == null) {
      _GatherProgram.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  _Run? _start(Offset global, {double? span, double? haze, Rect? keep, double keepRadius = 0, double? above, required bool timed}) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return null;
    if (!GlassPageRipple.debugAssumeShader && (!ui.ImageFilter.isShaderFilterSupported || _GatherProgram.program == null)) return null;
    final box = _field.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final point = box.globalToLocal(global);
    final s = math.max(120.0, span ?? GlassGather.span);
    final reach = s * GlassGather.reach;
    final top = above == null ? 0.0 : box.globalToLocal(Offset(0, above)).dy.ceilToDouble();
    final field = Rect.fromLTRB(
      math.max(0, (point.dx - reach).floorToDouble()),
      math.max(math.max(0, top), (point.dy - reach).floorToDouble()),
      math.min(box.size.width, (point.dx + reach).ceilToDouble()),
      math.min(box.size.height, (point.dy + reach).ceilToDouble()),
    );
    if (field.width < 8 || field.height < 8) return null;
    // The page takes over from where the last gather had it.
    final from = _running?.gather ?? 0;
    final keepLocal = keep == null ? null : Rect.fromPoints(box.globalToLocal(keep.topLeft), box.globalToLocal(keep.bottomRight));
    final run = _Run(
      point: point,
      field: field,
      span: s,
      hazePx: haze ?? GlassGather.haze,
      keep: keepLocal,
      keepRadius: keepLocal == null ? 0 : math.min(math.min(keepLocal.width, keepLocal.height) / 2, keepRadius),
      from: from,
      timed: timed,
    )..host = this;
    _running = run;
    if (!_ticker.isActive) _ticker.start();
    setState(() {});
    return run;
  }

  void _end(_Run run) {
    run.host = null;
    if (_running != run) return;
    _running = null;
    _ticker.stop();
    if (mounted) setState(() {});
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _tick(Duration elapsed) {
    final run = _running;
    if (run == null) {
      _ticker.stop();
      return;
    }
    if (!run.timed) return;
    run.began ??= elapsed;
    final t = (elapsed - run.began!).inMicroseconds / 1000;
    final f = GlassGather.frame(t, run.from, run.reach, run.top);
    if (f == null) {
      _end(run);
      return;
    }
    if (t < GlassGather.lean) run.top = f.gather;
    run
      ..gather = f.gather
      ..haze = f.haze
      ..front = f.front
      ..ring = f.ring;
    setState(() {});
  }

  @override
  void dispose() {
    _running?.host = null;
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final run = _running;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: _Field(
              key: _field,
              program: _GatherProgram.program,
              run: run,
              gather: run?.gather ?? 0,
              haze: run?.haze ?? 0,
              front: run?.front ?? 0,
              ring: run?.ring ?? 0,
              cut: run?.cut,
              dpr: MediaQuery.devicePixelRatioOf(context),
              // A new size: the field is of the page where it was. It is let go.
              onResize: () {
                final r = _running;
                if (r != null) SchedulerBinding.instance.addPostFrameCallback((_) => _end(r));
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// How far from the point a lean can show at all: the field is drawn only where it moves the page
/// by a fifth of a px or more (glass-gather.ts `shownWithin`).
double _shownWithin(double a, double b, double l, double reach) {
  const shows = 0.19;
  double most(double dist) => dist * a * math.exp(-dist / l) + b * math.exp(-2 * dist / l);
  if (a * l / math.e + b * math.exp(-96 / l) < shows) return 0;
  if (most(reach) >= shows) return reach;
  var lo = math.min(l, reach);
  if (most(lo) < shows) return lo;
  var hi = reach;
  for (var i = 0; i < 24; i++) {
    final mid = (lo + hi) / 2;
    if (most(mid) >= shows) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return hi;
}

class _Field extends LeafRenderObjectWidget {
  const _Field({super.key, required this.program, required this.run, required this.gather, required this.haze, required this.front, required this.ring, required this.cut, required this.dpr, required this.onResize});
  final ui.FragmentProgram? program;
  final Path? cut;
  final VoidCallback onResize;
  final _Run? run;
  final double gather, haze, front, ring, dpr;

  @override
  _RenderField createRenderObject(BuildContext context) => _RenderField()..set(this);

  @override
  void updateRenderObject(BuildContext context, _RenderField r) => r.set(this);
}

class _RenderField extends RenderBox {
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  _Run? _run;
  double _gather = 0, _haze = 0, _front = 0, _ring = 0, _dpr = 1;
  final _clip = LayerHandle<ClipRectLayer>();
  final _cutLayer = LayerHandle<ClipPathLayer>();
  final _layer = LayerHandle<_FieldLayer>();
  Path? _cut;

  void set(_Field w) {
    if (!identical(w.program, _program)) {
      _shader?.dispose();
      _program = w.program;
      _shader = w.program?.fragmentShader();
    }
    _run = w.run;
    _gather = w.gather;
    _haze = w.haze;
    _front = w.front;
    _ring = w.ring;
    _cut = w.cut;
    _dpr = w.dpr;
    _onResize = w.onResize;
    markNeedsPaint();
  }

  VoidCallback? _onResize;

  @override
  void performResize() {
    final old = hasSize ? size : null;
    size = computeDryLayout(constraints);
    if (old != null && old != size) _onResize?.call();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  bool hitTestSelf(Offset position) => false;

  /// How far out of the point this frame shows anything: all of the field while a ripple runs.
  double get _far {
    final run = _run!;
    if (_ring > 0) return run.reach;
    return _shownWithin(_gather.abs() * GlassGather.pull, _haze.abs() * run.hazePx * run.scale, GlassGather.falloff * run.span, run.reach);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final run = _run;
    if (run == null || _shader == null) {
      _clip.layer = null;
      return;
    }
    final far = _far;
    if (far <= 0) {
      _clip.layer = null;
      return;
    }
    // Only as far as it shows (a px to spare), and no further than the field.
    final part = Rect.fromCenter(center: run.point, width: 2 * (far + 1), height: 2 * (far + 1)).intersect(run.field);
    if (part.isEmpty) {
      _clip.layer = null;
      return;
    }
    void field(PaintingContext context, Offset offset) {
      final layer = _layer.layer ??= _FieldLayer(this);
      context.pushLayer(layer, (_, _) {}, offset);
    }

    _clip.layer = context.pushClipRect(true, offset, part, (context, offset) {
      final cut = _cut;
      if (cut == null) {
        _cutLayer.layer = null;
        field(context, offset);
      } else {
        _cutLayer.layer = context.pushClipPath(true, offset, Offset.zero & size, cut, field, oldLayer: _cutLayer.layer);
      }
    }, oldLayer: _clip.layer);
  }

  ui.ImageFilter _filterNow() {
    final run = _run!;
    final s = _shader!;
    final m = getTransformTo(null).storage;
    final pass = glassPassOrigin(_layer.layer!, glassScreenOf(this, _dpr, const Size(1e6, 1e6)));
    final scale = math.sqrt(m[0] * m[0] + m[1] * m[1]);
    final dpr = _dpr * (scale > 0 ? scale : 1);
    final origin = Offset(m[12], m[13]) * _dpr + run.field.topLeft * dpr;
    var i = 2; // uSize is set by the engine; the texture is a sampler.
    void put(double a, double b, double c, double d) {
      s.setFloat(i++, a);
      s.setFloat(i++, b);
      s.setFloat(i++, c);
      s.setFloat(i++, d);
    }

    final o = run.point - run.field.topLeft;
    put(pass.dx, pass.dy, origin.dx, origin.dy);
    put(dpr, run.field.width, run.field.height, run.span);
    put(o.dx, o.dy, run.reach, run.scale);
    put(_gather, _haze, _front, 0.5 * run.reach / math.sqrt(GlassGather.tight));
    put(_ring, GlassGather.pull, GlassGather.falloff, GlassGather.split);
    put(run.hazePx, GlassGather.crest, GlassGather.trough, GlassGather.wake);
    final keep = run.keep;
    if (keep == null) {
      put(0, 0, 0, 0);
    } else {
      final c = keep.center - run.field.topLeft;
      put(c.dx, c.dy, keep.width / 2, keep.height / 2);
    }
    put(run.keepRadius, 0, 0, 0);
    return ui.ImageFilter.shader(s);
  }

  @override
  void dispose() {
    _clip.layer = null;
    _cutLayer.layer = null;
    _layer.layer = null;
    _shader?.dispose();
    super.dispose();
  }
}

class _FieldLayer extends ContainerLayer with GlassBackdropLayer {
  _FieldLayer(this.field);
  final _RenderField field;

  @override
  String get glassKind => 'ripple';

  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    final ui.ImageFilter filter = field.attached && field._run != null && field._shader != null ? field._filterNow() : ui.ImageFilter.blur();
    engineLayer = builder.pushBackdropFilter(filter, oldLayer: engineLayer as ui.BackdropFilterEngineLayer?);
    addChildrenToScene(builder);
    builder.pop();
  }
}
