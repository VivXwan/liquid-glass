import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'adaptive_quality.dart';
import 'glass_lens.dart';
import '../glass_backdrop_group.dart';
import '../glass_painted.dart';
import '../glass_theme.dart';
import 'glass_neighbours.dart';

/// Draws one glass canvas: the lens shader run over the backdrop, inside its own bounds, or
/// painted from the picture of a [GlassPaintedBackground] it is in.
///
/// The canvas fills the box it is given; [lens] says where the glass lies in it.
class GlassCanvas extends LeafRenderObjectWidget {
  const GlassCanvas({super.key, required this.program, required this.lens, this.cohesive = false, this.shareBackdrop = false, this.frost = 0, this.live = false});

  final ui.FragmentProgram program;
  final GlassLens lens;

  /// A button's glass: it melts into other buttons' glass within reach (COHESION).
  final bool cohesive;

  /// Reads the backdrop of the [GlassBackdropGroup] it is in, if any, rather than its own: only for
  /// glass with nothing of its own painted beneath it (see [GlassBackdropGroup]).
  final bool shareBackdrop;

  /// The blur (logical px) of the frost pass beneath the glass, if it has one: painted, the glass
  /// reads the picture blurred so.
  final double frost;

  /// Always run over the screen, even in a [GlassPaintedBackground]: for glass that bends what its
  /// own widget paints beneath it (a badge's colour and text, the labels under a tab bar's lens),
  /// which a picture of the page has not got.
  final bool live;

  @override
  RenderGlassCanvas createRenderObject(BuildContext context) => RenderGlassCanvas(program, lens, MediaQuery.devicePixelRatioOf(context))
    ..cohesive = cohesive
    ..backdropId = shareBackdrop ? GlassBackdropGroup.idOf(context) : null
    ..quality = GlassTheme.of(context).quality
    ..picture = live ? null : glassPictureOf(context)
    ..frost = frost;

