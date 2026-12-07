import 'package:flutter/material.dart';

import 'glass_button_group.dart';
import 'glass_layer.dart';
import 'glass_optics.dart';
import 'glass_scope.dart';
import 'glass_tabs.dart';

/// A place in an app's [GlassNavigationBar]: its icon (and [selectedIcon] while it is the one
/// shown), its label, and what a screen reader calls it where the label is hidden.
@immutable
class GlassNavigationDestination {
  const GlassNavigationDestination({required this.icon, this.selectedIcon, required this.label, this.semanticLabel});
  final Widget icon;
  final Widget? selectedIcon;
  final String label;
  final String? semanticLabel;
}

/// One tab of a [GlassTabBar]: a label, an icon before it, or both.
@immutable
class GlassTab {
  const GlassTab({this.label, this.icon, this.semanticLabel}) : assert(label != null || icon != null);
  final String? label;
  final Widget? icon;
  final String? semanticLabel;
}

/// The capsule of clear glass a bar floats in, and the colour its options sit on within it.
class _Capsule extends StatelessWidget {
  const _Capsule({required this.tint, required this.blur, required this.optics, required this.builder});
  final double tint, blur;
  final GlassOptics optics;
  final Widget Function(BuildContext context, Color panel, bool dark) builder;

  @override
  Widget build(BuildContext context) {
    final page = GlassScope.surfaceOf(context);
    final dark = ThemeData.estimateBrightnessForColor(page) == Brightness.dark;
    // Clear glass is tinted white on a light page and black on a dark one.
    final panel = Color.alphaBlend((dark ? Colors.black : Colors.white).withValues(alpha: tint), page);
    return GlassLayer(
      tint: tint,
      blur: blur,
      swell: false,
      pull: false,
      optics: optics,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: GlassScope(surface: panel, child: Builder(builder: (context) => builder(context, panel, dark))),
      ),
    );
  }
}

/// The options inside a bar: the track left clear, the selection a soft shade of the glass.
GlassTabs<int> _barTabs({
  required List<GlassTabOption<int>> options,
  required int value,
  required ValueChanged<int> onChanged,
  required Color panel,
  required bool dark,
  required GlassTabsSize size,
  String? semanticLabel,
  Color? selectedColor,
  Color? color,
  bool stacked = false,
  double? optionHeight,
  TextStyle? textStyle,
}) =>
    GlassTabs<int>(
      options: options,
      value: value,
      onChanged: onChanged,
      semanticLabel: semanticLabel,
      size: size,
      expand: true,
      stacked: stacked,
      padding: 0,
      gap: 2,
      optionHeight: optionHeight,
      optionPadding: 6,
      textStyle: textStyle,
      trackColor: const Color(0x00000000),
      highlightColor: Color.alphaBlend(dark ? const Color(0x24FFFFFF) : const Color(0x12000000), panel),
      selectedLabelColor: selectedColor,
      hoverLabelColor: selectedColor,
      labelColor: color,
    );

/// The bar at the bottom of an app: its places in a capsule of glass, the one shown on a lens
/// that slides to the next (built from [GlassTabs]), and actions beside it in a glass of their
/// own (a [GlassButtonGroup]: a search, a compose). The counterpart of [NavigationBar], with the
/// same index and callback.
///
/// Put it in `Scaffold(extendBody: true, bottomNavigationBar: …)`, so the page runs under the
/// glass and is seen bent through it. It keeps clear of the system's bottom inset.
///
/// ```dart
/// GlassNavigationBar(
///   selectedIndex: page,
///   onDestinationSelected: (i) => setState(() => page = i),
///   destinations: const [
///     GlassNavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
///     GlassNavigationDestination(icon: Icon(Icons.library_books_outlined), label: 'Library'),
///   ],
///   actions: [GlassButtonGroupItem(semanticLabel: 'Search', onPressed: search, child: Icon(Icons.search))],
/// )
/// ```
class GlassNavigationBar extends StatelessWidget {
  const GlassNavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.actions = const [],
    this.showLabels = true,
    this.selectedColor,
    this.color,
    this.tint = 0.6,
    this.blur = 4,
    this.optics = const GlassOptics(),
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 12),
    this.semanticLabel,
  }) : assert(destinations.length >= 2);

  final List<GlassNavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  /// Items of a [GlassButtonGroup] beside the bar, in clear glass of their own. None by default.
  final List<Widget> actions;

  /// The labels under the icons (default). `false`: icons only, in a lower bar.
  final bool showLabels;

  /// The shown place's icon and label, and the others'. Default: the page's ink, and its muted
  /// ink.
  final Color? selectedColor, color;

  /// How much white (black on a dark page) covers the page seen through the glass (0–1).
  final double tint;

  /// The frost of what passes under the bar, px (a little, so its labels read over a page).
  final double blur;

  /// The glass's own optics, over the theme's.
  final GlassOptics optics;

  /// Room around the bar, inside the system's bottom inset.
  final EdgeInsets margin;

  /// What the bar is called, for a screen reader. Default: 'Navigation'.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final height = showLabels ? 54.0 : 44.0;
    final bar = _Capsule(
      tint: tint,
      blur: blur,
      optics: optics,
      builder: (context, panel, dark) => _barTabs(
        semanticLabel: semanticLabel ?? 'Navigation',
        value: selectedIndex,
        onChanged: onDestinationSelected,
        panel: panel,
        dark: dark,
        size: GlassTabsSize.lg,
        stacked: true,
        optionHeight: height,
        selectedColor: selectedColor,
        color: color,
        textStyle: const TextStyle(fontSize: 11, height: 13 / 11, fontWeight: FontWeight.w600),
        options: [
          for (var i = 0; i < destinations.length; i++)
            GlassTabOption(
              value: i,
              icon: IconTheme.merge(
                data: const IconThemeData(size: 24),
                child: i == selectedIndex ? destinations[i].selectedIcon ?? destinations[i].icon : destinations[i].icon,
              ),
              label: showLabels ? destinations[i].label : null,
              semanticLabel: destinations[i].semanticLabel ?? destinations[i].label,
            ),
        ],
      ),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: margin,
        child: Row(
          spacing: 8,
          children: [
            Expanded(child: bar),
            if (actions.isNotEmpty)
              GlassButtonGroup(material: GlassMaterial.clear, tint: tint, size: GlassButtonGroupSize.lg, children: actions),
          ],
        ),
      ),
    );
  }
}

