import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'constants.dart';
import 'spring.dart';
import 'uniform_layout.g.dart';
import '../glass_theme.dart' show GlassQuality;

/// An RGB colour, each channel 0–1.
typedef Rgb = ({double r, double g, double b});

Rgb rgbOf(ui.Color c) => (r: c.r, g: c.g, b: c.b);
double luminanceOf(Rgb c) => 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
Rgb mixRgb(Rgb a, Rgb b, double t) => (r: lerp(a.r, b.r, t), g: lerp(a.g, b.g, t), b: lerp(a.b, b.b, t));

/// The refraction of clear glass (engine.ts `GlassLens.refraction`).
class GlassRefraction {
  const GlassRefraction({
    required this.refract,
    this.magnify = 0,
    this.dispersion = 0.12,
    this.blurCenter = 0.35,
    this.blurEdge = 2.2,
    this.frost = 0.6,
    this.blur = 0,
    this.blurMix = 1,
    this.preBlurred = false,
    this.radial,
    this.bezel,
  });
  final double refract, magnify, dispersion, blurCenter, blurEdge, frost, blur, blurMix;

  /// What the glass reads is already frosted by [blur] (a blur pass of its own beneath it): the
  /// glass only smears it where its rim's bend changes faster than the frost is wide.
  final bool preBlurred;

  /// Radial bend: a fraction of the viewport (0.065 on the original's card).
  final double? radial;

  /// Bezel bend: (depth, bend, zoom, split, shine), lengths in logical px.
  final ({double depth, double bend, double zoom, double split, double shine})? bezel;
}

/// A press's light (engine.ts `GlassLens.glow`): centre from the body's centre and reach in px.
/// It brightens all the glass near it alike, a melted blob included, unless [blob] says how much
/// of it the blob takes (0 keeps it to the body). [halo] lets it spill past one edge, the body's
/// or the blob's (how much, 0–1): there it brightens the page's colour the same way.
class GlassGlow {
  const GlassGlow({required this.x, required this.y, required this.r, required this.amount, this.blob = 1, this.halo});
  final double x, y, r, amount, blob;
  final GlassHalo? halo;
}

/// Light spilling past the edge of the body, or of the blob.
class GlassHalo {
  const GlassHalo({this.aroundBlob = false, required this.amount});
  final bool aroundBlob;
  final double amount;
}

/// Fine-tuning that reaches the shader (engine.ts `GlassLens.tune`): each × the kit's own,
/// except `bendCurve` (an exponent, default 1.6) and `saturation` (default 1).
class GlassTune {
  const GlassTune({
    this.rim = 1,
    this.rimWidth = 1,
    this.fresnel = 1,
    this.inner = 1,
    this.reflection = 1,
    this.caustic = 1,
    this.mirror = 1,
    this.bendCurve = 1.6,
    this.bendDepth = 1,
    this.saturation = 1,
    this.frostEdge = 1,
    this.cornerSmoothing = 0,
  });
  final double rim, rimWidth, fresnel, inner, reflection, caustic, mirror, bendCurve, bendDepth, saturation, frostEdge;

  /// Round corners (0) to Apple's continuous ones (1).
  final double cornerSmoothing;
}

/// One frame of one glass shape (engine.ts `GlassLens`). Lengths are logical px on screen;
/// the origin is the canvas's top-left.
/// A second rounded box melted into the body, in any direction (engine.ts `GlassLens.blob`): a
/// popup swelling out of its button, held on by a neck. Lengths in px, from the body's centre.
class GlassBlob {
  const GlassBlob({
    required this.x,
    required this.y,
    required this.hx,
    required this.hy,
    required this.r,
    required this.k,
    this.neck,
    this.fade,
    this.material,
  });

  /// Centre, half size, corner radius and the bridge's softness.
  final double x, y, hx, hy, r, k;

  /// Gathers the bridge around one point: the softness falls off from `x` over `w` px, so a
  /// thinning bridge narrows into a neck there.
  final ({double x, double w})? neck;

  /// Fades the softness out towards the body's far edge: `amount` 0–1, recovering over `reach` ×
  /// the body's height from that edge.
  final ({double amount, double reach})? fade;

  /// The blob's own glass, when it is not the body's (see [GlassBlobMaterial]). It casts no
  /// shadow then, and the two glasses melt at the neck.
  final GlassBlobMaterial? material;
}

