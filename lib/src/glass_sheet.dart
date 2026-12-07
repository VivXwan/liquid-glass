import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'engine/outer_shadow.dart';
import 'engine/spring.dart';
import 'glass_card.dart';
import 'glass_hero.dart';
import 'glass_optics.dart';
import 'glass_popup.dart' show GlassSurfaceGlass;
import 'glass_scope.dart';

/// The sheet's glass: the dialog pane's (the surface glass, a hairline at its edge).
const _sheetOptics = GlassOptics(
  borderColor: Color(0x14000000),
  borderWidth: 0.3,
  frostMix: GlassSurfaceGlass.frostMix,
  frostEdge: GlassSurfaceGlass.frostEdge,
  saturation: GlassSurfaceGlass.saturation,
  bendDepth: GlassSurfaceGlass.bendDepth,
  bendCurve: GlassSurfaceGlass.bendCurve,
  dark: GlassDarkOptics(tintColor: Color(0xFF000000), borderColor: Color(0xC9FFFFFF)),
);

/// Shows a sheet of glass over the page, from the bottom, and returns what it is popped with.
///
/// It rests at one of [detents] (heights as fractions of the room below the status bar, small to
/// large; it opens at [initialDetent]) and is dragged between them by its grabber or by its
/// content: [builder] gets the sheet's [ScrollController], to give the content's scrollable, so a
/// list scrolls once the sheet is at its top and drags the sheet down from its own top. Dragged
/// or flung below the smallest, it closes. Below the largest detent it floats clear of the
/// screen's edges, rounded all round; at the largest it meets them.
///
/// Given [from] (the context of the control it opens from), it grows out of that control (the
/// popup's morph) and goes back into it when it closes; else it rises from the bottom. Under
/// reduced motion it fades.
///
/// ```dart
/// GlassButton(
///   onPressed: () => showGlassSheet(
///     context: context,
///     from: context,
///     builder: (context, scroll) => ListView(controller: scroll, children: [...]),
///   ),
///   child: const Text('Verses'),
/// )
/// ```
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required Widget Function(BuildContext context, ScrollController scroll) builder,
  List<double> detents = const [0.5, 1],
  int initialDetent = 0,
  BuildContext? from,
  double dim = 0.2,
  bool showGrabber = true,
  bool useRootNavigator = true,
  String? barrierLabel,
  String? semanticLabel,
}) {
  assert(detents.isNotEmpty && initialDetent >= 0 && initialDetent < detents.length);
  assert(() {
    for (var i = 1; i < detents.length; i++) {
      if (detents[i] <= detents[i - 1]) return false;
    }
    return detents.first > 0 && detents.last <= 1;
  }(), 'detents run small to large, within (0, 1]');
  Rect? origin;
  final box = from?.findRenderObject();
  if (box is RenderBox && box.attached && box.hasSize) origin = box.localToGlobal(Offset.zero) & box.size;
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  return navigator.push<T>(
    _GlassSheetRoute<T>(
      builder: builder,
      detents: detents,
      initialDetent: initialDetent,
      origin: origin,
      dim: dim.clamp(0.0, 1.0),
      showGrabber: showGrabber,
      semanticLabel: semanticLabel,
      barrierLabel: barrierLabel ?? MaterialLocalizations.of(context).modalBarrierDismissLabel,
      capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
      surface: GlassScope.surfaceOf(context),
    ),
  );
}

class _GlassSheetRoute<T> extends PopupRoute<T> {
  _GlassSheetRoute({
    required this.builder,
    required this.detents,
    required this.initialDetent,
    required this.origin,
    required this.dim,
    required this.showGrabber,
    required this.semanticLabel,
    required this.barrierLabel,
    required this.capturedThemes,
    required this.surface,
  });

  final Widget Function(BuildContext, ScrollController) builder;
  final List<double> detents;
  final int initialDetent;
  final Rect? origin;
  final double dim;
  final bool showGrabber;
  final String? semanticLabel;
  final CapturedThemes capturedThemes;
  final Color surface;

  @override
  final String? barrierLabel;

  @override
  bool get barrierDismissible => true;

  // The dim is drawn with the sheet, on the route's own time.
  @override
  Color? get barrierColor => null;

