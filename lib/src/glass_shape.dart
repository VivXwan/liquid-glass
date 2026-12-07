import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'engine/constants.dart';
import 'engine/corners.dart';
import 'engine/plain_glass.dart';
import 'engine/glass_lens.dart';
import 'engine/glass_program.dart';
import 'engine/render_glass.dart';
import 'engine/spring.dart';
import 'glass_optics.dart';
import 'glass_scope.dart';
import 'glass_theme.dart';

/// A second body of glass melted into a [GlassShape]'s: a rounded box joined to it by a bridge
/// as soft as [softness] (px; 0: two shapes apart), drawn in towards a neck at [neck] (x from the
/// body's centre, and how wide it lets the bridge be) when given.
@immutable
class GlassShapeBlob {
  const GlassShapeBlob({required this.rect, this.radius, this.softness = 0, this.neck});

  /// Where it lies in the shape's box.
  final Rect rect;

  /// Its corners. Left out: round (half its shorter side).
  final double? radius;
  final double softness;
  final ({double x, double width})? neck;

  @override
  bool operator ==(Object other) =>
      other is GlassShapeBlob && other.rect == rect && other.radius == radius && other.softness == softness && other.neck == neck;

  @override
  int get hashCode => Object.hash(rect, radius, softness, neck);
}

/// Clear glass of a shape you give it, drawn over its whole box: a rounded [body] anywhere in
/// the box, and a [blob] melted into it (or apart from it). No press, swell or motion of its own:
/// move it by building it again (the refresh drop of [GlassRefreshIndicator] is one).
///
/// The look is the theme's clear glass ([GlassTheme], its optics under [optics]) at rest, on the
/// page colour of [GlassScope]; leave room in the box below the body for its shadow. Where glass
/// cannot be drawn, or is drawn plainly, the body and the blob are filled as the plain look
/// fills glass.
class GlassShape extends StatelessWidget {
  const GlassShape({
    super.key,
    required this.body,
    this.radius,
    this.blob,
    this.tint = 0.6,
    this.optics = const GlassOptics(),
    this.child,
  });

  /// Where the body lies in this widget's box.
  final Rect body;

  /// Its corners. Left out: round (half its shorter side).
  final double? radius;
  final GlassShapeBlob? blob;

  /// How much of the glass's colour covers what shows through it (as [GlassLayer.tint]).
  final double tint;
  final GlassOptics optics;

