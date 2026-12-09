import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'glass_lens.dart' show Rgb;
import 'render_glass.dart' show GlassBackdropLayer, GlassStats, glassPassOrigin, glassScreenOf;
import 'spring.dart';

/// Loads control_lens.frag, the controls' own glass (Slider, Switch, Checkbox), once for the app.
abstract final class ControlProgram {
  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram?>? _loading;

  /// The loaded program, or null until [load] completes (or when it cannot load).
  static ui.FragmentProgram? get program => _program;

  static Future<ui.FragmentProgram?> load() {
    if (!ui.ImageFilter.isShaderFilterSupported) return SynchronousFuture(null);
    return _loading ??= ui.FragmentProgram.fromAsset('packages/liquid_glass_ui/shaders/control_lens.frag').then(
      (p) => _program = p,
      onError: (Object e) {
        debugPrint('[liquid_glass_ui] control shader failed to load: $e');
        return null;
      },
    );
  }
}

/// The controls' colours (controls/glass/tokens.ts): light and dark match the hero slider.
@immutable
class ControlTokens {
  const ControlTokens({
    required this.surface,
    required this.track,
    required this.accent,
    required this.accentDeep,
    required this.frostCenter,
    required this.frostEdge,
    required this.text,
    required this.textMuted,
    required this.well,
  });

  /// The page colour the glass refracts where nothing is drawn beneath it.
  final ui.Color surface;
  final ui.Color track, accent, accentDeep, frostCenter, frostEdge, text, textMuted, well;

  static const light = ControlTokens(
    surface: ui.Color(0xFFDEDFE2),
    track: ui.Color(0xFFC6C5C9),
    accent: ui.Color(0xFF3291FF),
    accentDeep: ui.Color(0xFF02458F),
    frostCenter: ui.Color(0xFFF9FAFC),
    frostEdge: ui.Color(0xFFE2E4E9),
    text: ui.Color(0xFF1D1D1F),
    textMuted: ui.Color(0xFF6E6E75),
    well: ui.Color(0x0E000000),
  );

  static const dark = ControlTokens(
    surface: ui.Color(0xFF17181C),
    track: ui.Color(0xFF34353B),
    accent: ui.Color(0xFF3291FF),
    accentDeep: ui.Color(0xFF02458F),
    frostCenter: ui.Color(0xFF2A2C31),
    frostEdge: ui.Color(0xFF1C1D21),
    text: ui.Color(0xFFF5F5F7),
    textMuted: ui.Color(0xFF8D8D95),
    well: ui.Color(0x0FFFFFFF),
  );
}

/// The look of the lens (controls/glass/physics.ts `GlassOptics`), in design units.
@immutable
class ControlOptics {
  const ControlOptics({
    this.refraction = 37,
    this.restRefraction = 6,
    this.bevelWidth = 62,
    this.cornerRadius = 126,
    this.magnification = 0,
    this.dispersion = 0.12,
    this.blurCenter = 0.35,
    this.blurEdge = 2.2,
    this.frostBlur = 4,
    this.rimIntensity = 0.55,
    this.topReflection = 0.3,
    this.innerShading = 0.1,
    this.causticStrength = 0.08,
    this.shadowOpacity = 0.12,
    this.shadowSoftness = 34,
    this.shadowOffset = 22,
  });

  final double refraction, restRefraction, bevelWidth, cornerRadius, magnification, dispersion, blurCenter, blurEdge, frostBlur;
  final double rimIntensity, topReflection, innerShading, causticStrength, shadowOpacity, shadowSoftness, shadowOffset;

  /// The hero slider's (params.ts).
  static const slider = ControlOptics();

  /// The slider's spatial optics (designed for a 120-unit lens) scaled to another lens height
  /// (draw.ts `scaleOptics`).
  ControlOptics scaled(double k) => ControlOptics(
        refraction: refraction * k,
        restRefraction: restRefraction * k,
        bevelWidth: bevelWidth * k,
        cornerRadius: cornerRadius,
        magnification: magnification,
        dispersion: dispersion,
        blurCenter: blurCenter,
        blurEdge: blurEdge,
        frostBlur: frostBlur,
        rimIntensity: rimIntensity,
        topReflection: topReflection,
        innerShading: innerShading,
        causticStrength: causticStrength,
        shadowOpacity: shadowOpacity,
        shadowSoftness: shadowSoftness * k,
        shadowOffset: shadowOffset * k,
      );
}

