import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'constants.dart';
import 'glass_lens.dart';
import 'render_glass.dart';
import 'spring.dart';

/// The render object a glass and what sits on it hang from (GlassLayer's own box): a glass
/// never melts into glass it sits inside, and that is told by these.
mixin GlassHostBox on RenderObject {}

/// Every glass in one group (a [GlassGroup], or the app's top [GlassScope]) and how each relates
/// to the others, worked out as the scene is built (engine.ts `cohere` and MIRROR):
///
///  * Buttons within reach of each other melt into one body (COHESION): each glass's shader
///    takes up to four of them, nearest first ([nearStride] numbers each).
///  * The rim of clear glass mirrors what lies around it. What was painted before it is in the
///    backdrop already; glass painted after it is not, so it is handed over as its body and its
///    colour, up to four, nearest first ([lateStride] numbers each).
///
/// Paint order is told by the order the glass layers are added to the scene: a scene starts with
/// [startScene] (the group's own layer, above every glass in it), and a glass not yet added when
/// another is is painted after it.
class GlassNeighbours {
  final List<RenderGlassCanvas> _members = [];
  int _scene = 0;
  final Map<RenderGlassCanvas, int> _added = {};
  final Map<RenderGlassCanvas, _Placed?> _placed = {};

  void add(RenderGlassCanvas glass) => _members.add(glass);

  void remove(RenderGlassCanvas glass) {
    _members.remove(glass);
    _added.remove(glass);
    _placed.remove(glass);
  }

  /// A scene is being built: where each glass is, and which were added, is read afresh.
  void startScene() {
    _scene++;
    _placed.clear();
  }

  /// [glass] is being added to the scene now: every glass added after it is painted over it.
  void added(RenderGlassCanvas glass) => _added[glass] = _scene;

  bool _addedNow(RenderGlassCanvas glass) => _added[glass] == _scene;

  _Placed? _place(RenderGlassCanvas glass) => _placed.putIfAbsent(glass, () => _Placed.of(glass));

  /// What [a]'s shader takes for the glass around it this frame: the glass it melts into, and
  /// the glass painted after it that its rim mirrors. Both empty when there is none.
  ({List<double> near, List<double> late}) of(RenderGlassCanvas a) {
    final at = _place(a);
    if (at == null || _members.length < 2) return (near: const [], late: const []);
    final lens = a.lens;
    final melts = a.cohesive && Cohesion.on;
    final mirrors = lens.mirror > 0;
    if (!melts && !mirrors) return (near: const [], late: const []);

    final found = <({_Placed b, double gap, double k, double join})>[];
    final later = <({_Placed b, double gap})>[];
    // How far past its canvas the rim looks, on screen.
    final reach = lens.mirrorReach * at.g;
    // Glass painted from a picture of the page (GlassPaintedBackground) is drawn into an image and
    // kept while its look holds: it heeds only glass painted as it is, which moves with it. Live
    // glass (a bar over the page) is not in its picture, and moves against it on every scroll.
    final painted = a.picture != null;
    for (final glass in _members) {
      if (identical(glass, a) || !glass.inScene) continue;
      if (painted && glass.picture == null) continue;
      final b = _place(glass);
      if (b == null) continue;
      final gap = math.max((b.x - at.x).abs() - at.hx - b.hx, (b.y - at.y).abs() - at.hy - b.hy);
      if (melts && glass.cohesive) {
        final bridge = Cohesion.bridge(gap, math.min(at.rest, b.rest));
        if (bridge != null && !_nested(a, glass)) found.add((b: b, gap: gap, k: bridge.k, join: bridge.join));
      }
      if (mirrors && !_addedNow(glass) && gap < reach && !_nested(a, glass)) later.add((b: b, gap: gap));
    }
    if (found.isEmpty && later.isEmpty) return (near: const [], late: const []);

    final near = <double>[];
    found.sort((p, q) => p.gap.compareTo(q.gap));
    for (final f in found.take(4)) {
      _nearValues(at, f.b, f.k, f.join, over: !_addedNow(f.b.glass), out: near);
    }
    final late = <double>[];
    later.sort((p, q) => p.gap.compareTo(q.gap));
    for (final l in later.take(4)) {
      _lateValues(at, l.b, late);
    }
    return (near: near, late: late);
  }

  /// Whether one of the two sits inside the other's glass.
  static bool _nested(RenderGlassCanvas a, RenderGlassCanvas b) {
    final ha = a.host, hb = b.host;
    if (ha == null || hb == null) return false;
    bool inside(RenderObject inner, RenderObject outer) {
      for (RenderObject? o = inner.parent; o != null; o = o.parent) {
        if (identical(o, outer)) return true;
      }
      return false;
    }

    return inside(ha, hb) || inside(hb, ha);
  }

