import 'package:flutter/material.dart';

import 'glass_haptics.dart';
import 'glass_layer.dart';
import 'glass_optics.dart';
import 'glass_scope.dart';
import 'glass_tabs.dart';
import 'glass_painted.dart';

/// A place in a [GlassDock]: its icon (and [selectedIcon] while it is the one shown), and its
/// label, which the dock shows as a tooltip and gives a screen reader.
///
/// A [prominent] place is drawn on a disc of [GlassDock.prominentColor]: the app's main action
/// (a compose, a new document) among its places.
@immutable
class GlassDockItem {
  const GlassDockItem({required this.icon, this.selectedIcon, required this.label, this.prominent = false});
  final Widget icon;
  final Widget? selectedIcon;
  final String label;
  final bool prominent;
}

/// A button after a [GlassDock]'s places, past a rule: something to do rather than somewhere to
/// go (a theme switch, a search).
@immutable
class GlassDockAction {
  const GlassDockAction({required this.icon, required this.label, required this.onPressed});
  final Widget icon;
  final String label;
  final VoidCallback? onPressed;
}

/// The edge of the window a [GlassDock] keeps to.
enum GlassDockEdge {
  left,
  right,
  top,
  bottom;

  /// The dock lies along this edge as a column of places (left, right) or a row (top, bottom).
  Axis get axis => this == left || this == right ? Axis.vertical : Axis.horizontal;
}

/// Where a [GlassDock] is and whether it is tucked away, for an app that keeps it between visits
/// or moves it itself.
class GlassDockController extends ChangeNotifier {
  GlassDockController({this._retracted = false});

  bool _retracted;

  /// Tucked into its edge: only a small tab shows, which brings the dock back.
  bool get retracted => _retracted;
  set retracted(bool value) {
    if (value == _retracted) return;
    _retracted = value;
    notifyListeners();
  }

  void retract() => retracted = true;
  void expand() => retracted = false;
}

/// A dock of navigation that floats over the page in a capsule of glass: the places on a lens
/// that slides to the shown one (a [GlassTabs]), and actions past a rule.
///
/// It lies along an edge of the window. In a wide window (at least [verticalFrom]) it is a column
/// at the left or right; in a narrow one a row at the bottom or top. Its handle moves it: dragged
/// along its edge it stays where it is let go; dragged across the window it docks at the other
/// edge. Tapped, the handle tucks the dock into its edge, leaving a small tab that brings it back.
///
/// Put it over the page in a [Stack] that fills the window: it takes the whole stack and lets
/// presses outside its glass through to the page.
///
/// ```dart
/// Stack(children: [
///   page,
///   GlassDock(
///     selectedIndex: place,
///     onSelected: (i) => setState(() => place = i),
///     items: const [
///       GlassDockItem(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
///       GlassDockItem(icon: Icon(Icons.add), label: 'New', prominent: true),
///       GlassDockItem(icon: Icon(Icons.folder_outlined), label: 'Files'),
///     ],
///     actions: [GlassDockAction(icon: Icon(Icons.dark_mode_outlined), label: 'Dark mode', onPressed: toggle)],
///   ),
/// ])
/// ```
class GlassDock extends StatefulWidget {
  const GlassDock({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.onReselected,
    this.actions = const [],
    this.controller,
    this.verticalFrom = 768,
    this.verticalEdge = GlassDockEdge.left,
    this.horizontalEdge = GlassDockEdge.bottom,
    this.verticalPosition = 0.35,
    this.horizontalPosition = 0.5,
    this.margin = 14,
    this.prominentColor = const Color(0xFF0A6CFF),
    this.onProminentColor = Colors.white,
    this.selectedColor,
    this.color,
    this.tint = 0.6,
    this.blur = 4,
    this.optics = const GlassOptics(),
    this.semanticLabel = 'Navigation',
  })  : assert(items.length >= 2),
        assert(verticalEdge == GlassDockEdge.left || verticalEdge == GlassDockEdge.right),
        assert(horizontalEdge == GlassDockEdge.top || horizontalEdge == GlassDockEdge.bottom);

