import 'package:flutter/material.dart';

import 'glass_popup.dart';
import 'glass_tempo.dart';

/// Gives each child of a menu's list its place in the queue: the items come in one after another.
class GlassMenuIndex extends InheritedWidget {
  const GlassMenuIndex({super.key, required this.index, required super.child});
  final int index;

  static int of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<GlassMenuIndex>()?.index ?? 0;

  @override
  bool updateShouldNotify(GlassMenuIndex old) => old.index != index;
}

/// An action in a [GlassDropdownMenu] or a [GlassMenu]: an [icon] and a [label] in a 40 px row.
/// Pressing it runs [onSelected] and closes the menu. [destructive] paints it red.
class GlassDropdownMenuItem extends StatelessWidget {
  const GlassDropdownMenuItem({
    super.key,
    required this.label,
    this.icon,
    this.trailing,
    this.onSelected,
    this.destructive = false,
    this.enabled = true,
    this.closeOnSelect = true,
    this.checked,
  });

  final Widget label;
  final Widget? icon;

  /// At the row's end (a shortcut, a check).
  final Widget? trailing;
  final VoidCallback? onSelected;
  final bool destructive;
  final bool enabled;
  final bool closeOnSelect;

  /// A checkbox or radio item's state, for a screen reader.
  final bool? checked;

  @override
  Widget build(BuildContext context) {
    final scope = GlassPopupScope.maybeOf(context);
    final dark = scope?.dark ?? false;
    final red = destructive ? (dark ? const Color(0xFFF87171) : const Color(0xFFDC2626)) : null;
    return GlassPopupItem(
      index: GlassMenuIndex.of(context),
      enabled: enabled,
      color: red,
      checked: checked,
      closeOnSelect: closeOnSelect,
      onSelected: onSelected,
      child: Row(
        spacing: 10,
        children: [
          ?icon,
          // One flexible child: a menu measured to its widest item counts the label once.
          if (trailing == null) Flexible(child: label) else Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: label)),
          ?trailing,
        ],
      ),
    );
  }
}

/// A hairline between a menu's items: it takes its place in the queue like an item.
class GlassDropdownMenuSeparator extends StatelessWidget {
  const GlassDropdownMenuSeparator({super.key});

  @override
  Widget build(BuildContext context) => GlassPopupSeparator(index: GlassMenuIndex.of(context));
}

/// A menu of actions that is one body of liquid glass with the control that opens it
/// (glass-dropdown-menu.tsx): the list swells out of the control on a neck that thins and snaps,
/// and closes by the same motion backwards. With [over] the control itself unfolds into the
/// menu instead (Popover's opening): around it ([GlassPopupOver.center]) or from its edge.
///
/// The control is a glass button of its own with [label] (and an [icon] before it, a
/// [trailingIcon] after it), or, [inGroup], one item of a button group: a 52 × 40 px pill of the
/// group's white glass around [icon], to sit in a toolbar of [GlassButtonGroup]s.
class GlassDropdownMenu extends StatefulWidget {
  const GlassDropdownMenu({
    super.key,
    required this.items,
    this.label,
    this.icon,
    this.trailingIcon,
    this.over,
    this.from = GlassPopupFrom.top,
    this.align = GlassPopupAlign.center,
    this.sideOffset,
    this.tempo,
    this.height = 40,
    this.paddingX = 20,
    this.fontSize = 14,
    this.inGroup = false,
    this.groupColor = Colors.white,
    this.enabled = true,
    this.semanticLabel,
    this.focusNode,
  });

  /// [GlassDropdownMenuItem]s and [GlassDropdownMenuSeparator]s, in order.
  final List<Widget> items;
  final String? label;
  final Widget? icon, trailingIcon;
  final GlassPopupOver? over;

  /// With [over]: which way the menu comes into place.
  final GlassPopupFrom from;
  final GlassPopupAlign align;

  /// Left out: 12 px below the control, or 0 over it.
  final double? sideOffset;
  final GlassTempo? tempo;

  /// The control's height, side padding and text size (the original's `h-10 px-5 text-sm`).
  final double height, paddingX, fontSize;
  final bool inGroup;
  final Color groupColor;
  final bool enabled;
  final String? semanticLabel;
  final FocusNode? focusNode;

  @override
  State<GlassDropdownMenu> createState() => _GlassDropdownMenuState();
}

class _GlassDropdownMenuState extends State<GlassDropdownMenu> {
  final _popup = GlassPopupController();

  @override
  void dispose() {
    _popup.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final over = widget.over;
    Widget trigger;
    if (widget.inGroup) {
      // One item of a group: the group's 4 px of glass around a 44 × 32 px item.
      trigger = SizedBox(
        width: 52,
        height: 40,
        child: Center(child: IconTheme.merge(data: const IconThemeData(size: 16), child: widget.icon ?? const SizedBox())),
      );
    } else {
      final text = widget.label;
      trigger = SizedBox(
        height: widget.height,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.paddingX),
          child: DefaultTextStyle.merge(
            style: TextStyle(fontSize: widget.fontSize, fontWeight: FontWeight.w600, height: 1.5),
            maxLines: 1,
            softWrap: false,
            child: IconTheme.merge(
              data: const IconThemeData(size: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  ?widget.icon,
                  // With `over` the label leaves, and comes back letter by letter.
                  if (text != null) over != null ? GlassPopupText(text) : Text(text),
                  if (widget.trailingIcon != null) Opacity(opacity: 0.6, child: widget.trailingIcon),
                ],
              ),
            ),
          ),
        ),
      );
    }
    var count = 0;
    final list = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in widget.items) GlassMenuIndex(index: count++, child: item),
      ],
    );
    return GlassPopup(
      controller: _popup,
      opening: over != null ? GlassPopupOpening.morph : GlassPopupOpening.stretch,
      over: over,
      from: widget.from,
      side: GlassPopupSide.bottom,
      align: widget.align,
      sideOffset: widget.sideOffset ?? (over != null ? 0 : 12),
      contentPadding: const EdgeInsets.all(6),
      contentRadius: 24,
      contentMinWidth: 176,
      itemCount: widget.items.length,
      focusItemOnPointer: false,
      fill: widget.inGroup ? widget.groupColor : null,
      enabled: widget.enabled,
      tempo: widget.tempo,
      focusNode: widget.focusNode,
      semanticLabel: widget.semanticLabel ?? widget.label,
      trigger: trigger,
      content: IntrinsicWidth(child: list),
    );
  }
}
