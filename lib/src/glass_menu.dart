import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'glass_card.dart';
import 'glass_dropdown_menu.dart';
import 'glass_optics.dart';
import 'glass_popup.dart';
import 'glass_tempo.dart';
import 'glass_painted.dart';

/// An action in a [GlassMenu]: [GlassDropdownMenuItem] (an icon, a label, a [GlassMenuShortcut]
/// as its `trailing`; destructive in red).
typedef GlassMenuItem = GlassDropdownMenuItem;

/// A hairline between a [GlassMenu]'s items.
typedef GlassMenuSeparator = GlassDropdownMenuSeparator;

/// Gives each of a menu's entries its place in the queue the items come in by: groups pass
/// their own entries on in order, a [GlassMenuLabel] takes none. Returns the entries and the
/// place after the last.
(List<Widget>, int) menuEntries(List<Widget> entries, [int start = 0]) {
  var at = start;
  final out = <Widget>[];
  for (final e in entries) {
    out.add(GlassMenuIndex(index: at, child: e));
    at += switch (e) {
      GlassMenuLabel() => 0,
      GlassMenuGroup(:final children) => menuEntries(children).$2,
      GlassMenuRadioGroup(:final children) => menuEntries(children).$2,
      _ => 1,
    };
  }
  return (out, at);
}

/// A menu of actions that grows out of its control (glass-menu.tsx): the control's own glass
/// swells into the menu's outline, on one spring, and the items come in one after another.
/// Its entries are [GlassMenuItem]s, [GlassMenuCheckboxItem]s, a [GlassMenuRadioGroup],
/// [GlassMenuGroup]s under a [GlassMenuLabel], [GlassMenuSeparator]s and [GlassMenuSub]menus.
///
/// The control is [label] with an [icon] before it in Button's glass, 48 px high; with only an
/// [icon] it is a 48 px round button (give it a [semanticLabel]). The menu lies [sideOffset]
/// off its [side], lined up by [align].
class GlassMenu extends StatefulWidget {
  const GlassMenu({
    super.key,
    required this.items,
    this.label,
    this.icon,
    this.side = GlassPopupSide.bottom,
    this.align = GlassPopupAlign.start,
    this.sideOffset = 8,
    this.minWidth = 176,
    this.tempo,
    this.controller,
    this.enabled = true,
    this.focusNode,
    this.semanticLabel,
  });

  final List<Widget> items;
  final String? label;
  final Widget? icon;
  final GlassPopupSide side;
  final GlassPopupAlign align;
  final double sideOffset;

  /// The menu's least width (the original's `min-w-44`).
  final double minWidth;
  final GlassTempo? tempo;
  final GlassPopupController? controller;
  final bool enabled;
  final FocusNode? focusNode;
  final String? semanticLabel;

  @override
  State<GlassMenu> createState() => _GlassMenuState();
}

class _GlassMenuState extends State<GlassMenu> {
  GlassPopupController? _own;
  GlassPopupController get _popup => widget.controller ?? (_own ??= GlassPopupController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    final Widget trigger;
    if (label == null) {
      trigger = SizedBox.square(
        dimension: 48,
        child: Center(child: IconTheme.merge(data: const IconThemeData(size: 16), child: widget.icon ?? const SizedBox())),
      );
    } else {
      trigger = SizedBox(
        height: 48,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, height: 1.5),
            maxLines: 1,
            softWrap: false,
            child: IconTheme.merge(
              data: const IconThemeData(size: 16),
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [?widget.icon, Text(label)]),
            ),
          ),
        ),
      );
    }
    final (entries, count) = menuEntries(widget.items);
    return GlassPopup(
      controller: _popup,
      opening: GlassPopupOpening.grow,
      side: widget.side,
      align: widget.align,
      sideOffset: widget.sideOffset,
      contentPadding: const EdgeInsets.all(6),
      contentRadius: 24,
      contentMinWidth: widget.minWidth,
      itemCount: count,
      focusItemOnPointer: false,
      enabled: widget.enabled,
      tempo: widget.tempo,
      focusNode: widget.focusNode,
      semanticLabel: widget.semanticLabel ?? label,
      trigger: trigger,
      content: IntrinsicWidth(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: entries),
      ),
    );
  }
}

/// Entries that belong together, usually under a [GlassMenuLabel].
class GlassMenuGroup extends StatelessWidget {
  const GlassMenuGroup({super.key, required this.children, this.semanticLabel});
  final List<Widget> children;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: semanticLabel,
        explicitChildNodes: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: menuEntries(children, GlassMenuIndex.of(context)).$1,
        ),
      );
}