  @override
  Duration get transitionDuration => GlassHero.duration;

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 380);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    return capturedThemes.wrap(GlassScope(surface: surface, child: _Sheet(route: this)));
  }
}

class _Sheet extends StatefulWidget {
  const _Sheet({required this.route});
  final _GlassSheetRoute<dynamic> route;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  final _controller = DraggableScrollableController();
  bool _closing = false;

  /// The sheet's height as a fraction of the screen, as last laid out.
  double? _size;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_moved);
  }

  @override
  void dispose() {
    _controller.removeListener(_moved);
    _controller.dispose();
    super.dispose();
  }

  /// The sizes the sheet rests at (fractions of the screen), as last laid out.
  List<double> _sizes = const [];
  double _screen = 1;

  void _drag(DragUpdateDetails d) {
    if (!_controller.isAttached) return;
    _controller.jumpTo((_controller.size - d.delta.dy / _screen).clamp(0.0, _sizes.last));
  }

  /// Let go of the grabber: to the nearest detent, the next one down for a fling down (closed
  /// below the smallest), the next one up for a fling up.
  void _dragEnd(DragEndDetails d) {
    if (!_controller.isAttached) return;
    final v = d.velocity.pixelsPerSecond.dy;
    final now = _controller.size;
    final stops = [0.0, ..._sizes];
    double to;
    if (v > 700) {
      to = stops.lastWhere((s) => s < now - 0.01, orElse: () => 0);
    } else if (v < -700) {
      to = stops.firstWhere((s) => s > now + 0.01, orElse: () => _sizes.last);
    } else {
      to = stops.reduce((a, b) => (a - now).abs() <= (b - now).abs() ? a : b);
      if (to == 0 && now > _sizes.first * 0.5) to = _sizes.first;
    }
    _controller.animateTo(to, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
  }

  void _moved() {
    if (!_controller.isAttached) return;
    setState(() => _size = _controller.size);
    // Dragged or flung down to nothing: the sheet closes.
    if (_controller.size < 0.01 && !_closing && widget.route.isCurrent) {
      _closing = true;
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final mq = MediaQuery.of(context);
    final still = mq.disableAnimations;
    return LayoutBuilder(
      builder: (context, box) {
        final screen = box.biggest;
        // The room the detents measure: below the status bar, a little under it.
        final room = math.max(1.0, screen.height - mq.padding.top - 8);
        final sizes = [for (final d in route.detents) d * room / screen.height];
        final size = _size ?? sizes[route.initialDetent];
        _sizes = sizes;
        _screen = screen.height;
        // Below the top detent it floats; at it, it meets the edges.
        final flush = sizes.length < 2 ? (sizes.last >= 0.999 ? 1.0 : 0.0) : smooth(sizes[sizes.length - 2], sizes.last, size) * (sizes.last >= room / screen.height - 0.001 ? 1 : 0);
        final inset = lerp(8, 0, flush);
        final bottom = lerp(math.max(8.0, mq.padding.bottom), 0, flush);
        final radius = BorderRadius.vertical(top: const Radius.circular(38), bottom: Radius.circular(lerp(38, 0, flush)));
        final rest = Rect.fromLTRB(inset, screen.height * (1 - size), screen.width - inset, screen.height - bottom);

        final sheet = DraggableScrollableSheet(
          controller: _controller,
          initialChildSize: sizes[route.initialDetent],
          minChildSize: 0,
          maxChildSize: sizes.last,
          snap: true,
          snapSizes: sizes.length > 1 ? sizes.sublist(0, sizes.length - 1) : null,
          snapAnimationDuration: const Duration(milliseconds: 300),
          shouldCloseOnMinExtent: false,
          builder: (context, scroll) => Padding(
            padding: EdgeInsets.fromLTRB(inset, 0, inset, bottom),
            child: _Body(
              route: route,
              radius: radius,
              animation: route.animation!,
              hasOrigin: route.origin != null && !still,
              onDrag: _drag,
              onDragEnd: _dragEnd,
              child: route.builder(context, scroll),
            ),
          ),
        );

        return AnimatedBuilder(
          animation: route.animation!,
          builder: (context, child) {
            final a = route.animation!.value;
            final closing = route.animation!.status == AnimationStatus.reverse;
            final dimmed = ModalBarrier(
              color: Colors.black.withValues(alpha: route.dim * a),
              dismissible: true,
              semanticsLabel: route.barrierLabel,
            );
            final origin = route.origin;
            if (still) {
              return Stack(children: [dimmed, Opacity(key: const ValueKey('glass-sheet'), opacity: a, child: child)]);
            }
            if (origin == null) {
              // Rising from the bottom: out quick and settling, back down quicker.
              final t = (closing ? Curves.easeInCubic : Curves.easeOutCubic).transform(a);
              return Stack(children: [dimmed, FractionalTranslation(translation: Offset(0, (1 - t) * size), child: child)]);
            }
            // Out of the control: the glass flies from it to the sheet; the sheet's content comes
            // in over the last half.
            final flying = a < 1;
            final at = GlassMorphTween(begin: origin, end: rest, seconds: GlassHero.duration.inMicroseconds / 1e6).lerp(a)!;
            final shown = Interval(closing ? 0.6 : 0.45, 1, curve: Curves.easeOut).transform(a);
            return Stack(
              children: [
                dimmed,
                if (flying)
                  Positioned.fromRect(
                    rect: at,
                    child: _glass(
                      context,
                      BorderRadius.circular(lerp(math.min(origin.shortestSide / 2, 38), 38, smooth(0, 0.6, a))),
                      null,
                    ),
                  ),
                // One tree in flight and landed: the sheet keeps its place in it (and its scroll).
                ClipRRect(
                  key: const ValueKey('glass-sheet'),
                  clipper: flying ? _FlightClip(at, 38 * smooth(0, 0.6, a)) : null,
                  clipBehavior: flying ? Clip.antiAlias : Clip.none,
                  child: Opacity(opacity: flying ? shown : 1, child: child),
                ),
              ],
            );
          },
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: route.semanticLabel,
            child: sheet,
          ),
        );
      },
    );
  }
}

