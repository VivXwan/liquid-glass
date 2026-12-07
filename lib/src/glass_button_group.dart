import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'glass_button.dart' show GlassPressCallback;
import 'glass_layer.dart';
import 'glass_optics.dart';
import 'glass_swap.dart';
import 'glass_tempo.dart';
import 'glass_haptics.dart';

/// The sizes of [GlassButtonGroup] (glass-button-group.tsx `bodies`, `items`, `rules`).
enum GlassButtonGroupSize {
  /// 32 px tall: 28 px items in 2 px of glass.
  sm(item: 28, pad: 2, stacked: 16, rule: 14, padX: 12, gap: 6, fontSize: 13, icon: 14),

  /// 40 px tall: 32 px items in 4 px of glass.
  md(item: 32, pad: 4, stacked: 20, rule: 16, padX: 14, gap: 8, fontSize: 14, icon: 16),

  /// 48 px tall: 40 px items in 4 px of glass.
  lg(item: 40, pad: 4, stacked: 24, rule: 20, padX: 18, gap: 8, fontSize: 15, icon: 18);

  const GlassButtonGroupSize({
    required this.item,
    required this.pad,
    required this.stacked,
    required this.rule,
    required this.padX,
    required this.gap,
    required this.fontSize,
    required this.icon,
  });

  /// An item's height (and least width), the glass around the items, a stack's corners, a
  /// separator's length, an item's side padding, the space between its icon and its word,
  /// its text size and its icon size.
  final double item, pad, stacked, rule, padX, gap, fontSize, icon;
}

/// Related actions in one body of liquid glass (glass-button-group.tsx). The items share a
/// single lens: point at any of them and the whole body swells, press one and it grows.
///
/// ```dart
/// GlassButtonGroup(semanticLabel: 'Message', children: [
///   GlassButtonGroupItem(onPressed: archive, child: Text('Archive')),
///   GlassButtonGroupItem(onPressed: report, child: Text('Report')),
///   GlassButtonGroupSeparator(),
///   GlassButtonGroupItem(semanticLabel: 'More', onPressed: more, child: Icon(Icons.more_horiz)),
/// ])
/// ```
///
/// Nest groups to keep some actions together and some apart: a group whose children are groups
/// only spaces them, and each inner group is its own body of glass.
///
/// The glass is [GlassButton]'s, tinted white unless you give it a [color]; [GlassMaterial.clear]
/// bends the page behind it instead. The items are plain buttons with no glass of their own. The
/// group is a toolbar: one tab stop for all of it (nested groups included), and the arrow keys,
/// Home and End move between its items.
class GlassButtonGroup extends StatelessWidget {
  const GlassButtonGroup({
    super.key,
    required this.children,
    this.direction = Axis.horizontal,
    this.size = GlassButtonGroupSize.md,
    this.material = GlassMaterial.tinted,
    this.color,
    this.foregroundColor,
    this.tint = 0.6,
    this.borderRadius,
    this.enabled = true,
    this.loop = true,
    this.tempo,
    this.semanticLabel,
  });

  final List<Widget> children;

  /// Side by side (default) or stacked.
  final Axis direction;
  final GlassButtonGroupSize size;

  /// [GlassMaterial.tinted] (default): white, or your [color]. [GlassMaterial.clear] bends the
  /// page behind it.
  final GlassMaterial material;

  /// Tinted glass: its colour (default white, on a dark page too).
  final Color? color;

  /// The items' text and icons. Left out: the glass's tone (near-black on light glass, white on
  /// dark).
  final Color? foregroundColor;

  /// Clear glass: how much tint covers the backdrop (0–1).
  final double tint;

  /// The corners. Left out: a pill side by side, the items' half height plus the padding when
  /// stacked (so the items sit concentric in the corners).
  final BorderRadius? borderRadius;

  /// `false` stops every item from being used. They stay reachable with the arrow keys.
  final bool enabled;

  /// Whether the arrow keys wrap from the last item to the first. Set on the outermost group.
  final bool loop;

  /// How fast a label or an icon that changes comes in. Set on the outermost group.
  final GlassTempo? tempo;

  /// What the toolbar is called, for a screen reader.
  final String? semanticLabel;

