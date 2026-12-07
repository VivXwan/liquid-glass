import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'engine/constants.dart';
import 'engine/outer_shadow.dart';
import 'engine/spring.dart';
import 'glass_card.dart';
import 'glass_layer.dart';
import 'glass_optics.dart';
import 'glass_scope.dart';

/// A shape of glass that goes from one screen to the next: a [Hero] whose flight is the popup's
/// morph (glass-popup.tsx, `opening: morph`). The axis that changes most leads, quick and
/// steady; the other follows on a spring that overshoots a little and swings back; the corners
/// come round to the new shape's last. What is on the glass goes with it: the old content
/// blurs out as it is stretched, the new one comes into focus as the glass settles round it.
///
/// Give the two ends the same [tag], one on each route:
///
/// ```dart
/// // On the list:
/// GlassHero(tag: 'isha', borderRadius: BorderRadius.circular(16), child: ListTile(title: Text('Isha')))
/// // On the page it opens:
/// GlassHero(tag: 'isha', borderRadius: BorderRadius.circular(28), child: Verses(of: 'Isha'))
/// ```
///
/// The flight takes the route's own time: about half a second ([GlassHero.duration], as
/// [GlassHeroRoute] has) lets the following side swing and settle; a [MaterialPageRoute]'s 300 ms
/// plays it brisker. Popping flies it back the same way. The glass in flight is the new end's
/// (its material, tint, colour and optics), on the page colour where it lands. Under reduced
/// motion the shape moves straight, and the content only crosses over.
class GlassHero extends StatelessWidget {
  const GlassHero({
    super.key,
    required this.tag,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.material = GlassMaterial.clear,
    this.tint = 0.6,
    this.blur = 0,
    this.color,
    this.optics = const GlassOptics(),
    this.swell = false,
  });

  /// The same on both ends of a flight, and unique on each route.
  final Object tag;
  final Widget child;

  /// The glass's corners (one radius: the largest of these).
  final BorderRadius borderRadius;
  final GlassMaterial material;
  final double tint, blur;
  final Color? color;
  final GlassOptics optics;

  /// Swell on hover and grow when pressed, as a button does. Default: still, as a card is.
  final bool swell;

  /// A route time that suits the morph.
  static const duration = Duration(milliseconds: 520);

  double get _radius => [borderRadius.topLeft, borderRadius.topRight, borderRadius.bottomLeft, borderRadius.bottomRight].map((r) => r.x).reduce(math.max);

  /// The glass, shaded as a card is: tall glass's own shadow would reach far below it, so it
  /// gives way to the card's soft one, painted around it.
  Widget _glass({required Widget child, BorderRadius? radius, bool swell = false}) => CustomPaint(
        painter: OuterShadow(radius ?? borderRadius, TextDirection.ltr, GlassCard.shadow),
        child: GlassLayer(
          material: material,
          tint: tint,
          blur: blur,
          color: color,
          optics: const GlassOptics(shadow: 0).merge(optics),
          borderRadius: radius ?? borderRadius,
          swell: swell,
          pull: swell,
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final route = ModalRoute.of(context);
    final seconds = (route is PageRoute ? route.transitionDuration : duration).inMicroseconds / 1e6;
    return Hero(
      tag: tag,
      // The springs are the easing: the flight runs on the route's time as it is.
      curve: Curves.linear,
      reverseCurve: Curves.linear,
      createRectTween: (a, b) => still ? RectTween(begin: a, end: b) : GlassMorphTween(begin: a, end: b, seconds: seconds),
      flightShuttleBuilder: (flightContext, animation, direction, fromContext, toContext) {
        final from = (fromContext.widget as Hero).child as _HeroGlass;
        final to = (toContext.widget as Hero).child as _HeroGlass;
        final surface = GlassScope.surfaceOf(toContext);
        return InheritedTheme.captureAll(
          toContext,
          GlassScope(
            surface: surface,
            child: _Flight(
              animation: direction == HeroFlightDirection.push ? animation : ReverseAnimation(animation),
              from: from,
              to: to,
              fromSize: (fromContext.findRenderObject() as RenderBox?)?.size,
              toSize: (toContext.findRenderObject() as RenderBox?)?.size,
              seconds: seconds,
              still: still,
            ),
          ),
        );
      },
      child: _HeroGlass(hero: this, content: child, child: _glass(swell: swell, child: child)),
    );
  }
}

/// A [GlassHero]'s own glass, carrying the hero for its flight.
class _HeroGlass extends StatelessWidget {
  const _HeroGlass({required this.hero, required this.content, required this.child});
  final GlassHero hero;
  final Widget content, child;

  @override
  Widget build(BuildContext context) => child;
}

/// The popup's morph springs, sampled over a flight of [seconds] and brought exactly home at its
/// end: `lead` (the axis that changes most), `follow` (the other, overshooting) and `calm` (the
/// corners).
class _Morph {
  _Morph(double seconds) : _n = math.max(2, (seconds * 240).round()) {
    final lead = Spring(), follow = Spring(), calm = Spring();
    final dt = seconds / _n;
    for (var i = 0; i <= _n; i++) {
      _lead.add(lead.x);
      _follow.add(follow.x);
      _calm.add(calm.x);
      lead.step(1, const SpringSpec(Morph.openSpeed, Morph.openDamping), dt);
      follow.step(1, const SpringSpec(Morph.crossSpeed, Morph.crossDamping), dt);
      calm.step(1, const SpringSpec(Morph.calmSpeed, 1), dt);
    }
  }

