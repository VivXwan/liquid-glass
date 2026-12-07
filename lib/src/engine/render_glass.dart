import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'adaptive_quality.dart';
import 'glass_lens.dart';
import '../glass_backdrop_group.dart';
import '../glass_theme.dart';
import 'glass_neighbours.dart';

/// Draws one glass canvas: the lens shader run over the backdrop, inside its own bounds.
///
/// The canvas fills the box it is given; [lens] says where the glass lies in it.
class GlassCanvas extends LeafRenderObjectWidget {
  const GlassCanvas({super.key, required this.program, required this.lens, this.cohesive = false});

  final ui.FragmentProgram program;
  final GlassLens lens;

  /// A button's glass: it melts into other buttons' glass within reach (COHESION).
  final bool cohesive;

  @override
  RenderGlassCanvas createRenderObject(BuildContext context) => RenderGlassCanvas(program, lens, MediaQuery.devicePixelRatioOf(context))
    ..cohesive = cohesive
    ..backdropId = GlassBackdropGroup.idOf(context)
    ..quality = GlassTheme.of(context).quality;

  @override
  void updateRenderObject(BuildContext context, RenderGlassCanvas renderObject) {
    renderObject
      ..program = program
      ..lens = lens
      ..cohesive = cohesive
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context)
      ..backdropId = GlassBackdropGroup.idOf(context)
      ..quality = GlassTheme.of(context).quality;
  }
}

class RenderGlassCanvas extends RenderBox {
  RenderGlassCanvas(this._program, this._lens, this._dpr) : _shader = _program.fragmentShader();

  /// A button's glass: it melts into other buttons' glass within reach.
  bool cohesive = false;

  /// The backdrop this glass shares with the rest of its [GlassBackdropGroup], if it is in one.
  int? get backdropId => _backdropId;
  int? _backdropId;
  set backdropId(int? value) {
    if (value == _backdropId) return;
    _backdropId = value;
    markNeedsPaint();
  }

  /// The quality it is drawn at ([GlassTheme.quality]).
  GlassQuality get quality => _quality;
  GlassQuality _quality = GlassQuality.full;
  set quality(GlassQuality value) {
    if (value == _quality) return;
    if (attached && _quality == GlassQuality.adaptive) _unwatch();
    _quality = value;
    if (attached && value == GlassQuality.adaptive) _watch();
    _qualityChanged();
  }

  /// Drawn low now: at [GlassQuality.low], or adaptive while frames run late.
  bool get low => _quality == GlassQuality.low || (_quality == GlassQuality.adaptive && GlassAdaptiveQuality.low.value);

  void _qualityChanged() {
    _filter = null;
    markNeedsPaint();
  }

  void _watch() {
    GlassAdaptiveQuality.add();
    GlassAdaptiveQuality.low.addListener(_qualityChanged);
  }

  void _unwatch() {
    GlassAdaptiveQuality.low.removeListener(_qualityChanged);
    GlassAdaptiveQuality.remove();
  }

  /// The glass this canvas draws, as last given.
  GlassLens get lens => _lens;

  GlassNeighbours? _group;

  /// What this glass and what sits on it hang from (see [GlassHostBox]).
  RenderObject? get host => _host;
  RenderObject? _host;

  /// Whether this glass is in the scene being built (its layer is in the tree).
  bool get inScene => attached && (_layer.layer?.attached ?? false);

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    if (_quality == GlassQuality.adaptive) _watch();
    _group = RenderGlassGroup.of(this)?..add(this);
    _host = null;
    for (RenderObject? o = parent; o != null; o = o.parent) {
      if (o is GlassHostBox) {
        _host = o;
        break;
      }
    }
  }

  @override
  void detach() {
    if (_quality == GlassQuality.adaptive) _unwatch();
    _group?.remove(this);
    _group = null;
    _host = null;
    super.detach();
  }

  ui.FragmentProgram _program;

  double _dpr;
  set devicePixelRatio(double value) {
    if (value == _dpr) return;
    _dpr = value;
    markNeedsPaint();
  }

  ui.FragmentShader _shader;
  set program(ui.FragmentProgram value) {
    if (identical(value, _program)) return;
    _program = value;
    _shader.dispose();
    _shader = value.fragmentShader();
    markNeedsPaint();
  }

  GlassLens _lens;
  set lens(GlassLens value) {
    if (identical(value, _lens)) return;
    _lens = value;
    markNeedsPaint();
  }

  final LayerHandle<_GlassLayer> _layer = LayerHandle<_GlassLayer>();
  final LayerHandle<ClipRectLayer> _clip = LayerHandle<ClipRectLayer>();

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  bool hitTestSelf(Offset position) => false;

  @override
  void paint(PaintingContext context, Offset offset) {
    _clip.layer = context.pushClipRect(true, offset, Offset.zero & size, (context, offset) {
      final layer = _layer.layer ??= _GlassLayer(this);
      context.pushLayer(layer, (_, _) {}, offset);
    }, oldLayer: _clip.layer);
  }

  /// The filter for this frame, worked out as the scene is built rather than when the glass was
  /// painted: a cached layer (a ListView item, a RepaintBoundary) moves without painting again,
  /// and the glass must read the backdrop where it is now. When neither the glass nor where it
  /// lies has changed since the last frame, the last filter is handed back as it was.
  ui.ImageFilter _filterNow() {
    final sw = GlassStats.enabled ? (Stopwatch()..start()) : null;
    final m = getTransformTo(null).storage;
    // The canvas's top-left on screen and its scale there are all of the transform the glass
    // reads (a rotation is drawn as if there were none): m[0], m[1] and the translation.
    final key = _placed;
    final pass = glassPassOrigin(_layer.layer!, glassScreenOf(this, _dpr, const ui.Size(1e6, 1e6)));
    final group = _group;
    final around = group?.of(this);
    group?.added(this);
    final near = around?.near ?? const <double>[];
    final late = around?.late ?? const <double>[];
    final same = !GlassStats.noCache &&
        _filter != null &&
        _sameList(near, _filterNear) &&
        _sameList(late, _filterLate) &&
        identical(_filterLens, _lens) &&
        _filterDpr == _dpr &&
        key[0] == m[0] &&
        key[1] == m[1] &&
        key[2] == m[12] &&
        key[3] == m[13] &&
        key[4] == pass.dx &&
        key[5] == pass.dy;
    if (!same) {
      key[0] = m[0];
      key[1] = m[1];
      key[2] = m[12];
      key[3] = m[13];
      key[4] = pass.dx;
      key[5] = pass.dy;
      _filterLens = _lens;
      _filterDpr = _dpr;
      _filterNear = near;
      _filterLate = late;
      final scale = math.sqrt(m[0] * m[0] + m[1] * m[1]);
      _lens.write(_shader, origin: Offset(m[12], m[13]) * _dpr, pass: pass, dpr: _dpr * (scale > 0 ? scale : 1), near: near, late: late, low: low);
      _filter = ui.ImageFilter.shader(_shader);
    }
    if (sw != null) GlassStats.record(sw.elapsedMicroseconds, reused: same);
    return _filter!;
  }

  static bool _sameList(List<double> a, List<double> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  ui.ImageFilter? _filter;
  GlassLens? _filterLens;
  List<double> _filterNear = const [];
  List<double> _filterLate = const [];
  double? _filterDpr;
  final Float64List _placed = Float64List(6);

  @override
  void dispose() {
    _layer.layer = null;
    _clip.layer = null;
    _shader.dispose();
    super.dispose();
  }
}