  final List<GlassDockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// The current place tapped again (back to its start, say).
  final ValueChanged<int>? onReselected;

  /// Buttons after the places, past a rule. None by default.
  final List<GlassDockAction> actions;

  /// Whether the dock is tucked away. Left out: the dock keeps that itself.
  final GlassDockController? controller;

  /// The window's width from which the dock is a column at the side (default 768).
  final double verticalFrom;

  /// The edge the dock starts at as a column (left or right), and as a row (bottom or top).
  final GlassDockEdge verticalEdge, horizontalEdge;

  /// Where along its edge the dock starts, 0 (top, or left) to 1 (bottom, or right).
  final double verticalPosition, horizontalPosition;

  /// Room between the dock and the window's edges, inside the system's insets.
  final double margin;

  /// The disc under a [GlassDockItem.prominent] place, and its icon's colour.
  final Color prominentColor, onProminentColor;

  /// The shown place's icon, and the others' (and the actions'). Default: the page's ink, and its
  /// muted ink.
  final Color? selectedColor, color;

  /// How much white (black on a dark page) covers the page seen through the glass (0–1).
  final double tint;

  /// The frost of what passes under the dock, px.
  final double blur;

  /// The glass's own optics, over the theme's.
  final GlassOptics optics;

  /// What the dock is called, for a screen reader.
  final String semanticLabel;

  @override
  State<GlassDock> createState() => _GlassDockState();
}

class _GlassDockState extends State<GlassDock> with SingleTickerProviderStateMixin {
  GlassDockController? _own;
  GlassDockController get _controller => widget.controller ?? (_own ??= GlassDockController());

  late GlassDockEdge _vEdge = widget.verticalEdge, _hEdge = widget.horizontalEdge;
  late double _vAt = widget.verticalPosition.clamp(0, 1), _hAt = widget.horizontalPosition.clamp(0, 1);

  /// The dock's centre while its handle is dragged; then, let go, where it settles from.
  Offset? _drag, _from;

  /// From where it was let go (0) to where it docks (1).
  late final AnimationController _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(GlassDock old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _own)?.removeListener(_changed);
      _controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    _own?.dispose();
    _settle.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _toggle() {
    GlassHaptic.press.play(context);
    _controller.retracted = !_controller.retracted;
  }

  // ---- Dragging the handle ----------------------------------------------------------------------

  void _dragStart(Offset centre) {
    _settle.value = 1;
    setState(() => _drag = centre);
  }

  void _dragUpdate(Offset delta, Size area, Axis axis) {
    final at = _drag;
    if (at == null) return;
    final next = Offset((at.dx + delta.dx).clamp(0, area.width), (at.dy + delta.dy).clamp(0, area.height));
    setState(() {
      _drag = next;
      // Along its edge the dock goes where it is taken.
      if (axis == Axis.vertical) {
        _vAt = area.height <= 0 ? _vAt : (next.dy / area.height).clamp(0, 1);
      } else {
        _hAt = area.width <= 0 ? _hAt : (next.dx / area.width).clamp(0, 1);
      }
    });
  }

  void _dragEnd(Velocity velocity, Size area, Axis axis) {
    final at = _drag;
    if (at == null) return;
    const flick = 150.0;
    setState(() {
      // Across the window it docks at the nearer edge, or the one it was flung to.
      if (axis == Axis.vertical) {
        final v = velocity.pixelsPerSecond.dx;
        _vEdge = v > flick ? GlassDockEdge.right : (v < -flick ? GlassDockEdge.left : (at.dx < area.width / 2 ? GlassDockEdge.left : GlassDockEdge.right));
      } else {
        final v = velocity.pixelsPerSecond.dy;
        _hEdge = v > flick ? GlassDockEdge.bottom : (v < -flick ? GlassDockEdge.top : (at.dy > area.height / 2 ? GlassDockEdge.bottom : GlassDockEdge.top));
      }
      _drag = null;
      _from = at;
    });
    GlassHaptic.snap.play(context);
    if (_still) {
      _settle.value = 1;
    } else {
      _settle.forward(from: 0);
    }
  }