  /// The glass sizes its shadow by its height: a stack is several items tall, so its shadow is
  /// brought back to about one item's (STACKED).
  static const stackedOptics = GlassOptics(shadowOffset: 0.35, shadowSoftness: 0.35);

  @override
  Widget build(BuildContext context) {
    final vertical = direction == Axis.vertical;
    final outer = _Toolbar.maybeOf(context);
    final groups = children.any((c) => c is GlassButtonGroup);
    Widget body;
    if (groups) {
      // A group of groups is only a row (or a stack) with space between them.
      body = Flex(
        direction: direction,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: vertical ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
        spacing: 8,
        children: children,
      );
    } else {
      final radius = borderRadius ?? (vertical ? BorderRadius.circular(size.stacked) : null);
      Widget items = Flex(
        direction: direction,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: vertical ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
        children: children,
      );
      // Stacked, the items take the widest one's width.
      if (vertical) items = IntrinsicWidth(child: items);
      body = _GroupBody(
        builder: (held) => GlassLayer(
          material: material,
          tint: tint,
          color: material == GlassMaterial.tinted ? (color ?? Colors.white) : null,
          borderRadius: radius,
          optics: vertical ? stackedOptics : const GlassOptics(),
          // A key held on an item presses the whole body, as a pointer does.
          pressed: held,
          enabled: enabled && (outer?.enabled ?? true),
          child: _GroupScope(
            size: size,
            vertical: vertical,
            enabled: enabled && (outer?.enabled ?? true),
            foreground: foregroundColor,
            tempo: tempo ?? outer?.tempo,
            child: Padding(padding: EdgeInsets.all(size.pad), child: items),
          ),
        ),
      );
    }
    if (outer != null) return Semantics(container: true, child: body);
    // The outermost group is the toolbar.
    return _ToolbarHost(
      direction: direction,
      loop: loop,
      enabled: enabled,
      tempo: tempo,
      semanticLabel: semanticLabel,
      child: body,
    );
  }
}

/// A body of glass, pressed while a key is held on one of its items.
class _GroupBody extends StatefulWidget {
  const _GroupBody({required this.builder});
  final Widget Function(bool held) builder;

  @override
  State<_GroupBody> createState() => _GroupBodyState();
}

class _GroupBodyState extends State<_GroupBody> {
  bool _held = false;

  void hold(bool held) {
    if (held != _held && mounted) setState(() => _held = held);
  }

  @override
  Widget build(BuildContext context) => _Held(body: this, child: widget.builder(_held));
}

class _Held extends InheritedWidget {
  const _Held({required this.body, required super.child});
  final _GroupBodyState body;

  static _GroupBodyState? of(BuildContext context) => context.getInheritedWidgetOfExactType<_Held>()?.body;

  @override
  bool updateShouldNotify(_Held old) => old.body != body;
}

/// The group an item lies in: its size, direction and whether it can be used.
class _GroupScope extends InheritedWidget {
  const _GroupScope({
    required this.size,
    required this.vertical,
    required this.enabled,
    required this.foreground,
    required this.tempo,
    required super.child,
  });
  final GlassButtonGroupSize size;
  final bool vertical, enabled;
  final Color? foreground;
  final GlassTempo? tempo;

  static _GroupScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_GroupScope>();

  @override
  bool updateShouldNotify(_GroupScope old) =>
      old.size != size || old.vertical != vertical || old.enabled != enabled || old.foreground != foreground || old.tempo != tempo;
}

/// The toolbar around a group (and the groups nested in it): one tab stop, the arrow keys move
/// between the items.
class _ToolbarHost extends StatefulWidget {
  const _ToolbarHost({
    required this.direction,
    required this.loop,
    required this.enabled,
    required this.tempo,
    required this.semanticLabel,
    required this.child,
  });
  final Axis direction;
  final bool loop, enabled;
  final GlassTempo? tempo;
  final String? semanticLabel;
  final Widget child;

  @override
  State<_ToolbarHost> createState() => _ToolbarHostState();
}

class _ToolbarHostState extends State<_ToolbarHost> {
  final List<FocusNode> _items = [];