/// One frame of a control's lens (controls/glass/physics.ts `LensState`), in design units from
/// its canvas's top-left; and the canvas: its size in logical px and the logical px per unit.
@immutable
class ControlLens {
  const ControlLens({
    required this.width,
    required this.height,
    required this.unit,
    required this.x,
    required this.y,
    required this.hx,
    required this.hy,
    required this.radius,
    required this.bevel,
    required this.refract,
    this.mag = 0,
    this.disp = 0,
    this.blurCenter = 0.35,
    this.blurEdge = 2.2,
    this.frost = 0,
    this.rim = 0.55,
    this.caustic = 0.08,
    this.inner = 0.1,
    this.topRefl = 0.3,
    this.shadowOpacity = 0.12,
    this.shadowSoftness = 34,
    this.shadowOffset = 22,
    this.stretchX = 1,
    this.stretchY = 1,
    this.shiftX = 0,
    required this.frostCenter,
    required this.frostEdge,
    required this.surface,
    this.visible = true,
    this.lightAim = -math.pi / 2,
    this.lightMix = 0,
    this.light,
  });

  final double width, height, unit;
  final double x, y, hx, hy, radius, bevel, refract, mag, disp, blurCenter, blurEdge, frost;
  final double rim, caustic, inner, topRefl, shadowOpacity, shadowSoftness, shadowOffset;
  final double stretchX, stretchY, shiftX;
  final Rgb frostCenter, frostEdge, surface;
  final bool visible;

  /// The way the cursor light comes from, and how much it leans the rim towards it (0–1).
  final double lightAim, lightMix;

  /// The pointer light: centre from the lens centre and radius (design units), and how white.
  final ({double x, double y, double r, double amount})? light;

  /// A lens that morphs between a small resting pill and the big pressed lens (physics.ts
  /// `pressedLens`): [press] may overshoot 0–1 with its spring; [frostAtRest] is the resting frost.
  static ({double hx, double hy, double radius, double bevel, double refract, double mag, double disp, double blurCenter, double blurEdge, double frost, double rim, double caustic, double inner, double topRefl, double shadowOpacity, double shadowSoftness, double shadowOffset})
      pressed(double press, ({double w, double h}) rest, ({double w, double h}) lens, double frostAtRest, [ControlOptics o = ControlOptics.slider]) {
    final p = clamp01(press, -0.12, 1.15);
    final pc = clamp01(press);
    final hx = lerp(rest.w / 2, lens.w / 2, p);
    final hy = lerp(rest.h / 2, lens.h / 2, p);
    final frost = frostAtRest * (1 - pc);
    final clear = 1 - frost;
    return (
      hx: hx,
      hy: hy,
      radius: math.min(lerp(rest.h / 2, o.cornerRadius, pc), math.min(hx, hy) - 1),
      bevel: math.max(lerp(rest.h * 0.42, o.bevelWidth, pc), 2),
      refract: lerp(o.restRefraction, o.refraction, pc) * lerp(0.06, 1, clear),
      mag: o.magnification * pc,
      disp: o.dispersion * clear,
      blurCenter: lerp(o.blurCenter, o.frostBlur, frost),
      blurEdge: lerp(o.blurEdge, o.frostBlur, frost),
      frost: frost,
      rim: o.rimIntensity * lerp(0.04, 1, clear),
      caustic: o.causticStrength * clear,
      // A fully frosted (white) pill is flat: no inner shading bands or top dimming.
      inner: o.innerShading * clear,
      topRefl: o.topReflection * clear,
      // Only clear glass casts a shadow; a frosted pill sits flat.
      shadowOpacity: o.shadowOpacity * lerp(0.55, 1, pc) * clear,
      shadowSoftness: o.shadowSoftness * lerp(0.6, 1, pc),
      shadowOffset: o.shadowOffset * lerp(0.5, 1, pc),
    );
  }

  /// Device px per design unit of the hero slider on a typical laptop.
  static const _shaderDprRef = 2.27;