  /// What glass `a` takes for its neighbour `b` (uNear… in the shader), in a's design units, at
  /// bridge softness `k` (screen px), the two `join`ed this much. `over`: b is painted over a.
  static void _nearValues(_Placed a, _Placed b, double k, double join, {required bool over, required List<double> out}) {
    final to = 1 / a.du;
    final m = b.lens;
    final r = m.refraction;
    final width = m.border != null ? math.max(0.0, m.borderWidth) : 0.0;
    final line = m.border ?? m.color;
    out.addAll([(b.x - a.sx) * to, (b.y - a.sy) * to, b.hx * to, b.hy * to]);
    out.addAll([b.r * to, b.fr * to, math.max(k * to, 1e-3), math.max(m.bevel, 2) * b.du * to]);
    out.addAll([m.color.r, m.color.g, m.color.b, r != null ? clamp01(r.frost) : 0]);
    out.addAll([line.r, line.g, line.b, width > 0 ? clamp01(m.borderAlpha) : 0]);
    out.addAll([(r?.refract ?? 0) * b.du * to, r != null ? 1 : 0, width * b.g * to, m.lightAim]);
    out.addAll([m.shadow * m.strength, m.shadowSoftness * b.du * to, m.shadowOffset * b.du * to, b.du * to]);
    final shape = m.mirrorShape;
    final mine = a.lens.mirror;
    out.addAll([shape.deep * b.g * to, shape.reach * b.g * to, shape.soft * b.g * to, mine > 0 ? m.mirror / mine : 0]);
    // Its light of a press, where it is on screen.
    final glow = m.glow;
    if (glow != null && glow.amount > 0) {
      out.addAll([(b.sx + glow.x * b.g - a.sx) * to, (b.sy + glow.y * b.g - a.sy) * to, glow.r * b.g * to, glow.amount]);
    } else {
      out.addAll([0, 0, 1, 0]);
    }
    final light = m.light;
    if (light != null && light.amount > 0) {
      out.addAll([(b.sx + light.x * b.g - a.sx) * to, (b.sy + light.y * b.g - a.sy) * to, light.r * b.g * to, light.amount]);
    } else {
      out.addAll([0, 0, 1, 0]);
    }
    out.addAll([over ? 1 : 0, join]);
  }

  /// Glass `b`, painted after `a`, as a's rim mirrors it (uLate… in the shader): its body and
  /// what it looks like from afar. Clear glass is its tint over the page; tinted glass, its colour.
  static void _lateValues(_Placed a, _Placed b, List<double> out) {
    final to = 1 / a.du;
    final m = b.lens;
    final r = m.refraction;
    final look = r != null ? mixRgb(m.surface, m.color, clamp01(r.frost)) : m.color;
    out.addAll([(b.x - a.sx) * to, (b.y - a.sy) * to, b.hx * to, b.hy * to]);
    out.addAll([look.r, look.g, look.b, b.r * to]);
  }
}

/// One glass as it lies on screen this frame (engine.ts `Melt`), in logical px.
class _Placed {
  _Placed(this.glass, this.lens, this.g, this.sx, this.sy);

  static _Placed? of(RenderGlassCanvas glass) {
    if (!glass.attached || !glass.hasSize) return null;
    final lens = glass.lens;
    if (lens.width < 2 || lens.height < 2) return null;
    final m = glass.getTransformTo(null).storage;
    final s = math.sqrt(m[0] * m[0] + m[1] * m[1]);
    final g = s > 0 ? s : 1.0;
    return _Placed(glass, lens, g, m[12] + lens.cx * g, m[13] + lens.cy * g);
  }

  final RenderGlassCanvas glass;
  final GlassLens lens;

  /// Screen px per canvas px, and the lens centre on screen.
  final double g, sx, sy;

  /// The body on screen: centre and half size.
  double get x => sx + lens.bodyX * g;
  double get y => sy;
  double get hx => math.max(lens.hx, 0.5 * lens.unit) * g;
  double get hy => math.max(lens.hy, 0.5 * lens.unit) * g;

  double get _radius => math.max(0.0, math.min(lens.radius, math.min(lens.hx - 0.5, lens.hy - 0.5)));

  /// Its corner radius, and the radius its bend follows.
  double get r => _radius * g;
  double get fr {
    final band = lens.refraction != null ? (lens.band ?? 0) * lens.unit : 0.0;
    return math.min(math.max(_radius, band), math.max(0.0, math.min(lens.hx, lens.hy) - 0.5)) * g;
  }

  /// Its height at rest, and one of its design units, on screen.
  double get rest => designHeight * lens.unit * g;
  double get du => lens.unit * g;
}

/// The layer above every glass of a group: it starts each scene, so that the glass in it can
/// tell which of the others were painted before it.
class GlassGroupLayer extends ContainerLayer {
  GlassGroupLayer(this.neighbours);

  final GlassNeighbours neighbours;

  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    neighbours.startScene();
    super.addToScene(builder);
  }
}

/// The render object of a [GlassGroup]: owns the group and adds its layer.
class RenderGlassGroup extends RenderProxyBox {
  RenderGlassGroup() : super();

  final GlassNeighbours neighbours = GlassNeighbours();

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final layer = (this.layer as GlassGroupLayer?) ?? GlassGroupLayer(neighbours);
    this.layer = layer;
    context.pushLayer(layer, super.paint, offset);
  }

  /// The group [glass] belongs to: that of the nearest group above it.
  static GlassNeighbours? of(RenderObject glass) {
    for (RenderObject? o = glass.parent; o != null; o = o.parent) {
      if (o is RenderGlassGroup) return o.neighbours;
    }
    return null;
  }
}
