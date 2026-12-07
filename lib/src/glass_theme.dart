import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'glass_optics.dart';

/// The app's glass, in its [ThemeData] (`ThemeData(extensions: [GlassTheme.frosted])`): the page
/// colour the glass sits on, optics under every glass's own, a least frost for clear glass, and
/// whether presses and snaps are felt.
///
/// ```dart
/// MaterialApp(
///   theme: ThemeData(extensions: const [GlassTheme.ios]),
///   darkTheme: ThemeData.dark().copyWith(extensions: [GlassTheme.ios.copyWith(surface: const Color(0xFF0A0A0A))]),
/// )
/// ```
///
/// With [surface] set, a [GlassScope] is needed only where a panel of another colour sits under
/// glass. A glass's own optics and a component's own look (a toast's, a popup's) win over the
/// theme's; the theme sets what they leave out.
@immutable
class GlassTheme extends ThemeExtension<GlassTheme> {
  const GlassTheme({
    this.surface,
    this.optics = const GlassOptics(),
    this.blur = 0,
    this.reduceTransparency,
    this.haptics = true,
    this.quality = GlassQuality.full,
  });

  /// The colour the glass sits on. Left out: the theme's scaffold background.
  final Color? surface;

  /// Optics under every glass's own ([GlassOptics.merge]): each value a glass sets wins.
  final GlassOptics optics;

  /// The least frost of clear glass, px: a glass with less blurs this much (0: as each glass says).
  final double blur;

  /// Draws all glass plainly ([GlassScope.reduceTransparency]). Left out: the system's high
  /// contrast.
  final bool? reduceTransparency;

  /// Whether presses, toggles, snaps and a confirmed slide are felt (a light tap of the phone).
  final bool haptics;

  /// How much each glass reads to draw itself: [GlassQuality.low] for slow phones, or while the
  /// system saves power (the app knows: a battery plugin's power-save state, say).
  final GlassQuality quality;

  /// The kit's own glass: clear, bending at the rim, lit from above.
  static const clear = GlassTheme();

  /// Frosted: a soft blur through every clear glass, colours a little richer.
  static const frosted = GlassTheme(blur: 8, optics: GlassOptics(frostMix: 0.9, frostEdge: 1.15, saturation: 1.4));

  /// Glass with a cast of [color] (light on a light page; [darkColor], or a deep shade of it, on a
  /// dark one).
  static GlassTheme tinted(Color color, {Color? darkColor}) => GlassTheme(
        optics: GlassOptics(
          tintColor: color,
          saturation: 1.2,
          dark: GlassDarkOptics(tintColor: darkColor ?? Color.lerp(color, const Color(0xFF000000), 0.7)),
        ),
      );

  /// Near Apple's Liquid Glass: a rounded bezel that bends the page in at the rim with its colours
  /// split, a lit rim, and the middle a touch larger.
  static const ios = GlassTheme(
    optics: GlassOptics(bendMode: GlassBendMode.bezel, bendDepth: 0.45, refraction: 2, dispersion: 0.6, zoom: 1.04, rimShine: 0.6, saturation: 1.3, cornerSmoothing: 1),
  );

  /// The theme at [context], or [clear] where none is set.
  static GlassTheme of(BuildContext context) => Theme.of(context).extension<GlassTheme>() ?? clear;

  @override
  GlassTheme copyWith({Color? surface, GlassOptics? optics, double? blur, bool? reduceTransparency, bool? haptics, GlassQuality? quality}) =>
      GlassTheme(
        surface: surface ?? this.surface,
        optics: optics ?? this.optics,
        blur: blur ?? this.blur,
        reduceTransparency: reduceTransparency ?? this.reduceTransparency,
        haptics: haptics ?? this.haptics,
        quality: quality ?? this.quality,
      );

  /// Between two themes: the colour and the blur run, the rest changes half-way.
  @override
  GlassTheme lerp(GlassTheme? other, double t) {
    if (other == null) return this;
    final near = t < 0.5 ? this : other;
    return GlassTheme(
      surface: Color.lerp(surface, other.surface, t),
      optics: near.optics,
      blur: lerpDouble(blur, other.blur, t)!,
      reduceTransparency: near.reduceTransparency,
      haptics: near.haptics,
      quality: near.quality,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is GlassTheme && other.surface == surface && other.optics == optics && other.blur == blur && other.reduceTransparency == reduceTransparency && other.haptics == haptics && other.quality == quality;

  @override
  int get hashCode => Object.hash(surface, optics, blur, reduceTransparency, haptics, quality);
}

/// How much each glass reads of what lies behind it ([GlassTheme.quality]).
enum GlassQuality {
  /// As the original draws it.
  full,

  /// About a third of the reads: each blurred read of the backdrop one read (the bend's softening
  /// at the rim is a little grainier), the rim's mirror from half as many, a shader frost from 12
  /// in place of 32. The shapes, light and motion are the same.
  low,

  /// Full until frames run late while glass is shown, then low until they have kept time a
  /// while ([GlassAdaptiveQuality] says when, for the whole app).
  adaptive,
}
