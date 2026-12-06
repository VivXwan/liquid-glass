import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'glass_lens.dart';

/// Draws one glass canvas: the lens shader run over the backdrop, inside its own bounds.
///
/// The canvas fills the box it is given; [lens] says where the glass lies in it.
class GlassCanvas extends LeafRenderObjectWidget {
  const GlassCanvas({super.key, required this.program, required this.lens});

  final ui.FragmentProgram program;
  final GlassLens lens;

  @override
  RenderGlassCanvas createRenderObject(BuildContext context) =>
      RenderGlassCanvas(program, lens, MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderGlassCanvas renderObject) {
    renderObject
      ..program = program
      ..lens = lens
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
  }
}

class RenderGlassCanvas extends RenderBox {
  RenderGlassCanvas(this._program, this._lens, this._dpr) : _shader = _program.fragmentShader();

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
    final same = !GlassStats.noCache &&
        _filter != null &&
        identical(_filterLens, _lens) &&
        _filterDpr == _dpr &&
        key[0] == m[0] &&
        key[1] == m[1] &&
        key[2] == m[12] &&
        key[3] == m[13];
    if (!same) {
      key[0] = m[0];
      key[1] = m[1];
      key[2] = m[12];
      key[3] = m[13];
      _filterLens = _lens;
      _filterDpr = _dpr;
      final scale = math.sqrt(m[0] * m[0] + m[1] * m[1]);
      _lens.write(_shader, origin: Offset(m[12], m[13]) * _dpr, dpr: _dpr * (scale > 0 ? scale : 1));
      _filter = ui.ImageFilter.shader(_shader);
    }
    if (sw != null) GlassStats.record(sw.elapsedMicroseconds, reused: same);
    return _filter!;
  }

  ui.ImageFilter? _filter;
  GlassLens? _filterLens;
  double? _filterDpr;
  final Float64List _placed = Float64List(4);

  @override
  void dispose() {
    _layer.layer = null;
    _clip.layer = null;
    _shader.dispose();
    super.dispose();
  }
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
    engineLayer = builder.pushBackdropFilter(filter, oldLayer: engineLayer as ui.BackdropFilterEngineLayer?);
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
  static void record(int us, {required bool reused}) {
    calls++;
    micros += us;
    if (reused) GlassStats.reused++;
  }
}
