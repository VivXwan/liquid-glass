import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'engine/spring.dart';
import 'glass_button.dart';
import 'glass_scope.dart';
import 'glass_painted.dart';

/// The bar at the top of a scrolling page, as iOS 26 draws it: a large [title] over the page
/// that folds into a small one in the bar as the page scrolls on, and round buttons of glass
/// for going back ([leading], or one of its own when the page can go back) and for [actions].
/// The bar has no fill of its own until the page passes under it; then the page under it is
/// softened and veiled in its own colour, fading out below the bar (the scroll edge).
///
/// A sliver, pinned: put it first in a [CustomScrollView].
///
/// ```dart
/// CustomScrollView(slivers: [
///   GlassSliverAppBar(
///     title: 'Upanishads',
///     actions: [GlassButton(width: 44, height: 44, padding: 0, semanticLabel: 'Search', onPressed: search, child: Icon(Icons.search))],
///   ),
///   SliverList.list(children: [...]),
/// ])
/// ```
class GlassSliverAppBar extends StatelessWidget {
  const GlassSliverAppBar({
    super.key,
    required this.title,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.actions = const [],
    this.largeTitle = true,
    this.toolbarHeight = 52,
    this.titleStyle,
    this.largeTitleStyle,
  });

  final String title;

  /// Before the title. Left out: a back button of glass when the page can go back.
  final Widget? leading;
  final bool automaticallyImplyLeading;

  /// After the title: round [GlassButton]s, or a [GlassButtonGroup] of them.
  final List<Widget> actions;

  /// The large title under the bar, folding into the small one (default). `false`: the small one
  /// alone.
  final bool largeTitle;
  final double toolbarHeight;
  final TextStyle? titleStyle;
  final TextStyle? largeTitleStyle;

  /// How tall the large title's row is.
  static const largeTitleHeight = 52.0;

  @override
  Widget build(BuildContext context) => GlassLive(child: _live(context));

  // Floats over the page's content: it reads what is under it, in a GlassPaintedBackground too.
  Widget _live(BuildContext context) {
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final lead = leading ??
        (automaticallyImplyLeading && canPop
            ? GlassButton(
                width: 44,
                height: 44,
                padding: 0,
                semanticLabel: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => Navigator.maybePop(context),
                child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              )
            : null);
    return SliverPersistentHeader(
      pinned: true,
      delegate: _Bar(
        top: MediaQuery.paddingOf(context).top,
        bar: this,
        leading: lead,
        page: GlassScope.surfaceOf(context),
      ),
    );
  }
}

class _Bar extends SliverPersistentHeaderDelegate {
  _Bar({required this.top, required this.bar, required this.leading, required this.page});
  final double top;
  final GlassSliverAppBar bar;
  final Widget? leading;
  final Color page;

  double get _large => bar.largeTitle ? GlassSliverAppBar.largeTitleHeight : 0;

  @override
  double get minExtent => top + bar.toolbarHeight;

  @override
  double get maxExtent => top + bar.toolbarHeight + _large;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final dark = ThemeData.estimateBrightnessForColor(page) == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF171717);
    // How far the large title has folded (1: only the small one is left).
    final t = _large > 0 ? clamp01(shrinkOffset / _large) : 1.0;
    final extent = math.max(minExtent, maxExtent - shrinkOffset);
    final under = overlapsContent || (_large > 0 && t >= 1);
    final small = (bar.titleStyle ?? const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)).copyWith(color: bar.titleStyle?.color ?? ink);
    final large = (bar.largeTitleStyle ?? const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.2))
        .copyWith(color: bar.largeTitleStyle?.color ?? ink);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final sides = math.max(leading == null ? 0.0 : 60.0, bar.actions.isEmpty ? 0.0 : 52.0 * bar.actions.length + 8);
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        // The scroll edge: the page under the bar softened and veiled, fading out below it.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: extent + 24,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: under ? 1 : 0,
              duration: still ? Duration.zero : const Duration(milliseconds: 220),
              child: Column(
                children: [
                  SizedBox(
                    height: extent,
                    child: ClipRect(
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: ColoredBox(color: page.withValues(alpha: 0.72)),
                      ),
                    ),
                  ),
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [page.withValues(alpha: 0.72), page.withValues(alpha: 0)],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // The large title, scrolled up under the bar as it folds.
        if (_large > 0)
          Positioned(
            left: 20,
            right: 20,
            top: top + bar.toolbarHeight - shrinkOffset,
            height: _large,
            child: Opacity(
              opacity: 1 - smooth(0.5, 0.95, t),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Semantics(
                  header: true,
                  child: Text(bar.title, style: large, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: top,
          height: bar.toolbarHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // The small title, coming in as the large one goes.
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16 + sides),
                child: ExcludeSemantics(
                  excluding: _large > 0 && t < 0.9,
                  child: Opacity(
                    opacity: smooth(0.75, 1, t),
                    child: Semantics(header: true, child: Text(bar.title, style: small, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: IconTheme.merge(
                  data: IconThemeData(color: ink),
                  child: Row(
                    children: [
                      ?leading,
                      const Spacer(),
                      for (final (i, a) in bar.actions.indexed) Padding(padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 8), child: a),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  bool shouldRebuild(_Bar old) => old.top != top || old.bar != bar || old.leading != leading || old.page != page;
}
