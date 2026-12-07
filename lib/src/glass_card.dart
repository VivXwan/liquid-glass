import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'engine/outer_shadow.dart';
import 'glass_layer.dart';
import 'engine/corners.dart';
import 'engine/plain_glass.dart';
import 'glass_optics.dart';
import 'glass_theme.dart';
import 'glass_scope.dart';

/// A card of liquid glass (glass-card.tsx). Your content sits on it; its face frosts and tints
/// whatever lies behind it, so the text stays readable, and its rim pulls the backdrop towards
/// the centre. It holds still under the pointer: a card holds content, it is not a button.
///
/// ```dart
/// GlassCard(width: 256, padding: EdgeInsets.all(20), child: ...)           // frosted glass
/// GlassCard(blur: 0, tint: 0.3, child: ...)                                 // clearer glass
/// GlassCard(material: GlassMaterial.tinted, color: Colors.lightBlue, child: ...)
/// ```
///
/// Text and icons on it take the glass's tone: near-black on light glass, white on dark glass
/// (the card on a dark page). A [GlassChoice] in it lights it softly around itself.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    this.child,
    this.material = GlassMaterial.clear,
    this.tint,
    this.blur = 3,
    this.color,
    this.optics,
    this.borderRadius = const BorderRadius.all(Radius.circular(28)),
    this.width,
    this.height,
    this.padding,
    this.shadows = shadow,
  });

  final Widget? child;

  /// [GlassMaterial.clear] (default) frosts and bends what lies behind; [GlassMaterial.tinted]
  /// is the card in its own [color].
  final GlassMaterial material;

  /// Clear glass: how much tint covers what lies behind (0–1). Left out: 0.85 of white on a
  /// light page, 0.62 of a dark grey on a dark one; yours applies to both.
  final double? tint;

  /// Clear glass: how much what lies behind is frosted, in px as CSS `blur()` (default 3). 0
  /// shows it sharp.
  final double blur;

  /// Tinted glass: its colour.
  final Color? color;

  /// Fine-tuning of the glass, merged over the card's own ([GlassOptics.merge]).
  final GlassOptics? optics;

  /// The corners (default 28).
  final BorderRadius borderRadius;

  final double? width, height;
  final EdgeInsetsGeometry? padding;

  /// The shadow under it, painted only outside it (default [shadow]).
  final List<ShadowLayer> shadows;

  /// The card's own glass (CARD_OPTICS): the rim pulls the backdrop towards the centre by 6.5%
  /// of the viewport, fading as (1 − d / (0.7 × half))^12, so the bend stays close to the edge;
  /// then a frost over the bent picture, 1.5 times as saturated, under the tint. Light glass
  /// draws no line at its edge; dark glass has a white line at 45% just inside its rim, 0.95 px
  /// wide, and a 0.1 px black outline at 17% on its very edge. No colour split, no light, and
  /// the glass's own shadow gives way to the card's ([shadow]).
  static const optics0 = GlassOptics(
    bendMode: GlassBendMode.radial,
    borderColor: Color(0x00000000),
    borderWidth: 0.95,
    outlineColor: Color(0x00000000),
    outlineWidth: 0.1,
    frostMix: 1,
    frostEdge: 1,
    saturation: 1.5,
    refraction: 1,
    bendDepth: 0.7,
    bendCurve: 12,
    dispersion: 0,
    magnify: 0,
    light: 0,
    cursorLight: false,
    shadow: 0,
  );

  /// Light glass's tint, and dark glass's own (DARK).
  static const lightTint = 0.85;
  static const darkTint = 0.62;
  static const darkColor = Color(0xFF282828);
  static const darkBorder = Color(0x73FFFFFF);
  static const darkOutline = Color(0x2B000000);

  /// The card's drop shadow, as CSS (SHADOW): two soft layers under it, so it reads the same at
  /// every card size. Painted only outside the card.
  static const List<ShadowLayer> shadow = [
    (y: 16.5, blur: 36, spread: 0, color: Color(0x14000000)),
    (y: 26.4, blur: 55.9, spread: 0, color: Color(0x14000000)),
  ];

  @override
  Widget build(BuildContext context) {
    final o = optics;
    // Yours over the card's own. Dark glass has its own tint, line and outline; a `tint`, or a
    // line or outline colour of yours, applies to it too.
    final base = optics0.merge(o);
    final glass = base.merge(
      GlassOptics(
        bendMode: base.bendMode,
        cursorLight: base.cursorLight,
        dark: GlassDarkOptics(
          tint: o?.dark?.tint ?? tint ?? darkTint,
          tintColor: o?.dark?.tintColor ?? darkColor,
          borderColor: o?.dark?.borderColor ?? o?.borderColor ?? darkBorder,
          outlineColor: o?.dark?.outlineColor ?? o?.outlineColor ?? darkOutline,
        ),
      ),
    );
    final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    final cover = (tint ?? (dark ? darkTint : lightTint)).clamp(0.0, 1.0);
    return CustomPaint(
      painter: OuterShadow(borderRadius, direction, shadows),
      child: GlassLayer(
        material: material,
        tint: tint ?? lightTint,
        blur: blur,
        color: color,
        swell: false,
        borderRadius: borderRadius,
        optics: glass,
        fallback: material == GlassMaterial.clear ? _Fallback(radius: borderRadius, dark: dark, cover: cover, blur: blur, smoothing: GlassTheme.of(context).optics.merge(glass).cornerSmoothing ?? 0) : null,
        child: Builder(
          builder: (context) {
            final ink = GlassTone.of(context) == GlassTone.dark ? Colors.white : const Color(0xFF171717);
            return DefaultTextStyle.merge(
              style: TextStyle(color: ink),
              child: IconTheme.merge(
                data: IconThemeData(color: ink),
                child: Container(width: width, height: height, padding: padding, child: child),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The card where glass is not drawn (its CSS look): a white cover at the tint (dark grey on a
/// dark page, with a white line at 45%) over the backdrop blurred and 1.5 times as saturated.
class _Fallback extends StatelessWidget {
  const _Fallback({required this.radius, required this.dark, required this.cover, required this.blur, this.smoothing = 0});
  final BorderRadius radius;
  final double smoothing;
  final bool dark;
  final double cover, blur;

  @override
  Widget build(BuildContext context) {
    if (!GlassScope.plainOf(context)) {
      // Where the shader cannot run: lit at the rim, with a sheen.
      return PlainGlass(
        radius: radius,
        smoothing: smoothing,
        dark: dark,
        blur: blur,
        color: (dark ? GlassCard.darkColor : Colors.white).withValues(alpha: cover),
      );
    }
    const s = 1.5, r = 0.2126 * (1 - s), g = 0.7152 * (1 - s), b = 0.0722 * (1 - s);
    final saturate = const ui.ColorFilter.matrix([
      r + s, g, b, 0, 0, //
      r, g + s, b, 0, 0,
      r, g, b + s, 0, 0,
      0, 0, 0, 1, 0,
    ]);
    return clipGlass(
      radius: radius,
      smoothing: smoothing,
      child: BackdropFilter(
        filter: blur > 0 ? ui.ImageFilter.compose(outer: saturate, inner: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur)) : saturate,
        child: DecoratedBox(
          decoration: glassFill(
            color: (dark ? GlassCard.darkColor : Colors.white).withValues(alpha: cover),
            radius: radius,
            line: dark ? GlassCard.darkBorder : const Color(0x00000000),
            smoothing: smoothing,
          ),
        ),
      ),
    );
  }
}