  /// Writes the uniforms: the canvas's top-left at [origin] on screen (physical px), the top-left of
  /// the glass's own pass at [pass] ([glassPassOrigin]), [dpr] physical px per logical px.
  void write(ui.FragmentShader s, {required Offset origin, Offset pass = Offset.zero, required double dpr}) {
    final u = unit * dpr;
    var i = 2; // uSize is set by the engine; the texture is a sampler.
    void put(double a, double b, double c, double d) {
      s.setFloat(i++, a);
      s.setFloat(i++, b);
      s.setFloat(i++, c);
      s.setFloat(i++, d);
    }

    final r = math.max(0.0, math.min(radius, math.min(hx, hy) - 0.5));
    put(origin.dx, origin.dy, u, 1 / u);
    put(x, y, math.max(hx, 0.5), math.max(hy, 0.5));
    put(r, math.max(bevel, 1), refract, mag);
    put(disp, blurCenter, blurEdge, math.log(math.max(u / _shaderDprRef, 1e-3)) / math.ln2);
    put(frost, rim, caustic, inner);
    put(topRefl, shadowOpacity, shadowSoftness, shadowOffset);
    put(stretchX, stretchY, shiftX, visible ? 1 : 0);
    put(frostCenter.r, frostCenter.g, frostCenter.b, lightMix);
    put(frostEdge.r, frostEdge.g, frostEdge.b, 0);
    put(surface.r, surface.g, surface.b, 0);
    put(math.cos(lightAim), math.sin(lightAim), width * dpr, height * dpr);
    final l = light;
    if (l == null || l.amount <= 0) {
      put(0, 0, 1, 0);
    } else {
      put(l.x, l.y, l.r, l.amount);
    }
    put(pass.dx, pass.dy, 0, 0);
  }
}

/// Draws a control's canvas: the controls' lens shader run over the backdrop inside its bounds.
class ControlCanvas extends LeafRenderObjectWidget {
  const ControlCanvas({super.key, required this.program, required this.lens});

  final ui.FragmentProgram program;
  final ControlLens lens;

  @override
  RenderControlCanvas createRenderObject(BuildContext context) => RenderControlCanvas(program, lens, MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderControlCanvas renderObject) {
    renderObject
      ..program = program
      ..lens = lens
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
  }
}

class RenderControlCanvas extends RenderBox {
  RenderControlCanvas(this._program, this._lens, this._dpr) : _shader = _program.fragmentShader();

  ui.FragmentProgram _program;
  ui.FragmentShader _shader;
  set program(ui.FragmentProgram value) {
    if (identical(value, _program)) return;
    _program = value;
    _shader.dispose();
    _shader = value.fragmentShader();
    markNeedsPaint();
  }

  double _dpr;
  set devicePixelRatio(double value) {
    if (value == _dpr) return;
    _dpr = value;
    markNeedsPaint();
  }

  ControlLens _lens;
  ControlLens get lens => _lens;
  set lens(ControlLens value) {
    if (identical(value, _lens)) return;
    _lens = value;
    markNeedsPaint();
  }

  final LayerHandle<_ControlLayer> _layer = LayerHandle<_ControlLayer>();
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
    if (!GlassStats.drawGlass) {
      _clip.layer = null;
      return;
    }
    _clip.layer = context.pushClipRect(true, offset, Offset.zero & size, (context, offset) {
      final layer = _layer.layer ??= _ControlLayer(this);
      context.pushLayer(layer, (_, _) {}, offset);
    }, oldLayer: _clip.layer);
  }

  ui.ImageFilter? _filter;
  ControlLens? _filterLens;
  double? _filterDpr;
  final Float64List _placed = Float64List(6);

  /// The filter for this frame, worked out as the scene is built (see RenderGlassCanvas).
  ui.ImageFilter _filterNow() {
    final sw = GlassStats.enabled ? (Stopwatch()..start()) : null;
    final m = getTransformTo(null).storage;
    final pass = glassPassOrigin(_layer.layer!, glassScreenOf(this, _dpr, const Size(1e6, 1e6)));
    final key = _placed;
    final same = !GlassStats.noCache &&
        _filter != null &&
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
      final scale = math.sqrt(m[0] * m[0] + m[1] * m[1]);
      _lens.write(_shader, origin: Offset(m[12], m[13]) * _dpr, pass: pass, dpr: _dpr * (scale > 0 ? scale : 1));
      _filter = ui.ImageFilter.shader(_shader);
    }
    if (sw != null) GlassStats.record(sw.elapsedMicroseconds, reused: same);
    return _filter!;
  }

  @override
  void dispose() {
    _layer.layer = null;
    _clip.layer = null;
    _shader.dispose();
    super.dispose();
  }
}

class _ControlLayer extends ContainerLayer with GlassBackdropLayer {
  _ControlLayer(this.canvas);
  final RenderControlCanvas canvas;

  @override
  String get glassKind => 'control';

  @override
  RenderBox? get glassBox => canvas.attached ? canvas : null;

  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    final ui.ImageFilter filter = canvas.attached ? canvas._filterNow() : ui.ImageFilter.blur();
    engineLayer = builder.pushBackdropFilter(filter, oldLayer: engineLayer as ui.BackdropFilterEngineLayer?);
    addChildrenToScene(builder);
    builder.pop();
  }
}
