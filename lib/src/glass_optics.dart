import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// How the rim of clear glass bends what lies behind it (glass-layer.tsx `GlassOptics.bendMode`).
enum GlassBendMode {
  /// Along the rim, as deep as the bevel (the kit's own).
  edge,

  /// Towards the centre, by 6.5% of the viewport × `refraction`, fading over half the glass
  /// (`bendCurve` sets how fast, `bendDepth` how far); a frost blurs the bent picture.
  radial,

  /// Straight in from the rim, as light bends through a rounded bezel (Glisse's glass,
  /// github.com/0kzh/glisse, MIT). `bendDepth` is the bevel's width as a share of half the
  /// glass's shorter side (0–1; 1 is a dome; left out: 0.3 of the shorter side, 36 px at most),
  /// `refraction` how far the rim bends as a share of that width (default 2), `dispersion` how
  /// far the colours split (default 0.6) and `zoom` how much the middle magnifies.
  bezel,
}

/// Dark glass (glass on a dark page): what differs from the rest. Unset values follow the rest.
@immutable
class GlassDarkOptics {
  const GlassDarkOptics({this.tint, this.tintColor, this.borderColor, this.outlineColor});

  /// Its own tint cover, in place of the glass's `tint`.
  final double? tint;

  /// Its tint colour, in place of black (`GlassOptics.tintColor` still wins).
  final Color? tintColor;

  /// Its rim line and outline (their alpha is their opacity).
  final Color? borderColor;
  final Color? outlineColor;

  @override
  bool operator ==(Object other) =>
      other is GlassDarkOptics &&
      other.tint == tint &&
      other.tintColor == tintColor &&
      other.borderColor == borderColor &&
      other.outlineColor == outlineColor;

  @override
  int get hashCode => Object.hash(tint, tintColor, borderColor, outlineColor);
}

/// Fine-tuning of the glass (glass-layer.tsx `GlassOptics`). Every value left out is the kit's
/// own. Colours, the bend and the frost apply to clear glass. Changing a value redraws the glass
/// without rebuilding it, so it can follow a slider.
@immutable
class GlassOptics {
  const GlassOptics({
    this.tintColor,
    this.borderColor,
    this.borderWidth,
    this.outlineColor,
    this.outlineWidth,
    this.frostMix,
    this.frostEdge,
    this.saturation,
    this.clearBlur,
    this.clearBlurEdge,
    this.refraction,
    this.bendMode = GlassBendMode.edge,
    this.bendDepth,
    this.bendCurve,
    this.dispersion,
    this.magnify,
    this.zoom,
    this.rimShine,
    this.light,
    this.rim,
    this.rimWidth,
    this.bevel,
    this.fresnel,
    this.inner,
    this.reflection,
    this.caustic,
    this.mirror,
    this.cursorLight = true,
    this.shadow,
    this.shadowSoftness,
    this.shadowOffset,
    this.shadowFlush = false,
    this.cornerSmoothing,
    this.dark,
  });

  /// Tint colour. Default: white on a light page, black on a dark one.
  final Color? tintColor;

  /// A line just inside the rim; its alpha is its opacity (default: none). Width in px (default 1).
  final Color? borderColor;
  final double? borderWidth;

  /// An outline on the very edge, outside that line; its alpha is its opacity (default: none).
  /// Width in px (default 1).
  final Color? outlineColor;
  final double? outlineWidth;

  /// With a blur: how much of the frost shows over the sharp bend (0–1, default 1).
  final double? frostMix;

  /// With a blur: × the frost at the rim, where the glass bends (default 1).
  final double? frostEdge;

  /// Saturation of what shows through (default 1; 1.5 = more vivid, 0 = grey).
  final double? saturation;

  /// Without frost: blur of clear glass in its middle and at its rim, in mip levels
  /// (default 0.35 and 2.2).
  final double? clearBlur;
  final double? clearBlurEdge;

  /// The bend at the rim, × the kit's own (default 1; with [GlassBendMode.bezel], default 2).
  final double? refraction;
  final GlassBendMode bendMode;

  /// × how far in from the rim the bend reaches (default 1; see [GlassBendMode.bezel]).
  final double? bendDepth;

  /// How sharply the bend falls off from the rim inwards, an exponent (default 1.6).
  final double? bendCurve;

  /// Colour split at the rim (default 0.12; with [GlassBendMode.bezel], 0.6).
  final double? dispersion;

  /// Magnification of the middle (default 0).
  final double? magnify;

  /// With [GlassBendMode.bezel]: how many times larger the middle shows (default 1).
  final double? zoom;

  /// With [GlassBendMode.bezel]: the light on the rim, 0–1 (default 0).
  final double? rimShine;

  /// Light on the glass, all of it (0–3, default 1).
  final double? light;

  /// × the rim light and × its line's thickness (default 1).
  final double? rim;
  final double? rimWidth;

  /// × the width of the bevel that shades the rim (default 1).
  final double? bevel;

  /// × the fresnel glow, inner shading, top reflection and warm caustic (each default 1).
  final double? fresnel;
  final double? inner;
  final double? reflection;
  final double? caustic;

  /// Clear glass: × what the rim mirrors of the page around it (default 1, 0 = nothing).
  final double? mirror;