/// Tabs across a capsule of glass, the shown one on a lens that slides as the page does (built
/// from [GlassTabs]), driven by a [TabController] as [TabBar] is: put it in an [AppBar]'s
/// `bottom` over a [TabBarView], or at the bottom of an app (`Scaffold(extendBody: true,
/// bottomNavigationBar: …)`), where it keeps clear of the system's inset.
///
/// ```dart
/// DefaultTabController(
///   length: 3,
///   child: Scaffold(
///     appBar: AppBar(bottom: const GlassTabBar(tabs: [GlassTab(label: 'Shruti'), GlassTab(label: 'Smriti'), GlassTab(label: 'Itihasa')])),
///     body: const TabBarView(children: [/* … */]),
///   ),
/// )
/// ```
class GlassTabBar extends StatefulWidget implements PreferredSizeWidget {
  const GlassTabBar({
    super.key,
    required this.tabs,
    this.controller,
    this.size = GlassTabsSize.lg,
    this.selectedColor,
    this.color,
    this.tint = 0.6,
    this.blur = 4,
    this.optics = const GlassOptics(),
    this.margin = const EdgeInsets.fromLTRB(16, 4, 16, 8),
    this.semanticLabel,
  });

  final List<GlassTab> tabs;

  /// The tabs' controller. Left out: the [DefaultTabController] above.
  final TabController? controller;
  final GlassTabsSize size;

  /// The shown tab's label, and the others'. Default: the page's ink, and its muted ink.
  final Color? selectedColor, color;

  /// How much white (black on a dark page) covers the page seen through the glass (0–1).
  final double tint;

  /// The frost of what passes under the bar, px (a little, so its labels read over a page).
  final double blur;

  /// The glass's own optics, over the theme's.
  final GlassOptics optics;

  /// Room around the bar.
  final EdgeInsets margin;

  /// What the tabs are called, for a screen reader.
  final String? semanticLabel;

  @override
  Size get preferredSize => Size.fromHeight(size.height + 8 + margin.vertical);

  @override
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<GlassTabBar> {
  TabController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(GlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) _follow();
  }

  void _follow() {
    final next = widget.controller ?? DefaultTabController.maybeOf(context);
    assert(next != null, 'GlassTabBar needs a controller, or a DefaultTabController above it.');
    if (next == _controller) return;
    _controller?.removeListener(_changed);
    _controller = next?..addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    assert(controller.length == widget.tabs.length, 'The controller has ${controller.length} tabs, the bar ${widget.tabs.length}.');
    return SafeArea(
      top: false,
      child: Padding(
        padding: widget.margin,
        child: _Capsule(
          tint: widget.tint,
          blur: widget.blur,
          optics: widget.optics,
          builder: (context, panel, dark) => _barTabs(
            semanticLabel: widget.semanticLabel,
            // The lens sets off when the index changes: on a tap at once, on a swipe of the page
            // once it settles.
            value: controller.index,
            onChanged: controller.animateTo,
            panel: panel,
            dark: dark,
            size: widget.size,
            selectedColor: widget.selectedColor,
            color: widget.color,
            options: [
              for (var i = 0; i < widget.tabs.length; i++)
                GlassTabOption(value: i, label: widget.tabs[i].label, icon: widget.tabs[i].icon, semanticLabel: widget.tabs[i].semanticLabel),
            ],
          ),
        ),
      ),
    );
  }
}