  /// Painted over the glass, filling this widget's box.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final plain = GlassScope.plainOf(context);
    final program = plain ? null : GlassProgram.program;
    final surface = GlassScope.surfaceOf(context);
    final theme = GlassTheme.of(context);
    final o = identical(theme.optics, GlassTheme.clear.optics) ? optics : theme.optics.merge(optics);
    final Widget glass = program == null
        ? _Plain(body: body, radius: radius, blob: blob, surface: surface, smoothing: o.cornerSmoothing ?? 0)
        : LayoutBuilder(
            builder: (context, box) => GlassCanvas(
              program: program,
              lens: _lens(box.biggest, rgbOf(surface), o, MediaQuery.sizeOf(context)),
            ),
          );
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(child: IgnorePointer(child: glass)),
        child ?? const SizedBox.expand(),
      ],
    );
  }

  GlassLens _lens(Size box, Rgb surface, GlassOptics o, Size viewport) {
    final light = luminanceOf(surface) > 0.5;
    final custom = o.tintColor ?? (light ? null : o.dark?.tintColor);
    final color = custom != null ? rgbOf(custom) : (light ? (r: 1.0, g: 1.0, b: 1.0) : (r: 0.0, g: 0.0, b: 0.0));
    final darkGlass = luminanceOf(color) <= 0.5;
    final hx = math.max(0.5, body.width / 2), hy = math.max(0.5, body.height / 2);
    final rest = math.max(1.0, math.min(body.width, body.height));
    final unit = rest / designHeight;
    final radius = math.min(this.radius ?? math.min(hx, hy), math.min(hx, hy));
    final b = blob;
    final line = darkGlass ? (o.dark?.borderColor ?? o.borderColor) : o.borderColor;
    return GlassLens(
      width: box.width,
      height: box.height,
      unit: unit,
      cx: body.center.dx,
      cy: body.center.dy,
      hx: hx,
      hy: hy,
      radius: radius,
      blob: b == null
          ? null
          : GlassBlob(
              x: b.rect.center.dx - body.center.dx,
              y: b.rect.center.dy - body.center.dy,
              hx: math.max(0.5, b.rect.width / 2),
              hy: math.max(0.5, b.rect.height / 2),
              r: math.min(b.radius ?? b.rect.shortestSide / 2, b.rect.shortestSide / 2),
              k: math.max(0.0, b.softness),
              neck: b.neck == null ? null : (x: b.neck!.x, w: math.max(0.5, b.neck!.width)),
            ),
      bevel: designHeight * 0.42 * math.max(0.05, o.bevel ?? 1),
      shadow: 0.12 * 0.55 * math.max(0.0, o.shadow ?? 1),
      shadowSoftness: 34 * 0.6 * math.max(0.05, o.shadowSoftness ?? 1),
      shadowOffset: 22 * 0.5 * math.max(0.0, o.shadowOffset ?? 1),
      tune: GlassTune(
        rim: o.rim ?? 1,
        rimWidth: o.rimWidth ?? 1,
        fresnel: o.fresnel ?? 1,
        inner: o.inner ?? 1,
        reflection: o.reflection ?? 1,
        caustic: o.caustic ?? 1,
        mirror: o.mirror ?? 1,
        bendCurve: o.bendCurve ?? 1.6,
        bendDepth: o.bendDepth ?? 1,
        saturation: o.saturation ?? 1,
        frostEdge: o.frostEdge ?? 1,
        cornerSmoothing: o.cornerSmoothing ?? 0,
      ),
      color: color,
      surface: surface,
      border: line != null && line.a > 0 ? rgbOf(line) : null,
      borderAlpha: line != null && line.a > 0 ? line.a : 1,
      refraction: GlassRefraction(
        refract: 44 * math.max(0.0, o.refraction ?? 1),
        magnify: math.max(0.0, o.magnify ?? 0),
        dispersion: math.max(0.0, o.dispersion ?? 0.12),
        blurCenter: math.max(0.0, o.clearBlur ?? 0.35),
        blurEdge: math.max(0.0, o.clearBlurEdge ?? 2.2),
        frost: clamp01(darkGlass ? (o.dark?.tint ?? tint) : tint),
      ),
      mirrorHeight: rest,
    );
  }
}

/// The plain look: the body and the blob filled as glass is where it cannot be drawn.
class _Plain extends StatelessWidget {
  const _Plain({required this.body, required this.radius, required this.blob, required this.surface, required this.smoothing});
  final double smoothing;
  final Rect body;
  final double? radius;
  final GlassShapeBlob? blob;
  final Color surface;

  @override
  Widget build(BuildContext context) {
    final dark = ThemeData.estimateBrightnessForColor(surface) == Brightness.dark;
    Decoration look(Rect r, double? radius) => glassFill(
          color: dark ? Colors.white.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.6),
          radius: BorderRadius.circular(math.min(radius ?? r.shortestSide / 2, r.shortestSide / 2)),
          line: dark ? Colors.white.withValues(alpha: 0.15) : Colors.black.withValues(alpha: 0.1),
          smoothing: smoothing,
        );
    final b = blob;
    final rich = !GlassScope.plainOf(context);
    Widget part(Rect r, double? radius) => rich
        ? PlainGlass(
            radius: BorderRadius.circular(math.min(radius ?? r.shortestSide / 2, r.shortestSide / 2)),
            smoothing: smoothing,
            dark: dark,
            color: dark ? const Color(0x24FFFFFF) : const Color(0x80FFFFFF),
          )
        : DecoratedBox(decoration: look(r, radius));
    return Stack(
      children: [
        if (b != null) Positioned.fromRect(rect: b.rect, child: part(b.rect, b.radius)),
        Positioned.fromRect(rect: body, child: part(body, radius)),
      ],
    );
  }
}