  @override
  void updateRenderObject(BuildContext context, RenderGlassCanvas renderObject) {
    renderObject
      ..program = program
      ..lens = lens
      ..cohesive = cohesive
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context)
      ..backdropId = shareBackdrop ? GlassBackdropGroup.idOf(context) : null
      ..quality = GlassTheme.of(context).quality
      ..picture = live ? null : glassPictureOf(context)
      ..frost = frost;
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
    _stale = true;
    markNeedsPaint();
  }

  /// The uniforms must be written again whatever else has changed (the quality has).
  bool _stale = true;

  void _watch() {
    GlassAdaptiveQuality.add();
    GlassAdaptiveQuality.low.addListener(_qualityChanged);
  }

  void _unwatch() {
    GlassAdaptiveQuality.low.removeListener(_qualityChanged);
    GlassAdaptiveQuality.remove();
  }

  /// The picture of the page this glass is painted from, if it is painted ([GlassPaintedBackground]).
  GlassBackgroundPicture? get picture => _picture;
  GlassBackgroundPicture? _picture;
  set picture(GlassBackgroundPicture? value) {
    if (identical(value, _picture)) return;
    if (attached) _picture?.removeListener(markNeedsPaint);
    _picture = value;
    if (attached) _picture?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  /// The blur of the frost beneath the glass (logical px): painted, the picture is read so blurred.
  double frost = 0;

  /// The glass this canvas draws, as last given.
  GlassLens get lens => _lens;

  GlassNeighbours? _group;

  /// What this glass and what sits on it hang from (see [GlassHostBox]).
  RenderObject? get host => _host;
  RenderObject? _host;

  /// Whether this glass is in the scene being built (its layer is in the tree).
  bool get inScene => attached && ((_layer.layer?.attached ?? false) || (_painted.layer?.attached ?? false));

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    if (_quality == GlassQuality.adaptive) _watch();
    _picture?.addListener(markNeedsPaint);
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
    _picture?.removeListener(markNeedsPaint);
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
  final LayerHandle<_PaintedGlassLayer> _painted = LayerHandle<_PaintedGlassLayer>();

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
    if (!GlassStats.drawGlass) {
      _clip.layer = null;
      _painted.layer = null;
      return;
    }
    if (_picture?.image != null) {
      _clip.layer = null;
      final layer = _painted.layer ??= _PaintedGlassLayer(this);
      layer.at = offset;
      context.addLayer(layer);
      return;
    }
    _painted.layer = null;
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
    final pass = glassPassOrigin(_layer.layer!, glassScreenOf(this, _dpr, const ui.Size(1e6, 1e6)));
    final same = _writeUniforms(m, pass);
    if (!same || _filter == null) _filter = ui.ImageFilter.shader(_shader);
    if (sw != null) GlassStats.record(sw.elapsedMicroseconds, reused: same);
    return _filter!;
  }

  /// The painted glass for this frame (see [_filterNow]).
  ///
  /// Painted glass reads a still picture of the page, so what it looks like depends only on its
  /// own look and where it lies over that picture. It is drawn once into an image (baked) and the
  /// image is drawn after that: scrolling costs a picture of one image, not the shader over every
  /// pixel. While its look changes from frame to frame (a press, a slide), the shader is run
  /// directly; once it holds still for a frame, it is baked. Come to rest more than [_bakeDrift]
  /// logical px from where it was baked, it is baked again there, at most [_bakesPerFrame] glasses
  /// a frame: the picture under it is soft enough that until then the old bake does.
  ui.Picture? _paintedNow(Offset at) {
    final image = _picture?.image;
    if (image == null) return null;
    final source = frost > 0 ? _picture!.blurred(frost * _dpr) ?? image : image;
    final m = getTransformTo(null).storage;
    final s = math.sqrt(m[0] * m[0] + m[1] * m[1]);
    final scale = _dpr * (s > 0 ? s : 1);
    final group = _group;
    final around = group?.of(this);
    group?.added(this);
    final near = around?.near ?? const <double>[];
    final late = around?.late ?? const <double>[];
    // Baked glass costs nothing a frame, so it is drawn at full quality: GlassQuality.adaptive's
    // turn to low while frames run late would bake every glass again, and make frames late.
    final low = _quality == GlassQuality.low;
    final look = _lens.uniforms(origin: Offset.zero, dpr: scale, near: near, late: late, low: low, paint: (scale: 1, at: Offset.zero));
    final screen = Offset(m[12], m[13]);
    // The look holds all the quality says (only GlassQuality.low counts here), so a turn of
    // GlassQuality.adaptive, which marks every glass stale, does not bake every glass again.
    final steady = identical(source, _lookFrom) && _sameLook(look, _look);
    if (GlassStats.bakeLog && !steady && _look != null) {
      final changed = <String>[];
      if (!identical(source, _lookFrom)) changed.add('picture');
      final last = _look!;
      for (var i = 0; i < look.length && i < last.length && changed.length < 6; i++) {
        if ((look[i] - last[i]).abs() > 1e-3 * math.max(1.0, look[i].abs())) changed.add('u$i ${last[i]}→${look[i]}');
      }
      debugPrint('[bake] ${identityHashCode(this)} ${size.width.round()}x${size.height.round()} changed: ${changed.join(', ')}');
    }
    _look = look;
    _lookFrom = source;
    _stale = false;
    _filterLens = null;

    final baked = _baked;
    // At rest: where it was for [_restAfter]. A frame can come between two moves of a finger, so
    // one frame in place is not rest.
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (screen != _lastScreen) _movedAt = now;
    _lastScreen = screen;
    final still = now - _movedAt >= _restAfter;
    // Off the screen there is nothing to see: it is baked once it comes back on.
    final view = glassScreenOf(this, 1, const Size(1e6, 1e6));
    final visible = (screen & size * (s > 0 ? s : 1)).overlaps(Offset.zero & view);
    if (steady && baked != null && _bakedScale == scale) {
      // Moving (a scroll), the image goes along as it is: baking again on the way costs as much
      // as drawing the glass live. Once it holds still, it is baked again where it came to rest.
      final drift = (screen - _bakedAt!).distance;
      if (drift > _bakeDrift && visible && _mayBake(still)) return _bake(source, screen, scale, near, late, at);
      if (_paintedPicture != null && _paintedAt == at && identical(_paintedFrom, baked)) return _paintedPicture;
      return _drawBaked(at);
    }
    if (steady && visible && _mayBake(true)) return _bake(source, screen, scale, near, late, at);

    // Changing (or the bake budget is spent): the shader, run straight onto the screen.
    _dropBake();
    _lens.write(_shader, origin: screen * _dpr, pass: _picture!.origin, dpr: scale, near: near, late: late, low: low, paint: (scale: scale, at: at));
    _shader
      ..setFloat(0, source.width.toDouble())
      ..setFloat(1, source.height.toDouble())
      ..setImageSampler(0, source);
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(at & size, ui.Paint()..shader = _shader);
    _paintedPicture?.dispose();
    _paintedFrom = null;
    _paintedAt = at;
    return _paintedPicture = recorder.endRecording();
  }

  /// How far (logical px) baked glass may move over the page before it is baked again where it is.
  static const _bakeDrift = 160.0;

  /// How long a glass must stay in place to be at rest, and baked again where it is.
  static const _restAfter = Duration(milliseconds: 150);

  /// How many glasses may be baked in one frame.
  static const _bakesPerFrame = 1;
  static Duration? _bakeFrame;
  static int _bakesThisFrame = 0;

  /// Whether a glass may be baked this frame; [still]: it is where it was last frame. One that is
  /// moving waits, but asks for a frame, so it is baked once it stops even if nothing else moves.
  static bool _mayBake(bool still) {
    if (!still) {
      SchedulerBinding.instance.scheduleFrame();
      return false;
    }
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (now != _bakeFrame) {
      _bakeFrame = now;
      _bakesThisFrame = 0;
    }
    if (_bakesThisFrame >= _bakesPerFrame) {
      // The rest wait for the next frame: ask for one, so they are baked even if nothing moves.
      SchedulerBinding.instance.scheduleFrame();
      return false;
    }
    _bakesThisFrame++;
    return true;
  }

  ui.Picture _bake(ui.Image source, Offset screen, double scale, List<double> near, List<double> late, Offset at) {
    if (GlassStats.bakeLog) {
      debugPrint('[bake] ${identityHashCode(this)} ${size.width.round()}x${size.height.round()} baked ${_baked == null ? 'first' : 'moved'}');
    }
    final w = math.max(1, (size.width * scale).ceil());
    final h = math.max(1, (size.height * scale).ceil());
    _lens.write(_shader, origin: screen * _dpr, pass: _picture!.origin, dpr: scale, near: near, late: late, low: _quality == GlassQuality.low, paint: (scale: 1, at: Offset.zero));
    _shader
      ..setFloat(0, source.width.toDouble())
      ..setFloat(1, source.height.toDouble())
      ..setImageSampler(0, source);
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), ui.Paint()..shader = _shader);
    final picture = recorder.endRecording();
    _dropBake();
    _baked = picture.toImageSync(w, h);
    picture.dispose();
    _bakedAt = screen;
    _bakedScale = scale;
    if (GlassStats.enabled || kProfileMode || kDebugMode) GlassStats.bakes++;
    return _drawBaked(at);
  }

  ui.Picture _drawBaked(Offset at) {
    final baked = _baked!;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      baked,
      Rect.fromLTWH(0, 0, baked.width.toDouble(), baked.height.toDouble()),
      at & Size(baked.width / _bakedScale, baked.height / _bakedScale),
      ui.Paint()..filterQuality = ui.FilterQuality.low,
    );
    _paintedPicture?.dispose();
    _paintedFrom = baked;
    _paintedAt = at;
    return _paintedPicture = recorder.endRecording();
  }

  void _dropBake() {
    _baked?.dispose();
    _baked = null;
  }

  /// Whether two looks are the same, but for rounding: what the look holds of other glass is
  /// worked out from where each lies on screen, and differs in its last digits as they scroll.
  static bool _sameLook(Float32List a, Float32List? b) {
    if (b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final d = (a[i] - b[i]).abs();
      if (d > 1e-3 * math.max(1.0, a[i].abs())) return false;
    }
    return true;
  }

  ui.Picture? _paintedPicture;
  ui.Image? _paintedFrom;
  Offset? _paintedAt;
  Float32List? _look;
  ui.Image? _lookFrom;
  ui.Image? _baked;
  Offset? _bakedAt;
  Offset? _lastScreen;
  Duration _movedAt = Duration.zero;
  double _bakedScale = 1;

  /// Writes the shader's uniforms for where the glass is now and what lies around it, unless they
  /// are as last written: whether they were.
  bool _writeUniforms(Float64List m, ui.Offset pass) {
    final key = _placed;
    final group = _group;
    final around = group?.of(this);
    group?.added(this);
    final near = around?.near ?? const <double>[];
    final late = around?.late ?? const <double>[];
    final same = !GlassStats.noCache &&
        !_stale &&
        size == _filterSize &&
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
      _stale = false;
      _filterSize = size;
      final scale = math.sqrt(m[0] * m[0] + m[1] * m[1]);
      _lens.write(_shader, origin: Offset(m[12], m[13]) * _dpr, pass: pass, dpr: _dpr * (scale > 0 ? scale : 1), near: near, late: late, low: low);
    }
    return same;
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
  Size? _filterSize;
  final Float64List _placed = Float64List(6);

  @override
  void dispose() {
    _layer.layer = null;
    _clip.layer = null;
    _painted.layer = null;
    _paintedPicture?.dispose();
    _dropBake();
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

/// Where [local] (left out: the centre) of [o] lies on screen, or null when [o] is not a laid-out
/// box or anything it lies in has not been laid out yet. Glass asks while it builds, when a list's
/// new item, or a box just moved under new parents, has no place yet: [RenderBox.localToGlobal]
/// would throw there.
ui.Offset? glassOnScreen(RenderObject? o, [ui.Offset? local]) {
  if (o is! RenderBox || !o.attached) return null;
  for (RenderObject? r = o; r != null; r = r.parent) {
    if (r is RenderBox && !r.hasSize) return null;
    final data = r.parentData;
    if (data is SliverMultiBoxAdaptorParentData && data.layoutOffset == null) return null;
  }
  return o.localToGlobal(local ?? o.size.center(ui.Offset.zero));
}

/// The way the cursor light comes from for glass at [local] (left out: the centre) of [o]: the
/// angle [pointer] lies at from there, in half-degree steps (fine enough to look smooth, coarse
/// enough that a small move draws nothing new). Straight up without a pointer, with one on that
/// point, or while [o] has no place on screen yet ([glassOnScreen]).
double glassLightAim(ui.Offset? pointer, RenderObject? o, [ui.Offset? local]) {
  final at = pointer == null ? null : glassOnScreen(o, local);
  if (pointer == null || at == null) return -math.pi / 2;
  final d = pointer - at;
  if (d.distance <= 0.5) return -math.pi / 2;
  return (math.atan2(d.dy, d.dx) * (360 / math.pi)).roundToDouble() * math.pi / 360;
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
class _GlassLayer extends ContainerLayer with GlassBackdropLayer {
  _GlassLayer(this.glass);

  final RenderGlassCanvas glass;

  @override
  String get glassKind => 'glass';

  @override
  RenderBox? get glassBox => glass.attached ? glass : null;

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

/// A glass painted from its page's picture ([GlassPaintedBackground]): a picture worked out as the
/// scene is built, as [_GlassLayer]'s filter is, for a glass that moves without painting again.
class _PaintedGlassLayer extends ContainerLayer with GlassBackdropLayer {
  _PaintedGlassLayer(this.glass);

  final RenderGlassCanvas glass;

  /// The canvas's top-left in this layer's coordinates.
  Offset at = Offset.zero;

  @override
  String get glassKind => 'painted';

  @override
  RenderBox? get glassBox => glass.attached ? glass : null;

  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    final picture = glass.attached ? glass._paintedNow(at) : null;
    if (picture != null) builder.addPicture(Offset.zero, picture);
  }
}

/// For profiling. The glass's own per-frame CPU cost: build with --dart-define=GLASS_STATS=true
/// (and GLASS_NOCACHE=true to turn off the reuse of unchanged filters); compiled out otherwise.
/// And switches that leave the glass or its shadows undrawn ([drawGlass], [drawShadows]), to see
/// what of a frame's drawing they are.
abstract final class GlassStats {
  static const enabled = bool.fromEnvironment('GLASS_STATS');
  static const noCache = bool.fromEnvironment('GLASS_NOCACHE');

  /// Print why each painted glass is baked, or stops being steady (GLASS_BAKE_LOG=true).
  static const bakeLog = bool.fromEnvironment('GLASS_BAKE_LOG');
  static int calls = 0, reused = 0, micros = 0;

  /// Painted glasses drawn into an image so far (see [RenderGlassCanvas]).
  static int bakes = 0;

  /// For telling what a frame's drawing costs, at run time: whether glass surfaces (cards, buttons,
  /// fields, the dock; switches' and sliders' caps) are drawn at all. What sits on them still is.
  /// Every glass is repainted when it changes.
  static bool get drawGlass => _drawGlass;
  static set drawGlass(bool value) {
    if (value == _drawGlass) return;
    _drawGlass = value;
    _repaintAll();
  }

  /// As [drawGlass], for the soft shadows cast under cards, dialogs and sheets ([OuterShadow]).
  static bool get drawShadows => _drawShadows;
  static set drawShadows(bool value) {
    if (value == _drawShadows) return;
    _drawShadows = value;
    _repaintAll();
  }

  static bool _drawGlass = true, _drawShadows = true;

  static void _repaintAll() {
    void visit(RenderObject o) {
      o.markNeedsPaint();
      o.visitChildren(visit);
    }

    for (final view in RendererBinding.instance.renderViews) {
      visit(view);
    }
  }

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

  /// The backdrop passes in the layer tree under [root], by kind: each glass ('glass'), switch or
  /// slider cap ('control'), vibrant text and page ripple, and Flutter's own backdrop filters
  /// ('blur': the frost beneath frosted glass, plainly drawn glass, the app's own). Each is a pass
  /// of its own on the GPU: the frame so far is set aside, read and drawn on again.
  ///
  /// With [screen] (logical px), glass and caps that lie on it are also counted, as
  /// 'glass on screen', and the share of the screen their canvases cover summed, in hundredths, as
  /// 'glass cover %' (the pass's shader runs over its canvas; one off screen costs next to nothing).
  static Map<String, int> backdropsUnder(Layer root, {Rect? screen}) {
    final out = <String, int>{};
    var cover = 0.0;
    void visit(Layer layer) {
      final kind = layer is GlassBackdropLayer ? layer.glassKind : (layer is BackdropFilterLayer ? 'blur' : null);
      if (kind != null) out[kind] = (out[kind] ?? 0) + 1;
      final box = layer is GlassBackdropLayer ? layer.glassBox : null;
      if (screen != null && box != null && box.hasSize) {
        final seen = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size).intersect(screen);
        if (seen.width > 0 && seen.height > 0) {
          out['glass on screen'] = (out['glass on screen'] ?? 0) + 1;
          cover += seen.width * seen.height / (screen.width * screen.height);
        }
      }
      if (layer is ContainerLayer) {
        for (Layer? child = layer.firstChild; child != null; child = child.nextSibling) {
          visit(child);
        }
      }
    }

    visit(root);
    if (screen != null) out['glass cover %'] = (cover * 100).round();
    return out;
  }
}

/// A layer of the package's that adds a backdrop filter to the scene ([GlassStats.backdropsUnder]).
mixin GlassBackdropLayer on ContainerLayer {
  String get glassKind;

  /// The box whose canvas the pass draws, for telling where it is on screen.
  RenderBox? get glassBox => null;
}
