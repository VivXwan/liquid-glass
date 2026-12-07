import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'engine/spring.dart';
import 'glass_card.dart';
import 'glass_haptics.dart';
import 'glass_menu.dart';
import 'glass_popup.dart';
import 'glass_scope.dart';

/// A menu for a thing on the page (iOS's context menu): long-pressed or right-clicked, [child]
/// lifts a little, the page behind it dims and blurs, and a card of glass opens beside it with
/// [items], the entries of a [GlassMenu] ([GlassMenuItem]s, [GlassMenuSeparator]s, groups,
/// checks, radios, submenus). A choice, a tap off the menu or Escape closes it.
///
/// The menu opens below the child where there is room, else above it; where there is room
/// neither way, the child is drawn up the screen to make it. The lifted child is [child] built
/// again over the page (as Cupertino's context menu does), so state of its own does not go with it.
///
/// ```dart
/// GlassContextMenu(
///   items: [
///     GlassMenuItem(icon: Icon(Icons.bookmark_border), label: Text('Save verse'), onSelected: save),
///     GlassMenuItem(icon: Icon(Icons.share_outlined), label: Text('Share'), onSelected: share),
///     GlassMenuSeparator(),
///     GlassMenuItem(icon: Icon(Icons.delete_outline), label: Text('Remove'), destructive: true, onSelected: remove),
///   ],
///   child: VerseCard(verse),
/// )
/// ```
class GlassContextMenu extends StatefulWidget {
  const GlassContextMenu({
    super.key,
    required this.child,
    required this.items,
    this.enabled = true,
    this.minWidth = 220,
    this.lift = 1.04,
    this.dim = 0.18,
    this.blur = 8,
  });

  final Widget child;
  final List<Widget> items;
  final bool enabled;

  /// The menu's least width.
  final double minWidth;

  /// How much larger the child is drawn while its menu is open.
  final double lift;

  /// How dark the page behind goes (black's alpha; a dark page twice it).
  final double dim;

  /// How soft the page behind goes (the blur's sigma, px).
  final double blur;

  /// Opens [context]'s nearest [GlassContextMenu] as if it had been long-pressed.
  static void open(BuildContext context) => context.findAncestorStateOfType<_GlassContextMenuState>()?._open();

  @override
  State<GlassContextMenu> createState() => _GlassContextMenuState();
}

class _GlassContextMenuState extends State<GlassContextMenu> {
  bool _shown = false;

  void _open() {
    if (!widget.enabled || _shown) return;
    final box = context.findRenderObject() as RenderBox?;
    final nav = Navigator.of(context, rootNavigator: true);
    final overlay = nav.overlay?.context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    GlassHaptic.press.play(context);
    final route = _ContextMenuRoute(
      rect: rect,
      menu: widget,
      surface: GlassScope.surfaceOf(context),
      themes: InheritedTheme.capture(from: context, to: nav.context),
      label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    );
    setState(() => _shown = true);
    nav.push(route);
    // Back in place once the copy over the page has settled into it.
    route.completed.then((_) {
      if (mounted) setState(() => _shown = false);
    });
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onLongPress: widget.enabled ? _open : null,
        onSecondaryTapUp: widget.enabled ? (_) => _open() : null,
        child: Opacity(opacity: _shown ? 0 : 1, child: widget.child),
      );
}

class _ContextMenuRoute extends PopupRoute<void> {
  _ContextMenuRoute({required this.rect, required this.menu, required this.surface, required this.themes, required this.label});
  final Rect rect;
  final GlassContextMenu menu;
  final Color surface;
  final CapturedThemes themes;
  final String label;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => label;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 420);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      themes.wrap(GlassScope(surface: surface, child: _MenuView(route: this)));
}

enum _Slot { child, menu }

class _MenuView extends StatefulWidget {
  const _MenuView({required this.route});
  final _ContextMenuRoute route;

  @override
  State<_MenuView> createState() => _MenuViewState();
}

class _MenuViewState extends State<_MenuView> with SingleTickerProviderStateMixin {
  /// Seconds since the items began to come in.
  late final AnimationController _items = AnimationController(vsync: this, duration: const Duration(seconds: 1), upperBound: 99);
  final _nodes = <int, FocusNode>{};
  final _side = _Side();

  @override
  void initState() {
    super.initState();
    _items.animateTo(1, duration: const Duration(seconds: 1)).whenComplete(() {
      if (mounted) _items.value = 99;
    });
  }

  @override
  void dispose() {
    _items.dispose();
    super.dispose();
  }