/// Names a group of a menu's entries: 12 px, faint, not an item.
class GlassMenuLabel extends StatelessWidget {
  const GlassMenuLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
        child: Opacity(
          opacity: 0.55,
          child: Semantics(
            header: true,
            child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 16 / 12)),
          ),
        ),
      );
}

/// The keys that run an item, at its end: 13 px, faint, spaced a little.
class GlassMenuShortcut extends StatelessWidget {
  const GlassMenuShortcut(this.keys, {super.key});
  final String keys;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 14),
        child: Opacity(
          opacity: 0.5,
          child: Text(keys, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, letterSpacing: 13 * 0.025)),
        ),
      );
}

/// An item that is on or off, with a check at its end while on. Choosing it flips it and
/// leaves the menu open.
class GlassMenuCheckboxItem extends StatelessWidget {
  const GlassMenuCheckboxItem({
    super.key,
    required this.label,
    required this.checked,
    required this.onChanged,
    this.icon,
    this.enabled = true,
    this.closeOnSelect = false,
  });

  final Widget label;
  final Widget? icon;
  final bool checked;
  final ValueChanged<bool>? onChanged;
  final bool enabled;
  final bool closeOnSelect;

  @override
  Widget build(BuildContext context) => GlassDropdownMenuItem(
        label: label,
        icon: icon,
        enabled: enabled && onChanged != null,
        checked: checked,
        closeOnSelect: closeOnSelect,
        onSelected: () => onChanged?.call(!checked),
        trailing: checked ? const _Indicator(child: _Check()) : null,
      );
}

/// Items of which one is chosen ([value]); a dot marks it.
class GlassMenuRadioGroup<T> extends StatelessWidget {
  const GlassMenuRadioGroup({super.key, required this.value, required this.onChanged, required this.children, this.semanticLabel});
  final T? value;
  final ValueChanged<T>? onChanged;

  /// [GlassMenuRadioItem]s.
  final List<Widget> children;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => _RadioScope<T>(
        value: value,
        onChanged: onChanged,
        child: Semantics(
          container: true,
          label: semanticLabel,
          explicitChildNodes: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: menuEntries(children, GlassMenuIndex.of(context)).$1,
          ),
        ),
      );
}

class _RadioScope<T> extends InheritedWidget {
  const _RadioScope({required this.value, required this.onChanged, required super.child});
  final T? value;
  final ValueChanged<T>? onChanged;
  @override
  bool updateShouldNotify(_RadioScope<T> old) => old.value != value || old.onChanged != onChanged;
}

/// One choice of a [GlassMenuRadioGroup]. Choosing it leaves the menu open.
class GlassMenuRadioItem<T> extends StatelessWidget {
  const GlassMenuRadioItem({super.key, required this.value, required this.label, this.icon, this.enabled = true, this.closeOnSelect = false});
  final T value;
  final Widget label;
  final Widget? icon;
  final bool enabled;
  final bool closeOnSelect;

  @override
  Widget build(BuildContext context) {
    final group = context.dependOnInheritedWidgetOfExactType<_RadioScope<T>>();
    final on = group?.value == value;
    return GlassDropdownMenuItem(
      label: label,
      icon: icon,
      enabled: enabled && group?.onChanged != null,
      checked: on,
      closeOnSelect: closeOnSelect,
      onSelected: () => group?.onChanged?.call(value),
      trailing: on ? const _Indicator(child: _Dot()) : null,
    );
  }
}

/// An item's indicator, 16 px in from its label.
class _Indicator extends StatelessWidget {
  const _Indicator({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsetsDirectional.only(start: 6), child: child);
}

/// `M5 12.5l4.5 4.5L19 7.5`, 2.4 wide, in a 16 px box.
class _Check extends StatelessWidget {
  const _Check();
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size.square(16), painter: _Stroke(IconTheme.of(context).color!, 2.4, (p) => p..moveTo(5, 12.5)..lineTo(9.5, 17)..lineTo(19, 7.5)));
}

/// An 8 px dot, centred in 16.
class _Dot extends StatelessWidget {
  const _Dot();
  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 16,
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(color: IconTheme.of(context).color, shape: BoxShape.circle),
            child: const SizedBox.square(dimension: 8),
          ),
        ),
      );
}

class _Stroke extends CustomPainter {
  _Stroke(this.color, this.width, this.path);
  final Color color;
  final double width;
  final Path Function(Path) path;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      path(Path()),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Stroke old) => old.color != color || old.width != width;
}