  /// The item that holds the tab stop: the one focused last, else the first.
  final current = ValueNotifier<FocusNode?>(null);

  void register(FocusNode node) {
    _items.add(node);
    current.value ??= node;
  }

  void unregister(FocusNode node) {
    _items.remove(node);
    if (current.value == node) current.value = _items.isEmpty ? null : _items.first;
  }

  void focused(FocusNode node) => current.value = node;

  /// The items in the order they lie on screen.
  List<FocusNode> _ordered() {
    final vertical = widget.direction == Axis.vertical;
    final placed = [
      for (final n in _items)
        if (n.context?.findRenderObject() case final RenderBox box when box.attached && box.hasSize)
          (node: n, at: box.localToGlobal(Offset.zero)),
    ];
    final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    placed.sort((a, b) {
      final d = vertical ? a.at.dy.compareTo(b.at.dy) : a.at.dx.compareTo(b.at.dx);
      return !vertical && rtl ? -d : d;
    });
    return placed.map((p) => p.node).toList();
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final vertical = widget.direction == Axis.vertical;
    final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    final k = e.logicalKey;
    int? step;
    if (!vertical && k == LogicalKeyboardKey.arrowRight) step = rtl ? -1 : 1;
    if (!vertical && k == LogicalKeyboardKey.arrowLeft) step = rtl ? 1 : -1;
    if (vertical && k == LogicalKeyboardKey.arrowDown) step = 1;
    if (vertical && k == LogicalKeyboardKey.arrowUp) step = -1;
    final items = _ordered();
    if (items.isEmpty) return KeyEventResult.ignored;
    var at = items.indexWhere((n) => n.hasFocus);
    if (step != null) {
      if (at < 0) at = 0;
      var next = at + step;
      if (next < 0 || next >= items.length) {
        if (!widget.loop) return KeyEventResult.handled;
        next %= items.length;
      }
      items[next].requestFocus();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.home || k == LogicalKeyboardKey.end) {
      (k == LogicalKeyboardKey.home ? items.first : items.last).requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    current.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Toolbar(
        host: this,
        enabled: widget.enabled,
        tempo: widget.tempo,
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: widget.semanticLabel,
          child: Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onKeyEvent: _key,
            child: widget.child,
          ),
        ),
      );
}

class _Toolbar extends InheritedWidget {
  const _Toolbar({required this.host, required this.enabled, required this.tempo, required super.child});
  final _ToolbarHostState host;
  final bool enabled;
  final GlassTempo? tempo;

  static _Toolbar? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Toolbar>();

  @override
  bool updateShouldNotify(_Toolbar old) => old.host != host || old.enabled != enabled || old.tempo != tempo;
}

/// How a word comes in beside its icon, and goes (GLASS_REVEAL): 320 ms.
const _reveal = Duration(milliseconds: 320);
const _revealCurve = Cubic(0.4, 0, 0.6, 1);

/// How long a word a finger brought stays after the finger has lifted.
const _touchHold = Duration(milliseconds: 1200);

/// One action of a [GlassButtonGroup]: a plain button that lies in the group's glass.
///
/// An item that is an icon can show its word under the pointer or the keyboard's focus: give it
/// the word ([reveal]). The icon stays, the word comes in beside it and the body grows with it.
/// Under a finger it stays a moment after. [revealed] keeps it shown (a label where there is
/// room, say).
class GlassButtonGroupItem extends StatefulWidget {
  const GlassButtonGroupItem({
    super.key,
    required this.child,
    this.onPressed,
    this.reveal,
    this.revealed = false,
    this.semanticLabel,
    this.padding,
    this.focusNode,
  });

  /// A label, an icon, or an icon and a label in a row.
  final Widget child;

  /// Null: the item is disabled (faded; still reachable with the arrow keys). An async callback
  /// keeps it from being pressed again until it completes.
  final GlassPressCallback? onPressed;

  /// The word of an item that is an icon. It is the item's semantic label too, unless you give one.
  final String? reveal;

  /// Keeps the [reveal] word shown.
  final bool revealed;

  /// What a screen reader calls it (for an icon).
  final String? semanticLabel;