  void _close() {
    if (widget.route.isCurrent) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final menu = route.menu;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final dark = ThemeData.estimateBrightnessForColor(route.surface) == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF171717);
    final (entries, _) = menuEntries(menu.items);
    final insets = MediaQuery.paddingOf(context) + const EdgeInsets.all(12);
    final card = GlassCard(
      tint: GlassSurfaceGlass.tint,
      blur: GlassSurfaceGlass.blur,
      optics: GlassMenuSub.optics,
      borderRadius: BorderRadius.circular(24),
      padding: const EdgeInsets.all(6),
      child: IntrinsicWidth(
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: menu.minWidth - 12),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: entries),
          ),
        ),
      ),
    );
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: MaterialLocalizations.of(context).popupMenuLabel,
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: FocusScope(
          autofocus: true,
          child: AnimatedBuilder(
            animation: Listenable.merge([route.animation, _items]),
            builder: (context, _) {
              final a = route.animation!;
              final going = a.status == AnimationStatus.reverse;
              final t = still ? (a.value > 0 ? 1.0 : 0.0) : a.value;
              // In on a spring that runs a touch past; out on an even ease.
              final s = going ? Curves.easeIn.transform(t) : const Cubic(0.34, 1.36, 0.64, 1).transform(t);
              final fade = clamp01(t * 2);
              return Stack(
                children: [
                  // The page behind, dimmed and softened; a tap there closes.
                  Positioned.fill(
                    child: Semantics(
                      label: route.label,
                      button: true,
                      onTap: _close,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _close,
                        onSecondaryTap: _close,
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: menu.blur * fade, sigmaY: menu.blur * fade),
                          child: ColoredBox(color: Colors.black.withValues(alpha: menu.dim * (dark ? 2 : 1) * fade)),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: CustomMultiChildLayout(
                      delegate: _Place(rect: route.rect, insets: insets.resolve(Directionality.of(context)), t: s, rtl: Directionality.of(context) == TextDirection.rtl, side: _side),
                      children: [
                        LayoutId(
                          id: _Slot.child,
                          child: GestureDetector(
                            onTap: _close,
                            child: ExcludeSemantics(
                              child: Transform.scale(scale: 1 + (menu.lift - 1) * s, child: IgnorePointer(child: menu.child)),
                            ),
                          ),
                        ),
                        LayoutId(
                          id: _Slot.menu,
                          child: Opacity(
                            opacity: going ? t : fade,
                            child: _Grow(
                              t: s,
                              side: _side,
                              child: GlassPopupScope(
                                items: still ? 99 : _items.value,
                                out: going ? t : 1,
                                dark: dark,
                                ink: ink,
                                onPick: (_) {},
                                onClose: ({bool byKey = false}) => _close(),
                                focusIndex: null,
                                moving: !going && t < 1,
                                onItem: (i, node) => node == null ? _nodes.remove(i) : _nodes[i] = node,
                                child: DefaultTextStyle.merge(
                                  style: TextStyle(color: ink, fontSize: 15, height: 1.5, letterSpacing: 0),
                                  child: IconTheme.merge(data: IconThemeData(color: ink, size: 16), child: card),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Where the menu lies against the child, as last laid out: which corner it grows from.
class _Side {
  Alignment anchor = Alignment.topLeft;
}

/// The menu grows out of its corner nearest the child. (The side is known once the menu is
/// measured: on the first frame, when it is not yet seen, the guess is below.)
class _Grow extends StatelessWidget {
  const _Grow({required this.t, required this.side, required this.child});
  final double t;
  final _Side side;
  final Widget child;

  @override
  Widget build(BuildContext context) => Transform.scale(scale: 0.55 + 0.45 * t, alignment: side.anchor, child: child);
}

/// Lays out the child where it was (drawn up the screen if the menu needs the room) and the menu
/// below it, or above it.
class _Place extends MultiChildLayoutDelegate {
  _Place({required this.rect, required this.insets, required this.t, required this.rtl, required this.side});
  final Rect rect;
  final EdgeInsets insets;
  final double t;
  final bool rtl;
  final _Side side;
  static const gap = 12.0;

  @override
  void performLayout(Size size) {
    final room = insets.deflateRect(Offset.zero & size);
    final menu = layoutChild(_Slot.menu, BoxConstraints.loose(Size(room.width, math.max(0, room.height * 0.7))));
    layoutChild(_Slot.child, BoxConstraints.tight(rect.size));
    final below = room.bottom - rect.bottom - gap, above = rect.top - room.top - gap;
    double dy = 0;
    final bool under;
    if (below >= menu.height) {
      under = true;
    } else if (above >= menu.height) {
      under = false;
    } else {
      // Room neither way: the child goes up until the menu fits below it (not past the top).
      under = true;
      dy = -math.min(menu.height - below, math.max(0.0, rect.top - room.top));
    }
    final child = rect.shift(Offset(0, dy * t));
    positionChild(_Slot.child, child.topLeft);
    // Lined up with the child's leading edge, kept on the screen.
    final x = (rtl ? child.right - menu.width : child.left).clamp(room.left, math.max(room.left, room.right - menu.width)).toDouble();
    final y = under ? math.min(child.bottom + gap, room.bottom - menu.height) : child.top - gap - menu.height;
    positionChild(_Slot.menu, Offset(x, y));
    side.anchor = Alignment(rtl ? 1 : -1, under ? -1 : 1);
  }

  @override
  bool shouldRelayout(_Place old) => old.rect != rect || old.insets != insets || old.t != t || old.rtl != rtl;
}