/// A blob's own glass: tint cover (0–1), frost (px), the bend's falloff and depth, a rim line
/// (opacity, width in px), its colour (left out: the body's), how vivid what shows through it is
/// (left out: the lens's own) and the line's grey, 0 black to 1 white (left out: white).
class GlassBlobMaterial {
  const GlassBlobMaterial({
    this.frost = 0,
    this.blur = 0,
    this.bendCurve = 1.6,
    this.bendDepth = 1,
    this.borderAlpha = 0,
    this.borderWidth = 0,
    this.color,
    this.saturation,
    this.borderShade = 1,
  });
  final double frost, blur, bendCurve, bendDepth, borderAlpha, borderWidth, borderShade;
  final Rgb? color;
  final double? saturation;
}

/// Numbers per neighbour in [GlassLens.write]'s `near`: nine vec4s, then a vec2 (uNear… in the shader).
const nearStride = 9 * 4 + 2;

/// Numbers per glass in [GlassLens.write]'s `late`: centre and half size, then colour and corner radius.
const lateStride = 8;

class GlassLens {
  GlassLens({
    required this.width,
    required this.height,
    required this.unit,
    required this.cx,
    required this.cy,
    required this.hx,
    required this.hy,
    required this.radius,
    this.corners,
    this.bodyX = 0,
    this.droplet,
    this.droplets = const [],
    this.blob,
    required this.bevel,
    this.band,
    required this.shadow,
    required this.shadowSoftness,
    required this.shadowOffset,
    this.shadowFlush = false,
    this.strength = 1,
    required this.color,
    required this.surface,
    this.edgeClear = 0.2,
    this.border,
    this.borderAlpha = 1,
    this.borderWidth = 1,
    this.outline,
    this.tune = const GlassTune(),
    this.radial = ui.Offset.zero,
    this.refraction,
    this.mirrorHeight,
    this.lightAim = -math.pi / 2,
    this.lightMix = 0,
    this.glow,
    this.light,
  });

  final double width, height, unit, cx, cy, hx, hy, radius;
  final List<double>? corners;
  final double bodyX, bevel;

  /// A droplet separating off the body's end: centre x from the lens centre, radius and the
  /// bridge's softness (px).
  final ({double x, double r, double k})? droplet;

  /// A row of droplets budding off (BUD), four at most, each melted into the body and the ones
  /// before it: centre from the lens centre, radius and the bridge's softness (px).
  final List<({double x, double y, double r, double k})> droplets;

  final GlassBlob? blob;
  final double? band;
  final double shadow, shadowSoftness, shadowOffset;
  final bool shadowFlush;
  final double strength;
  final Rgb color, surface;
  final double edgeClear;
  final Rgb? border;
  final double borderAlpha, borderWidth;

  /// A second flat line on the very edge (outline buttons): colour, opacity, width in px.
  final ({Rgb color, double alpha, double width})? outline;
  final GlassTune tune;

  /// With a radial bend: the full bend each way, in px (the share of the viewport × its size).
  final ui.Offset radial;
  final GlassRefraction? refraction;

  /// The glass's own height at rest, when its rim mirrors the page around it (clear glass).
  final double? mirrorHeight;

  /// Cursor light: the angle it comes from, and how much the rim leans towards it.
  final double lightAim, lightMix;
  final GlassGlow? glow;

  /// The light of a press (uLight): centre from the body's centre, radius, how white.
  final ({double x, double y, double r, double amount})? light;

  /// Writes this frame into [shader], each value where liquid_glass.frag reads it
  /// (see [UniformLayout]). [origin] is the canvas's top-left in the backdrop texture, in
  /// physical px.
  /// How clear the glass is: 1 for clear glass at rest, 0 for tinted glass or a lens frosted over.
  double get clearness => refraction == null ? 0.0 : clamp01((1 - refraction!.frost) / 0.4);

  /// How much the rim mirrors of the surroundings (engine.ts `mirrorOf`): only clear glass does.
  double get mirror => strength * math.max(0.0, tune.mirror) * clearness;

  /// How far the rim's edge looks (px; see MIRROR.reach).
  double get mirrorReach => mirrorHeight == null
      ? 0.0
      : clamp01(mirrorHeight! * Mirror.reach, Mirror.reachMin, math.max(Mirror.reachMin, Mirror.reachMax));

  /// How deep the mirrored band goes, how far the rim looks and how soft the picture is
  /// (px; engine.ts `mirrorShapeOf`).
  ({double deep, double reach, double soft}) get mirrorShape {
    final reached = mirrorReach;
    final deep = math.max(0.01, Mirror.depth) *
        math.max(1.0, math.min(math.min(hx, hy), reached > 0 ? reached : double.infinity));
    return (deep: deep, reach: mirror > 0 && mirrorHeight != null ? reached : 0, soft: math.max(0.0, Mirror.soft) * reached);
  }