  /// Its side padding over the group's (0: as wide as tall, for an icon).
  final double? padding;
  final FocusNode? focusNode;

  @override
  State<GlassButtonGroupItem> createState() => _GlassButtonGroupItemState();
}

class _GlassButtonGroupItemState extends State<GlassButtonGroupItem> with SingleTickerProviderStateMixin {
  FocusNode? _own;
  FocusNode get _node => widget.focusNode ?? (_own ??= FocusNode(debugLabel: 'GlassButtonGroupItem'));
  _ToolbarHostState? _toolbar;
  bool _ring = false;
  bool _pending = false;
  bool _hovered = false;
  bool _keyOpen = false;
  Timer? _closing;
  late final AnimationController _open = AnimationController(vsync: this, duration: _reveal);

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final toolbar = _Toolbar.maybeOf(context)?.host;
    if (toolbar != _toolbar) {
      _toolbar?.current.removeListener(_rove);
      _toolbar?.unregister(_node);
      _toolbar = toolbar;
      _toolbar?.register(_node);
      _toolbar?.current.addListener(_rove);
    }
    _turn();
  }

  @override
  void didUpdateWidget(GlassButtonGroupItem old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode && _toolbar != null) {
      _toolbar!.unregister(old.focusNode ?? _own!);
      _toolbar!.register(_node);
    }
    _turn();
  }

  @override
  void dispose() {
    _closing?.cancel();
    _toolbar?.current.removeListener(_rove);
    _toolbar?.unregister(_node);
    _own?.dispose();
    _open.dispose();
    super.dispose();
  }

  void _rove() {
    if (mounted) setState(() {});
  }

  /// Opens or closes the word to where it should be.
  void _turn() {
    if (widget.reveal == null) return;
    final open = widget.revealed || _hovered || _keyOpen;
    final target = open ? 1.0 : 0.0;
    if (_still) {
      _open.value = target;
    } else if (_open.value != target) {
      _open.animateTo(target, curve: _revealCurve);
    }
  }

  void _setHovered(bool hovered, {Duration after = Duration.zero}) {
    _closing?.cancel();
    void go() {
      if (!mounted) return;
      _hovered = hovered;
      _turn();
    }

    if (after == Duration.zero) {
      go();
    } else {
      _closing = Timer(after, go);
    }
  }

  bool get _enabled => widget.onPressed != null && !_pending && (_GroupScope.maybeOf(context)?.enabled ?? true);

  void _activate() {
    if (!_enabled) return;
    GlassHaptic.press.play(context);
    final result = widget.onPressed!();
    if (result is Future) {
      setState(() => _pending = true);
      result.whenComplete(() {
        if (mounted) setState(() => _pending = false);
      });
    }
  }

  bool _keyDown = false;

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    final key = e.logicalKey;
    if (key != LogicalKeyboardKey.space && key != LogicalKeyboardKey.enter && key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (!_enabled) return KeyEventResult.handled;
    if (e is KeyDownEvent) {
      _keyDown = true;
      _Held.of(context)?.hold(true);
    } else if (e is KeyUpEvent && _keyDown) {
      _keyDown = false;
      _Held.of(context)?.hold(false);
      _activate();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final group = _GroupScope.maybeOf(context);
    final size = group?.size ?? GlassButtonGroupSize.md;
    final disabled = widget.onPressed == null || !(group?.enabled ?? true);
    final toolbar = _toolbar;
    // One tab stop for the toolbar: the item that holds it.
    final roving = toolbar == null || toolbar.current.value == null || toolbar.current.value == _node;
    final fg = group?.foreground ?? (GlassTone.of(context) == GlassTone.dark ? Colors.white : const Color(0xFF171717));
    final tempo = group?.tempo;
    final pad = widget.padding ?? size.padX;

    Widget face;
    if (widget.reveal != null) {
      // The icon stays; the word comes in beside it out of nothing, cut by the item's far edge,
      // and the item takes its padding as it opens.
      face = AnimatedBuilder(
        animation: _open,
        builder: (context, _) {
          final t = _open.value;
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: pad * t),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                widget.child,
                ClipRect(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: t,
                    child: Opacity(
                      opacity: t.clamp(0.0, 1.0),
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(start: size.gap),
                        child: Text(widget.reveal!, maxLines: 1, softWrap: false),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    } else {
      face = Padding(
        padding: EdgeInsets.symmetric(horizontal: pad),
        child: GlassSwap(tempo: tempo, child: widget.child),
      );
    }

    Widget item = ConstrainedBox(
      constraints: BoxConstraints(minWidth: size.item, minHeight: size.item, maxHeight: group?.vertical == true ? double.infinity : size.item),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: DefaultTextStyle.merge(
          style: TextStyle(fontSize: size.fontSize, fontWeight: FontWeight.w600, color: fg, height: 1, letterSpacing: 0),
          maxLines: 1,
          softWrap: false,
          child: IconTheme.merge(
            data: IconThemeData(color: fg, size: size.icon),
            child: SizedBox(height: size.item, child: Center(widthFactor: 1, child: face)),
          ),
        ),
      ),
    );

    item = CustomPaint(foregroundPainter: _ring ? const _Ring() : null, child: item);

    return Opacity(
      opacity: disabled ? 0.4 : 1,
      child: Semantics(
        container: true,
        button: true,
        enabled: !disabled,
        label: widget.semanticLabel ?? widget.reveal,
        onTap: _enabled ? _activate : null,
        child: Focus(
          focusNode: _node,
          skipTraversal: !roving,
          onKeyEvent: _key,
          onFocusChange: (focused) {
            if (focused) toolbar?.focused(_node);
            final ring = focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
            if (ring != _ring) setState(() => _ring = ring);
            // The keyboard's focus shows the word too.
            _keyOpen = ring;
            if (!focused && _keyDown) {
              _keyDown = false;
              _Held.of(context)?.hold(false);
            }
            _turn();
          },
          child: MouseRegion(
            cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
            onEnter: (e) => _setHovered(true),
            onExit: (e) => _setHovered(false),
            child: Listener(
              onPointerDown: (e) {
                if (e.kind == PointerDeviceKind.touch) _setHovered(true);
                if (_ring) setState(() => _ring = false);
              },
              onPointerUp: (e) {
                if (e.kind == PointerDeviceKind.touch) _setHovered(false, after: _touchHold);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _enabled ? _activate : null,
                child: item,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The keyboard's focus: a 2 px ring around the item (`focus-visible:ring-2`).
class _Ring extends CustomPainter {
  const _Ring();

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) / 2 + 1;
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).inflate(1), Radius.circular(r)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF3291FF),
    );
  }

  @override
  bool shouldRepaint(_Ring old) => false;
}

/// A hairline between two items, in the items' colour at 20%. It turns with the group.
class GlassButtonGroupSeparator extends StatelessWidget {
  const GlassButtonGroupSeparator({super.key});

  @override
  Widget build(BuildContext context) {
    final group = _GroupScope.maybeOf(context);
    final size = group?.size ?? GlassButtonGroupSize.md;
    final vertical = group?.vertical ?? false;
    final fg = group?.foreground ?? (GlassTone.of(context) == GlassTone.dark ? Colors.white : const Color(0xFF171717));
    final line = ColoredBox(color: fg.withValues(alpha: fg.a * 0.2));
    return Semantics(
      container: true,
      child: vertical
          ? Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2), child: SizedBox(height: 1, child: line))
          : Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: SizedBox(width: 1, height: size.rule, child: line)),
    );
  }
}

/// Text in a group that is not a button: a unit, a count, a label for the items next to it.
class GlassButtonGroupText extends StatelessWidget {
  const GlassButtonGroupText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final group = _GroupScope.maybeOf(context);
    final size = group?.size ?? GlassButtonGroupSize.md;
    final fg = group?.foreground ?? (GlassTone.of(context) == GlassTone.dark ? Colors.white : const Color(0xFF171717));
    return SizedBox(
      height: size.item,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: size.padX),
        child: Center(
          widthFactor: 1,
          child: Opacity(
            opacity: 0.7,
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(fontSize: size.fontSize, fontWeight: FontWeight.w500, color: fg, height: 1, letterSpacing: 0).merge(style),
            ),
          ),
        ),
      ),
    );
  }
}