/// The sheet's glass, its grabber and its content.
class _Body extends StatelessWidget {
  const _Body({
    required this.route,
    required this.radius,
    required this.animation,
    required this.hasOrigin,
    required this.onDrag,
    required this.onDragEnd,
    required this.child,
  });
  final _GlassSheetRoute<dynamic> route;
  final BorderRadius radius;
  final Animation<double> animation;
  final bool hasOrigin;
  final GestureDragUpdateCallback onDrag;
  final GestureDragEndCallback onDragEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF171717);
    final content = DefaultTextStyle.merge(
      style: TextStyle(color: ink),
      child: IconTheme.merge(
        data: IconThemeData(color: ink),
        child: Stack(
          children: [
            Positioned.fill(child: ClipRRect(borderRadius: radius, child: Material(type: MaterialType.transparency, child: child))),
            if (route.showGrabber)
              // The grabber, and a strip across the top that drags the sheet as it does.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 24,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragUpdate: onDrag,
                  onVerticalDragEnd: onDragEnd,
                  child: Align(
                    alignment: const Alignment(0, -0.2),
                    child: Container(
                      key: const ValueKey('glass-sheet-grabber'),
                      width: 36,
                      height: 5,
                      decoration: BoxDecoration(color: ink.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    // While the glass flies out of its control, the flight draws it; the sheet's own comes in
    // as it lands.
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => _glass(context, radius, content, hidden: hasOrigin && animation.value < 1),
    );
  }
}

/// The sheet's glass at [radius], with [child] on it.
Widget _glass(BuildContext context, BorderRadius radius, Widget? child, {bool hidden = false}) {
  if (hidden) return child ?? const SizedBox.expand();
  return CustomPaint(
    painter: OuterShadow(radius, Directionality.of(context), GlassCard.shadow),
    child: GlassCard(
      tint: GlassSurfaceGlass.tint,
      blur: GlassSurfaceGlass.blur,
      optics: _sheetOptics,
      borderRadius: radius,
      shadows: const [],
      child: child ?? const SizedBox.expand(),
    ),
  );
}

class _FlightClip extends CustomClipper<RRect> {
  _FlightClip(this.rect, this.radius);
  final Rect rect;
  final double radius;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(rect, Radius.circular(math.min(radius, rect.shortestSide / 2)));

  @override
  bool shouldReclip(_FlightClip old) => old.rect != rect || old.radius != radius;
}