  /// Fills [shader] for one frame. [origin]: the canvas's top-left on screen (physical px); [pass]:
  /// the top-left of the glass's own pass on screen ([glassPassOrigin]);
  /// [dpr]: physical px per canvas px. [near]: the glass this one melts into
  /// ([GlassNeighbours.nearValues] each, [nearStride] numbers apiece, 4 at most); [late]: glass painted after this
  /// one that its rim mirrors ([lateStride] numbers apiece, 4 at most). Both are in this glass's design
  /// units, from its lens centre. [low]: drawn at [GlassQuality.low]. [paint]: the glass is
  /// painted over a still picture of the page rather than run over the backdrop ([pass] is then
  /// the picture's top-left on screen): the physical px to one of the canvas's own, and the
  /// canvas's top-left in its own coordinates.
  void write(
    ui.FragmentShader shader, {
    required ui.Offset origin,
    ui.Offset pass = ui.Offset.zero,
    required double dpr,
    List<double> near = const [],
    List<double> late = const [],
    bool low = false,
    ({double scale, ui.Offset at})? paint,
  }) {
    final u = uniforms(origin: origin, pass: pass, dpr: dpr, near: near, late: late, low: low, paint: paint);
    // uSize (the first two floats) is set by the engine.
    for (var i = 2; i < u.length; i++) {
      shader.setFloat(i, u[i]);
    }
  }