/// A menu inside a menu: an item with a chevron that opens [items] beside it, on a card of the
/// surface's glass (`SURFACE_CARD`) that fades and grows from 97% in 150 ms. Pointing at it,
/// pressing it or the arrow away from the menu opens it; the arrow back or pointing at another
/// item shuts it. Choosing in it shuts the whole menu.
class GlassMenuSub extends StatefulWidget {
  const GlassMenuSub({super.key, required this.label, required this.items, this.icon, this.enabled = true, this.minWidth = 176});
  final Widget label;
  final Widget? icon;
  final List<Widget> items;
  final bool enabled;
  final double minWidth;

  /// The card's glass: the surface's tint and frost, its 0.3 px line.
  static const optics = GlassOptics(
    borderColor: Color(0x14000000),
    borderWidth: 0.3,
    frostMix: 0.89,
    frostEdge: 1.15,
    saturation: 1.5,
    bendDepth: 0.7,
    bendCurve: 12,
    dark: GlassDarkOptics(tintColor: Color(0xFF000000), borderColor: Color(0xC9FFFFFF)),
  );

  @override
  State<GlassMenuSub> createState() => _GlassMenuSubState();
}

class _GlassMenuSubState extends State<GlassMenuSub> with SingleTickerProviderStateMixin {
  final _focus = FocusNode();
  final _subFocus = FocusScopeNode(debugLabel: 'GlassMenuSub');
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _items = <int, FocusNode>{};
  late final _show = AnimationController(vsync: this, duration: const Duration(milliseconds: 150), reverseDuration: const Duration(milliseconds: 100));
  GlassPopupScope? _scope;
  int _index = 0;
  bool _focused = false, _left = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    _show.addStatusListener((s) {
      if (s == AnimationStatus.dismissed && _portal.isShowing) _portal.hide();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = GlassPopupScope.maybeOf(context);
    _index = GlassMenuIndex.of(context);
    if (scope?.onItem != _scope?.onItem) {
      _scope?.onItem(_index, null);
      scope?.onItem(_index, _focus);
    }
    _scope = scope;
    // The menu is going: so is this, after the frame (an overlay cannot be hidden while building).
    if ((scope?.out ?? 1) < 1 && _portal.isShowing) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _shut(at: true);
      });
    }
  }

  @override
  void dispose() {
    _scope?.onItem(_index, null);
    _focus.dispose();
    _subFocus.dispose();
    _show.dispose();
    super.dispose();
  }

  bool get _open => _portal.isShowing && _show.status != AnimationStatus.reverse && _show.status != AnimationStatus.dismissed;

  void _focusChanged() {
    if (_focused != _focus.hasFocus) setState(() => _focused = _focus.hasFocus);
    // Focus gone from it and its card (another item pointed at): it shuts.
    if (!_focus.hasFocus && _open) _shut();
  }

  void _openSub({bool byKey = false}) {
    if (!widget.enabled) return;
    if (!_open) {
      final box = context.findRenderObject() as RenderBox?;
      final overlay = Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
      if (box != null && overlay != null) {
        final r = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
        final rtl = Directionality.of(context) == TextDirection.rtl;
        // Beside it, away from the menu; the other way where there is no room.
        final room = rtl ? r.left : overlay.size.width - r.right;
        final roomOther = rtl ? overlay.size.width - r.right : r.left;
        _left = rtl ? (room >= widget.minWidth + 20 || room >= roomOther) : !(room >= widget.minWidth + 20 || room >= roomOther);
      }
      _portal.show();
      final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (reduced) {
        _show.value = 1;
      } else {
        _show.forward();
      }
      setState(() {});
    }
    if (byKey) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_portal.isShowing) return;
        final keys = _items.keys.toList()..sort();
        final first = keys.isEmpty ? null : _items[keys.first];
        if (first != null && first.canRequestFocus) {
          first.requestFocus();
        } else {
          _subFocus.requestFocus();
        }
      });
    }
  }

  void _shut({bool at = false}) {
    if (!_portal.isShowing) return;
    if (at || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _show.value = 0; // dismissed: its status listener hides the portal
      if (_portal.isShowing) _portal.hide();
    } else {
      _show.reverse();
    }
    if (mounted) setState(() {});
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final into = rtl ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight;
    final k = e.logicalKey;
    if (_focus.hasPrimaryFocus && (k == into || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.numpadEnter)) {
      _openSub(byKey: true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _subKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final back = rtl ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft;
    if (e.logicalKey == back) {
      _shut(at: true);
      _focus.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onSubItem(int index, FocusNode? node) {
    if (node == null) {
      _items.remove(index);
    } else {
      _items[index] = node;
    }
  }

  Widget _card(BuildContext context) {
    final scope = _scope;
    final dark = scope?.dark ?? false;
    final ink = scope?.ink ?? const Color(0xFF171717);
    final (entries, _) = menuEntries(widget.items);
    Widget list = IntrinsicWidth(
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: widget.minWidth - 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: entries),
      ),
    );
    list = GlassPopupScope(
      items: 99,
      out: 1,
      dark: dark,
      ink: ink,
      onPick: (_) {},
      onClose: ({bool byKey = false}) {
        _shut(at: true);
        scope?.onClose(byKey: byKey);
      },
      focusIndex: null,
      moving: false,
      onItem: _onSubItem,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink, fontSize: 15, height: 1.5, letterSpacing: 0),
        child: IconTheme.merge(data: IconThemeData(color: ink, size: 16), child: list),
      ),
    );
    final card = GlassCard(
      tint: GlassSurfaceGlass.tint,
      blur: GlassSurfaceGlass.blur,
      optics: GlassMenuSub.optics,
      borderRadius: BorderRadius.circular(24),
      padding: const EdgeInsets.all(6),
      child: list,
    );
    final rtlTurn = _left;
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          child: CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            targetAnchor: rtlTurn ? Alignment.topLeft : Alignment.topRight,
            followerAnchor: rtlTurn ? Alignment.topRight : Alignment.topLeft,
            // 14 px off this row (8 past the menu's edge), 6 px up so its first item lines up
            // with this one.
            offset: Offset(rtlTurn ? -14 : 14, -6),
            child: FocusScope(
              node: _subFocus,
              onKeyEvent: _subKey,
              child: AnimatedBuilder(
                animation: _show,
                builder: (context, child) {
                  final t = const Cubic(0.23, 1, 0.32, 1).transform(_show.value);
                  return Opacity(
                    opacity: t,
                    child: Transform.scale(scale: 0.97 + 0.03 * t, alignment: rtlTurn ? Alignment.topRight : Alignment.topLeft, child: child),
                  );
                },
                child: Listener(behavior: HitTestBehavior.opaque, child: card),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = GlassPopupScope.maybeOf(context);
    final ink = scope?.ink ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717);
    final reveal = scope?.revealOf(_index) ?? 1;
    final lit = (_focused || _open) && widget.enabled;
    Widget row = Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: AlignmentDirectional.centerStart,
      decoration: BoxDecoration(color: lit ? ink.withValues(alpha: 0.1) : null, borderRadius: BorderRadius.circular(16)),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w500, height: 1.5, letterSpacing: 0),
        maxLines: 1,
        softWrap: false,
        child: IconTheme.merge(
          data: IconThemeData(color: ink, size: 16),
          child: Row(
            spacing: 10,
            children: [
              ?widget.icon,
              Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: widget.label)),
              Opacity(
                opacity: 0.5,
                child: Transform.flip(
                  flipX: Directionality.of(context) == TextDirection.rtl,
                  child: CustomPaint(size: const Size.square(16), painter: _Stroke(ink, 2, (p) => p..moveTo(9, 6)..lineTo(15, 12)..lineTo(9, 18))),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    row = Semantics(
      button: true,
      expanded: _open,
      enabled: widget.enabled,
      onTap: widget.enabled ? () => _openSub(byKey: true) : null,
      child: Focus(
        onKeyEvent: _key,
        child: FocusableActionDetector(
          focusNode: _focus,
          enabled: widget.enabled,
          mouseCursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
          child: MouseRegion(
            onHover: (_) {
              if (!widget.enabled) return;
              if (!_focus.hasFocus) _focus.requestFocus();
              _openSub();
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.enabled ? _openSub : null,
              child: CompositedTransformTarget(
                link: _link,
                child: OverlayPortal(controller: _portal, overlayChildBuilder: (context) => GlassLive(child: _card(context)), child: row),
              ),
            ),
          ),
        ),
      ),
    );
    // Always wrapped: the row's place in the tree must not change, or its card's portal would
    // be built anew under the same controller.
    return Opacity(
      opacity: (widget.enabled ? 1.0 : 0.4) * reveal,
      child: Transform.translate(offset: Offset(0, (1 - reveal) * 6), child: row),
    );
  }
}