  /// The rim light leans towards the pointer (default true).
  final bool cursorLight;

  /// The drop shadow: × its strength, softness and offset (each default 1).
  final double? shadow;
  final double? shadowSoftness;
  final double? shadowOffset;

  /// The drop shadow begins right at the glass's edge, as a card's does.
  final bool shadowFlush;

  /// How far the corners are smoothed from round into a squircle, as Apple draws them (0–1,
  /// default 0: round). At 1 the curve starts about 1.5 × the radius from the corner and eases
  /// into the sides with no jump in curvature; the glass's shape, its frost and the plain look's
  /// clips all follow it.
  final double? cornerSmoothing;

  /// Dark glass (on a dark page): what differs.
  final GlassDarkOptics? dark;

  /// These optics with [other]'s values over them: each value [other] sets wins. Its `bendMode`,
  /// `cursorLight` and `shadowFlush` win where they differ from the defaults (edge, on, off).
  /// Dark glass merges the same way.
  GlassOptics merge(GlassOptics? other) {
    if (other == null) return this;
    final d = dark, od = other.dark;
    return GlassOptics(
      tintColor: other.tintColor ?? tintColor,
      borderColor: other.borderColor ?? borderColor,
      borderWidth: other.borderWidth ?? borderWidth,
      outlineColor: other.outlineColor ?? outlineColor,
      outlineWidth: other.outlineWidth ?? outlineWidth,
      frostMix: other.frostMix ?? frostMix,
      frostEdge: other.frostEdge ?? frostEdge,
      saturation: other.saturation ?? saturation,
      clearBlur: other.clearBlur ?? clearBlur,
      clearBlurEdge: other.clearBlurEdge ?? clearBlurEdge,
      refraction: other.refraction ?? refraction,
      bendMode: other.bendMode != GlassBendMode.edge ? other.bendMode : bendMode,
      bendDepth: other.bendDepth ?? bendDepth,
      bendCurve: other.bendCurve ?? bendCurve,
      dispersion: other.dispersion ?? dispersion,
      magnify: other.magnify ?? magnify,
      zoom: other.zoom ?? zoom,
      rimShine: other.rimShine ?? rimShine,
      light: other.light ?? light,
      rim: other.rim ?? rim,
      rimWidth: other.rimWidth ?? rimWidth,
      bevel: other.bevel ?? bevel,
      fresnel: other.fresnel ?? fresnel,
      inner: other.inner ?? inner,
      reflection: other.reflection ?? reflection,
      caustic: other.caustic ?? caustic,
      mirror: other.mirror ?? mirror,
      cursorLight: other.cursorLight && cursorLight,
      shadow: other.shadow ?? shadow,
      shadowSoftness: other.shadowSoftness ?? shadowSoftness,
      shadowOffset: other.shadowOffset ?? shadowOffset,
      shadowFlush: other.shadowFlush || shadowFlush,
      cornerSmoothing: other.cornerSmoothing ?? cornerSmoothing,
      dark: d == null || od == null
          ? od ?? d
          : GlassDarkOptics(
              tint: od.tint ?? d.tint,
              tintColor: od.tintColor ?? d.tintColor,
              borderColor: od.borderColor ?? d.borderColor,
              outlineColor: od.outlineColor ?? d.outlineColor,
            ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is GlassOptics &&
      other.tintColor == tintColor &&
      other.borderColor == borderColor &&
      other.borderWidth == borderWidth &&
      other.outlineColor == outlineColor &&
      other.outlineWidth == outlineWidth &&
      other.frostMix == frostMix &&
      other.frostEdge == frostEdge &&
      other.saturation == saturation &&
      other.clearBlur == clearBlur &&
      other.clearBlurEdge == clearBlurEdge &&
      other.refraction == refraction &&
      other.bendMode == bendMode &&
      other.bendDepth == bendDepth &&
      other.bendCurve == bendCurve &&
      other.dispersion == dispersion &&
      other.magnify == magnify &&
      other.zoom == zoom &&
      other.rimShine == rimShine &&
      other.light == light &&
      other.rim == rim &&
      other.rimWidth == rimWidth &&
      other.bevel == bevel &&
      other.fresnel == fresnel &&
      other.inner == inner &&
      other.reflection == reflection &&
      other.caustic == caustic &&
      other.mirror == mirror &&
      other.cursorLight == cursorLight &&
      other.shadow == shadow &&
      other.shadowSoftness == shadowSoftness &&
      other.shadowOffset == shadowOffset &&
      other.shadowFlush == shadowFlush &&
      other.cornerSmoothing == cornerSmoothing &&
      other.dark == dark;

  @override
  int get hashCode => Object.hashAll([
        tintColor, borderColor, borderWidth, outlineColor, outlineWidth, frostMix, frostEdge, saturation,
        clearBlur, clearBlurEdge, refraction, bendMode, bendDepth, bendCurve, dispersion, magnify, zoom,
        rimShine, light, rim, rimWidth, bevel, fresnel, inner, reflection, caustic, mirror, cursorLight,
        shadow, shadowSoftness, shadowOffset, shadowFlush, cornerSmoothing, dark,
      ]);
}