  // ---- Building ---------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) => GlassLive(child: _live(context));

  // Floats over the page's content: it reads what is under it, in a GlassPaintedBackground too.
  Widget _live(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final area = box.biggest;
      final axis = area.width >= widget.verticalFrom ? Axis.vertical : Axis.horizontal;
      final edge = axis == Axis.vertical ? _vEdge : _hEdge;
      final retracted = _controller.retracted;
      final inset = MediaQuery.paddingOf(context);
      return CustomSingleChildLayout(
        delegate: _DockLayout(
          edge: edge,
          along: axis == Axis.vertical ? _vAt : _hAt,
          margin: widget.margin,
          inset: inset,
          flush: retracted,
          drag: _drag,
          from: _from,
          settle: CurvedAnimation(parent: _settle, curve: Curves.easeOutBack),
        ),
        child: AnimatedSwitcher(
          duration: _still ? Duration.zero : const Duration(milliseconds: 220),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(scale: Tween(begin: 0.9, end: 1.0).animate(a), alignment: _towards(edge), child: child),
          ),
          child: retracted ? _tab(edge) : _dock(edge, area),
        ),
      );
    });
  }

  /// The point of the dock nearest its edge, for it to grow from and shrink into.
  static Alignment _towards(GlassDockEdge edge) => switch (edge) {
        GlassDockEdge.left => Alignment.centerLeft,
        GlassDockEdge.right => Alignment.centerRight,
        GlassDockEdge.top => Alignment.topCenter,
        GlassDockEdge.bottom => Alignment.bottomCenter,
      };

  /// The chevron pointing into the window, or out of it.
  static IconData _chevron(GlassDockEdge edge, {required bool inward}) {
    final left = edge == GlassDockEdge.left, top = edge == GlassDockEdge.top;
    return switch (edge.axis) {
      Axis.vertical => (left == inward) ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
      Axis.horizontal => (top == inward) ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_up_rounded,
    };
  }

  Widget _dock(GlassDockEdge edge, Size area) {
    final axis = edge.axis;
    return _Capsule(
      key: const ValueKey('glass_dock_open'),
      tint: widget.tint,
      blur: widget.blur,
      optics: widget.optics,
      builder: (context, panel, dark) {
        final muted = widget.color ?? (dark ? const Color(0xFFA3A3A3) : const Color(0xFF737373));
        final ink = widget.selectedColor ?? (dark ? Colors.white : const Color(0xFF171717));
        final rule = (dark ? Colors.white : Colors.black).withValues(alpha: 0.12);
        return Semantics(
          container: true,
          explicitChildNodes: true,
          label: widget.semanticLabel,
          child: Flex(
            direction: axis,
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              _Handle(
                icon: _chevron(edge, inward: false),
                label: 'Retract to ${edge.name} edge',
                color: muted,
                onTap: _toggle,
                onDragStart: (global) {
                  final box = context.findRenderObject() as RenderBox?;
                  final root = this.context.findRenderObject() as RenderBox?;
                  if (box == null || root == null) return;
                  _dragStart(root.globalToLocal(box.localToGlobal(box.size.center(Offset.zero))));
                },
                onDragUpdate: (d) => _dragUpdate(d, area, axis),
                onDragEnd: (v) => _dragEnd(v, area, axis),
              ),
              GlassTabs<int>(
                semanticLabel: widget.semanticLabel,
                direction: axis,
                value: widget.selectedIndex,
                onChanged: widget.onSelected,
                onReselected: widget.onReselected,
                size: GlassTabsSize.lg,
                padding: 0,
                gap: 2,
                optionHeight: 44,
                optionPadding: 10,
                trackColor: const Color(0x00000000),
                highlightColor: Color.alphaBlend(dark ? const Color(0x24FFFFFF) : const Color(0x12000000), panel),
                selectedLabelColor: ink,
                hoverLabelColor: ink,
                labelColor: muted,
                options: [
                  for (var i = 0; i < widget.items.length; i++)
                    GlassTabOption(
                      value: i,
                      semanticLabel: widget.items[i].label,
                      icon: Tooltip(
                        message: widget.items[i].label,
                        excludeFromSemantics: true,
                        child: _icon(widget.items[i], selected: i == widget.selectedIndex),
                      ),
                    ),
                ],
              ),
              if (widget.actions.isNotEmpty) ...[
                SizedBox(
                  width: axis == Axis.vertical ? 24 : 1,
                  height: axis == Axis.vertical ? 1 : 24,
                  child: ColoredBox(color: rule),
                ),
                for (final a in widget.actions) _Button(icon: a.icon, label: a.label, color: muted, onTap: a.onPressed),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _icon(GlassDockItem item, {required bool selected}) {
    final icon = selected ? item.selectedIcon ?? item.icon : item.icon;
    if (!item.prominent) return IconTheme.merge(data: const IconThemeData(size: 22), child: icon);
    // The main action on a disc of its own colour, a little larger while it is the one shown.
    return AnimatedContainer(
      duration: _still ? Duration.zero : const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: selected ? 34 : 30,
      height: selected ? 34 : 30,
      decoration: BoxDecoration(
        color: widget.prominentColor,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: widget.prominentColor.withValues(alpha: selected ? 0.45 : 0.25), blurRadius: selected ? 10 : 5, offset: const Offset(0, 2))],
      ),
      child: IconTheme.merge(data: IconThemeData(size: 20, color: widget.onProminentColor), child: icon),
    );
  }

  /// Tucked away: a small tab of glass at the edge, its chevron pointing into the window.
  Widget _tab(GlassDockEdge edge) {
    final vertical = edge.axis == Axis.vertical;
    const r = Radius.circular(16);
    final radius = switch (edge) {
      GlassDockEdge.left => BorderRadius.horizontal(right: r),
      GlassDockEdge.right => BorderRadius.horizontal(left: r),
      GlassDockEdge.top => BorderRadius.vertical(bottom: r),
      GlassDockEdge.bottom => BorderRadius.vertical(top: r),
    };
    return Semantics(
      key: const ValueKey('glass_dock_retracted'),
      button: true,
      label: 'Show ${widget.semanticLabel.toLowerCase()}',
      child: Tooltip(
        message: 'Show ${widget.semanticLabel.toLowerCase()}',
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggle,
          child: GlassLayer(
            tint: widget.tint,
            blur: widget.blur,
            optics: widget.optics,
            borderRadius: radius,
            swell: false,
            child: SizedBox(
              width: vertical ? 24 : 64,
              height: vertical ? 64 : 22,
              child: Builder(
                builder: (context) {
                  final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
                  return Icon(_chevron(edge, inward: true), size: 18, color: widget.selectedColor ?? (dark ? Colors.white : const Color(0xFF171717)));
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Places the dock: at its edge, along it where it was left, or under the finger dragging it;
/// let go, it travels from there to its edge.
class _DockLayout extends SingleChildLayoutDelegate {
  _DockLayout({
    required this.edge,
    required this.along,
    required this.margin,
    required this.inset,
    required this.flush,
    required this.drag,
    required this.from,
    required this.settle,
  }) : super(relayout: settle);

  final GlassDockEdge edge;
  final double along, margin;
  final EdgeInsets inset;

  /// Tucked away: against the very edge.
  final bool flush;
  final Offset? drag, from;
  final Animation<double> settle;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final room = Rect.fromLTRB(inset.left + margin, inset.top + margin, size.width - inset.right - margin, size.height - inset.bottom - margin);
    Offset clampCentre(Offset c) => Offset(
          c.dx.clamp(room.left + child.width / 2, (room.right - child.width / 2).clamp(room.left + child.width / 2, double.infinity)),
          c.dy.clamp(room.top + child.height / 2, (room.bottom - child.height / 2).clamp(room.top + child.height / 2, double.infinity)),
        );
    final Offset centre;
    if (drag != null) {
      centre = clampCentre(drag!);
    } else {
      final w = child.width / 2, h = child.height / 2;
      final c = clampCentre(Offset(size.width * along, size.height * along));
      final home = switch (edge) {
        GlassDockEdge.left => Offset(flush ? w : room.left + w, c.dy),
        GlassDockEdge.right => Offset(flush ? size.width - w : room.right - w, c.dy),
        GlassDockEdge.top => Offset(c.dx, flush ? h : room.top + h),
        GlassDockEdge.bottom => Offset(c.dx, flush ? size.height - h : room.bottom - h),
      };
      final start = from;
      centre = start == null || settle.value >= 1 ? home : Offset.lerp(clampCentre(start), home, settle.value)!;
    }
    return centre - Offset(child.width / 2, child.height / 2);
  }

  @override
  bool shouldRelayout(_DockLayout old) =>
      old.edge != edge || old.along != along || old.margin != margin || old.inset != inset || old.flush != flush || old.drag != drag || old.from != from || old.settle != settle;
}

/// The capsule of clear glass the dock floats in, and the colour its places sit on within it.
class _Capsule extends StatelessWidget {
  const _Capsule({super.key, required this.tint, required this.blur, required this.optics, required this.builder});
  final double tint, blur;
  final GlassOptics optics;
  final Widget Function(BuildContext context, Color panel, bool dark) builder;

  @override
  Widget build(BuildContext context) {
    final page = GlassScope.surfaceOf(context);
    final dark = ThemeData.estimateBrightnessForColor(page) == Brightness.dark;
    final panel = Color.alphaBlend((dark ? Colors.black : Colors.white).withValues(alpha: tint), page);
    return GlassLayer(
      tint: tint,
      blur: blur,
      swell: false,
      pull: false,
      optics: optics,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: GlassScope(surface: panel, child: Builder(builder: (context) => builder(context, panel, dark))),
      ),
    );
  }
}

/// A round button inside the dock: an icon that darkens under the pointer.
class _Button extends StatefulWidget {
  const _Button({required this.icon, required this.label, required this.color, required this.onTap});
  final Widget icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF171717);
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: widget.label,
      child: Tooltip(
        message: widget.label,
        excludeFromSemantics: true,
        child: MouseRegion(
          cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _over = true),
          onExit: (_) => setState(() => _over = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap == null
                ? null
                : () {
                    GlassHaptic.press.play(context);
                    widget.onTap!();
                  },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 44,
              height: 44,
              decoration: BoxDecoration(shape: BoxShape.circle, color: _over ? ink.withValues(alpha: 0.06) : const Color(0x00000000)),
              child: IconTheme.merge(data: IconThemeData(size: 20, color: _over ? ink : widget.color), child: Center(child: widget.icon)),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dock's handle: tapped it tucks the dock away; dragged it moves it.
class _Handle extends StatelessWidget {
  const _Handle({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final ValueChanged<Offset> onDragStart, onDragUpdate;
  final ValueChanged<Velocity> onDragEnd;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      hint: 'Drag to move',
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            onPanStart: (d) => onDragStart(d.globalPosition),
            onPanUpdate: (d) => onDragUpdate(d.delta),
            onPanEnd: (d) => onDragEnd(d.velocity),
            child: SizedBox(width: 32, height: 32, child: Icon(icon, size: 20, color: color)),
          ),
        ),
      ),
    );
  }
}