/// Where Impeller puts the top-left of a backdrop filter's own pass, on screen (physical px), for
/// a filter whose layer is [layer]: its clip, cut by every clip above it and by the screen
/// ([screen], physical px), with the corner rounded down as Impeller rounds a layer's texture out.
///
/// The glass's shader tells from this where it is on screen. FlutterFragCoord alone cannot: it
/// counts from the corner of the pass the glass is drawn over, which is the screen's only when no
/// layer of its own (an Opacity, a ShaderMask, Android's stretching overscroll) encloses the glass.
ui.Offset glassPassOrigin(Layer layer, ui.Size screen) {
  final chain = <Layer>[];
  for (Layer? l = layer; l != null; l = l.parent) {
    chain.add(l);
  }
  var clip = ui.Offset.zero & screen;
  final t = Matrix4.identity();
  for (var i = chain.length - 1; i > 0; i--) {
    final l = chain[i];
    final Rect? bounds = switch (l) {
      ClipRectLayer(:final clipRect?, :final clipBehavior) when clipBehavior != Clip.none => clipRect,
      ClipRRectLayer(:final clipRRect?, :final clipBehavior) when clipBehavior != Clip.none => clipRRect.outerRect,
      ClipRSuperellipseLayer(:final clipRSuperellipse?, :final clipBehavior) when clipBehavior != Clip.none => clipRSuperellipse.outerRect,
      ClipPathLayer(:final clipPath?, :final clipBehavior) when clipBehavior != Clip.none => clipPath.getBounds(),
      _ => null,
    };
    if (bounds != null) clip = clip.intersect(MatrixUtils.transformRect(t, bounds));
    if (l is ContainerLayer) l.applyTransform(chain[i - 1], t);
  }
  if (clip.isEmpty) return ui.Offset.zero;
  return ui.Offset(clip.left.floorToDouble(), clip.top.floorToDouble());
}

/// The screen a render object is drawn on, in physical px (its view's size), or [fallback].
ui.Size glassScreenOf(RenderObject o, double dpr, ui.Size fallback) {
  RenderObject root = o;
  while (root.parent != null) {
    root = root.parent!;
  }
  return root is RenderView ? root.size * dpr : fallback;
}

/// A backdrop filter layer that asks its glass for the filter every time the scene is built.
class _GlassLayer extends ContainerLayer {
  _GlassLayer(this.glass);

  final RenderGlassCanvas glass;

  // Rebuilt into every frame, so its ancestors are too: they are cheap to add, and a retained
  // subtree would keep a filter worked out for where the glass used to be.
  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    final ui.ImageFilter filter = glass.attached ? glass._filterNow() : ui.ImageFilter.blur();
    engineLayer = builder.pushBackdropFilter(filter, oldLayer: engineLayer as ui.BackdropFilterEngineLayer?, backdropId: glass._backdropId);
    addChildrenToScene(builder);
    builder.pop();
  }
}

/// The glass's own per-frame CPU cost, for profiling: build with --dart-define=GLASS_STATS=true
/// (and GLASS_NOCACHE=true to turn off the reuse of unchanged filters). Compiled out otherwise.
abstract final class GlassStats {
  static const enabled = bool.fromEnvironment('GLASS_STATS');
  static const noCache = bool.fromEnvironment('GLASS_NOCACHE');
  static int calls = 0, reused = 0, micros = 0;

  /// For captures that count frames: every frame moves the glass on by this many seconds,
  /// whatever the clock says (null: real time).
  static double? debugFrameDt;

  /// The seconds a frame moves the glass on, from [last] to [now] (engine.ts `frame`): real time,
  /// a 60th of a second on the first frame, a 30th at most.
  static double frameDt(Duration last, Duration now) =>
      debugFrameDt ?? (last == Duration.zero ? 1 / 60 : math.min((now - last).inMicroseconds / 1e6, 1 / 30));
  static void record(int us, {required bool reused}) {
    calls++;
    micros += us;
    if (reused) GlassStats.reused++;
  }
}