  /// The floats [write] sets, each at its [UniformLayout] offset.
  Float32List uniforms({
    required ui.Offset origin,
    ui.Offset pass = ui.Offset.zero,
    required double dpr,
    List<double> near = const [],
    List<double> late = const [],
    bool low = false,
    ({double scale, ui.Offset at})? paint,
  }) {
    final u = Float32List(UniformLayout.floatCount);
    void set(int at, List<double> values) => u.setAll(at, values);
    set(UniformLayout.uQuality, [low ? 0 : 1]);
    set(UniformLayout.uPaint, paint == null ? [0, 0, 0, 0] : [1, paint.scale, paint.at.dx, paint.at.dy]);

    final r = refraction;
    final clear = clearness;
    final mirror = this.mirror;
    final reached = mirrorReach;

    set(UniformLayout.uOrigin, [origin.dx, origin.dy]);
    set(UniformLayout.uPass, [pass.dx, pass.dy]);
    set(UniformLayout.uCanvas, [width * dpr, height * dpr]);
    set(UniformLayout.uCenter, [cx / unit, cy / unit]);
    set(UniformLayout.uHalf, [math.max(hx / unit, 0.5), math.max(hy / unit, 0.5)]);
    set(UniformLayout.uLightDir, [math.cos(lightAim), math.sin(lightAim)]);

    final bezel = r?.bezel;
    final bandOf = r == null ? 0.0 : (bezel != null ? bezel.depth / unit : (band ?? 0));
    set(UniformLayout.uUnit, [unit * dpr]);
    set(UniformLayout.uDevicePx, [1 / (unit * dpr)]);
    set(UniformLayout.uCssPx, [1 / unit]);
    set(UniformLayout.uBevel, [math.max(bevel, 2)]);
    set(UniformLayout.uBodyX, [bodyX / unit]);
    set(UniformLayout.uBand, [bandOf]);

    final rad = math.max(0.0, math.min(radius, math.min(hx - 0.5, hy - 0.5)) / unit);
    double field(double c) => math.min(math.max(c, bandOf), math.max(0.0, (math.min(hx, hy) - 0.5) / unit));
    final cs = corners == null
        ? [rad, rad, rad, rad]
        : corners!.map((c) => math.max(0.0, math.min(c, math.min(hx - 0.5, hy - 0.5)) / unit)).toList();
    set(UniformLayout.uCorners, cs);
    set(UniformLayout.uFieldCorners, cs.map(field).toList());

    final d = droplet;
    set(UniformLayout.uDrop, [(d?.x ?? 0) / unit, (d?.r ?? 0) / unit, (d?.k ?? 0) / unit]);
    final dropCount = math.min(4, droplets.length);
    set(UniformLayout.uDropCount, [dropCount.toDouble()]);
    for (var i = 0; i < dropCount; i++) {
      final b = droplets[i];
      set(UniformLayout.uDrops[i], [b.x / unit, b.y / unit, b.r / unit, b.k / unit]);
    }
    final blob = this.blob;
    set(UniformLayout.uBlob, [(blob?.x ?? 0) / unit, (blob?.y ?? 0) / unit, (blob?.hx ?? 0) / unit, (blob?.hy ?? 0) / unit]);
    set(UniformLayout.uBlobShape, [(blob?.r ?? 0) / unit, (blob?.k ?? 0) / unit]);
    set(UniformLayout.uBlobNeck, [(blob?.neck?.x ?? 0) / unit, (blob?.neck?.w ?? 0) / unit]);
    set(UniformLayout.uBlobFade, [blob?.fade?.amount ?? 0, blob?.fade?.reach ?? 0.5]);
    final mat = blob?.material;

    set(UniformLayout.uRim, [0.55 * strength * tune.rim]);
    set(UniformLayout.uCaustic, [0.08 * strength * tune.caustic]);
    set(UniformLayout.uInner, [0.1 * strength * tune.inner]);
    set(UniformLayout.uTopRefl, [0.3 * strength * tune.reflection]);
    set(UniformLayout.uTopBase, [0.02 * strength * tune.reflection]);
    set(UniformLayout.uRimWidth, [math.max(0.05, tune.rimWidth)]);
    set(UniformLayout.uFresnel, [0.02 * tune.fresnel]);
    set(UniformLayout.uShadow, [shadow * strength]);
    set(UniformLayout.uShadowSoft, [shadowSoftness]);
    set(UniformLayout.uShadowOffset, [shadowOffset]);
    set(UniformLayout.uShadowFlush, [shadowFlush ? 1 : 0]);
    set(UniformLayout.uLightMix, [lightMix]);
    set(UniformLayout.uEdgeClear, [edgeClear]);

    set(UniformLayout.uSurface, [surface.r, surface.g, surface.b]);
    set(UniformLayout.uColor, [color.r, color.g, color.b]);
    final bc = border ?? color;
    set(UniformLayout.uBorder, [bc.r, bc.g, bc.b]);
    final o = outline;
    final outlined = o != null && o.alpha > 0 ? math.max(0.0, o.width) : 0.0;
    set(UniformLayout.uBorderWidth, [border != null ? (math.max(0.0, borderWidth) + outlined) / unit : 0]);
    set(UniformLayout.uBorderAlpha, [clamp01(borderAlpha)]);
    final oc = o?.color ?? color;
    set(UniformLayout.uOutline, [oc.r, oc.g, oc.b, outlined > 0 ? clamp01(o!.alpha) : 0]);
    set(UniformLayout.uOutlineWidth, [outlined / unit]);

    set(UniformLayout.uTextured, [r != null ? 1 : 0]);
    set(UniformLayout.uRefract, [r?.refract ?? 0]);
    set(UniformLayout.uMag, [r?.magnify ?? 0]);
    set(UniformLayout.uDisp, [r?.dispersion ?? 0]);
    set(UniformLayout.uBlurCenter, [r?.blurCenter ?? 0]);
    set(UniformLayout.uBlurEdge, [r?.blurEdge ?? 0]);
    set(UniformLayout.uBlurShift, [math.log(math.max(unit * dpr / 2.27, 1e-3)) / math.ln2]);
    set(UniformLayout.uFrost, [r?.frost ?? 0]);
    final frosted = math.max(0.0, r?.blur ?? 0) / unit;
    set(UniformLayout.uFrostBlur, [r?.preBlurred == true ? 0 : frosted]);
    set(UniformLayout.uPreBlur, [r?.preBlurred == true ? frosted : 0]);
    set(UniformLayout.uFrostMix, [clamp01(r?.blurMix ?? 1)]);
    set(UniformLayout.uFrostEdge, [math.max(0.05, tune.frostEdge)]);
    set(UniformLayout.uSmooth, [clamp01(tune.cornerSmoothing)]);
    set(UniformLayout.uSaturation, [math.max(0.0, tune.saturation)]);
    set(UniformLayout.uBendCurve, [math.max(0.05, tune.bendCurve)]);
    set(UniformLayout.uEdgeBand, [0.35 * math.max(0.05, tune.bendDepth)]);
    set(UniformLayout.uRadial, [radial.dx / unit, radial.dy / unit]);
    set(UniformLayout.uBezel, [
      bezel != null ? bezel.depth / unit : 0,
      bezel != null ? bezel.bend / unit : 0,
      bezel != null ? bezel.zoom.clamp(0.25, 8).toDouble() : 1,
      bezel != null ? math.max(0.0, bezel.split) : 0,
    ]);
    set(UniformLayout.uBezelShine, [bezel != null ? clamp01(bezel.shine) : 0]);

    final g = glow;
    set(UniformLayout.uGlow, [(g?.x ?? 0) / unit, (g?.y ?? 0) / unit, (g?.r ?? 0) / unit, math.max(0.0, g?.amount ?? 0)]);
    set(UniformLayout.uGlowBlob, [clamp01(g?.blob ?? 1)]);
    final halo = g?.halo;
    set(UniformLayout.uGlowHalo, [
      halo == null || g!.amount <= 0 ? 0 : (halo.aroundBlob && blob != null ? 2 : 1),
      clamp01(halo?.amount ?? 0),
    ]);
    final l = light;
    set(UniformLayout.uLight, l != null ? [l.x / unit, l.y / unit, l.r / unit, l.amount] : [0, 0, 1, 0]);

    set(UniformLayout.uBlobMat, [
      clamp01(mat?.frost ?? 0),
      math.max(0.0, mat?.blur ?? 0) / unit,
      math.max(0.05, mat?.bendCurve ?? 1.6),
      0.35 * math.max(0.05, mat?.bendDepth ?? 1),
    ]);
    set(UniformLayout.uBlobLine, [
      math.max(0.0, mat?.borderWidth ?? 0) / unit,
      clamp01(mat?.borderAlpha ?? 0),
      mat != null ? 1 : 0,
      clamp01(mat?.borderShade ?? 1),
    ]);
    // (Without a colour or a saturation of its own, the blob's glass has the body's.)
    final look = mat?.color ?? color;
    set(UniformLayout.uBlobLook, [look.r, look.g, look.b, math.max(0.0, mat?.saturation ?? tune.saturation)]);

    final deep = math.max(0.01, Mirror.depth) *
        math.max(1.0, math.min(math.min(hx, hy), reached > 0 ? reached : double.infinity)) /
        unit;
    final shares = math.max(Mirror.near + Mirror.mid + Mirror.far, 1e-3);
    set(UniformLayout.uReach, [reached / unit]);
    set(UniformLayout.uMirror, [clamp01(Mirror.line) * mirror, Mirror.band * mirror, deep, clamp01(Mirror.dim)]);
    set(UniformLayout.uSeen, [Mirror.near / shares, Mirror.mid / shares, Mirror.far / shares, math.max(0.0, Mirror.gain)]);
    set(UniformLayout.uBounce, [math.max(0.0, Mirror.bounce), clamp01(Mirror.tint) * clear]);
    set(UniformLayout.uFall, [math.max(0.05, Mirror.fall)]);
    set(UniformLayout.uSoft, [math.max(0.0, Mirror.soft) * reached / unit]);
    set(UniformLayout.uUnder, [math.max(0.0, Mirror.under), math.max(Mirror.under + 1e-3, Mirror.underFull)]);

    final nearCount = math.min(4, near.length ~/ nearStride);
    set(UniformLayout.uNearCount, [nearCount.toDouble()]);
    set(UniformLayout.uNearFade, [math.max(0.01, Cohesion.lightFade)]);
    const vec4s = [
      UniformLayout.uNear, UniformLayout.uNearShape, UniformLayout.uNearTint, UniformLayout.uNearLine,
      UniformLayout.uNearLook, UniformLayout.uNearShade, UniformLayout.uNearMirror, UniformLayout.uNearGlow,
      UniformLayout.uNearLight,
    ];
    for (var i = 0; i < nearCount; i++) {
      final at = i * nearStride;
      for (var j = 0; j < vec4s.length; j++) {
        u.setRange(vec4s[j][i], vec4s[j][i] + 4, near, at + j * 4);
      }
      u.setRange(UniformLayout.uNearPair[i], UniformLayout.uNearPair[i] + 2, near, at + nearStride - 2);
    }
    final lateCount = math.min(4, late.length ~/ lateStride);
    set(UniformLayout.uLateCount, [lateCount.toDouble()]);
    for (var i = 0; i < lateCount; i++) {
      u.setRange(UniformLayout.uLate[i], UniformLayout.uLate[i] + 4, late, i * lateStride);
      u.setRange(UniformLayout.uLateLook[i], UniformLayout.uLateLook[i] + 4, late, i * lateStride + 4);
    }
    return u;
  }
}