  final int _n;
  final _lead = <double>[], _follow = <double>[], _calm = <double>[];

  static final _cache = <int, _Morph>{};
  static _Morph of(double seconds) => _cache.putIfAbsent((seconds * 1000).round(), () => _Morph(seconds));

  double _at(List<double> xs, double t) {
    final f = clamp01(t) * _n;
    final i = f.floor().clamp(0, _n - 1);
    final x = lerp(xs[i], xs[i + 1], f - i);
    // What the spring has still to go at the end is made up over the flight.
    return x + (1 - xs[_n]) * smooth(0, 1, t);
  }

  ({double lead, double follow, double calm}) at(double t) => (lead: _at(_lead, t), follow: _at(_follow, t), calm: _at(_calm, t));
}

/// Where a [GlassHero] is on its flight: each side of its rect on the popup's morph, the axis
/// that changes most leading.
class GlassMorphTween extends RectTween {
  GlassMorphTween({super.begin, super.end, this.seconds = 0.52});

  /// The flight's length, for the springs' time.
  final double seconds;

  @override
  Rect? lerp(double t) {
    final a = begin, b = end;
    if (a == null || b == null) return super.lerp(t);
    final m = _Morph.of(seconds).at(t);
    final tall = (b.height - a.height).abs() >= (b.width - a.width).abs();
    final px = tall ? m.follow : m.lead, py = tall ? m.lead : m.follow;
    final cx = ui.lerpDouble(a.center.dx, b.center.dx, px)!;
    final cy = ui.lerpDouble(a.center.dy, b.center.dy, py)!;
    final hx = math.max(ui.lerpDouble(a.width / 2, b.width / 2, px)!, 1.0);
    final hy = math.max(ui.lerpDouble(a.height / 2, b.height / 2, py)!, 1.0);
    return Rect.fromCenter(center: Offset(cx, cy), width: 2 * hx, height: 2 * hy);
  }
}

/// The glass in flight: the new end's glass at the flight's rect, its corners coming round to
/// the new shape's, and both ends' content on it, each kept at its own size and stretched
/// a little with the glass.
class _Flight extends StatelessWidget {
  const _Flight({
    required this.animation,
    required this.from,
    required this.to,
    required this.fromSize,
    required this.toSize,
    required this.seconds,
    required this.still,
  });

  /// 0 at the end the flight leaves, 1 where it lands.
  final Animation<double> animation;
  final _HeroGlass from, to;
  final Size? fromSize, toSize;
  final double seconds;
  final bool still;

  /// A content is stretched at most this much off its even size (the popup's `_maxStretch`).
  static const _maxStretch = 1.06;

  Widget _content(Widget child, Size? own, Size now, double opacity, double blur) {
    if (opacity <= 0.004 || own == null || own.isEmpty) return const SizedBox.shrink();
    final fx = now.width / own.width, fy = now.height / own.height;
    final even = math.sqrt(fx * fy);
    final sx = even * clamp01(fx / even, 1 / _maxStretch, _maxStretch);
    final sy = even * clamp01(fy / even, 1 / _maxStretch, _maxStretch);
    Widget c = OverflowBox(
      minWidth: own.width,
      maxWidth: own.width,
      minHeight: own.height,
      maxHeight: own.height,
      child: Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(sx, sy, 1), child: child),
    );
    if (blur > 0.05) c = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal), child: c);
    return Opacity(opacity: clamp01(opacity), child: c);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = clamp01(animation.value);
        final m = still ? (lead: t, follow: t, calm: t) : _Morph.of(seconds).at(t);
        // The old content is gone early, blurring as it goes; the new one comes in as the
        // glass nears its shape, sharpening (Morph.labelOut, contentFade, contentBlur).
        final out = 1 - smooth(0, 0.35, m.lead);
        final inn = smooth(0.3, 0.9, m.lead);
        return LayoutBuilder(builder: (context, box) {
          final now = box.biggest;
          final r = math.min(lerp(from.hero._radius, to.hero._radius, clamp01(m.calm)), now.shortestSide / 2);
          final fromChild = from.content;
          final toChild = to.content;
          return to.hero._glass(
            radius: BorderRadius.circular(math.max(r, 0)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(math.max(r, 0)),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  _content(fromChild, fromSize, now, out, still ? 0 : Morph.contentBlur * (1 - out)),
                  _content(toChild, toSize, now, inn, still ? 0 : Morph.contentBlur * (1 - inn)),
                ],
              ),
            ),
          );
        });
      },
    );
  }
}

/// A route for screens that share [GlassHero]s: the next page fades in over the last while the
/// glass flies, for [GlassHero.duration].
class GlassHeroRoute<T> extends PageRouteBuilder<T> {
  GlassHeroRoute({required WidgetBuilder builder, super.settings})
      : super(
          transitionDuration: GlassHero.duration,
          reverseTransitionDuration: GlassHero.duration,
          pageBuilder: (context, _, _) => builder(context),
          transitionsBuilder: (context, animation, _, child) =>
              FadeTransition(opacity: CurvedAnimation(parent: animation, curve: const Interval(0.1, 0.7, curve: Curves.easeOut)), child: child),
        );
}
