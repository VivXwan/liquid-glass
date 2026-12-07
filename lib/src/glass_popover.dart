import 'package:flutter/material.dart';

import 'glass_popup.dart';
import 'glass_tempo.dart';

/// A surface of your own content that its button unfolds into (glass-popover.tsx): the button
/// lets go of its label, and the glass spreads around it ([GlassPopupOver.center]) or out of its
/// edge ([GlassPopupOver.edge], towards [side]) into the popover, coming up from below or down from
/// above ([from]). Shutting, it folds back and the label comes back letter by letter.
///
/// The button is [label] with an [icon] before it, in Button's glass. The popover is [children]
/// in a column 12 px apart, 16 px in from its edge: a [GlassPopoverTitle], a
/// [GlassPopoverDescription] (pulled up to it), your own content, [GlassPopoverClose]s.
class GlassPopover extends StatefulWidget {
  const GlassPopover({
    super.key,
    required this.label,
    required this.children,
    this.icon,
    this.from = GlassPopupFrom.bottom,
    this.over = GlassPopupOver.center,
    this.side = GlassPopupSide.bottom,
    this.align = GlassPopupAlign.center,
    this.sideOffset,
    this.width = 288,
    this.tempo,
    this.controller,
    this.enabled = true,
    this.focusNode,
    this.semanticLabel,
  });

  final String label;
  final Widget? icon;
  final List<Widget> children;
  final GlassPopupFrom from;
  final GlassPopupOver over;

  /// With [GlassPopupOver.edge]: which way it grows from the button ([GlassPopupSide.top] or
  /// [GlassPopupSide.bottom]); it flips where there is no room.
  final GlassPopupSide side;
  final GlassPopupAlign align;

  /// Set: the popover lies this far off the button instead of over it.
  final double? sideOffset;

  /// The popover's width (the original's `w-72`), at most the screen's less 16 px.
  final double width;
  final GlassTempo? tempo;

  /// To open and shut it from elsewhere. Left out: its own.
  final GlassPopupController? controller;
  final bool enabled;
  final FocusNode? focusNode;
  final String? semanticLabel;

  @override
  State<GlassPopover> createState() => _GlassPopoverState();
}

class _GlassPopoverState extends State<GlassPopover> {
  GlassPopupController? _own;
  GlassPopupController get _popup => widget.controller ?? (_own ??= GlassPopupController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trigger = SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, height: 1.5),
          maxLines: 1,
          softWrap: false,
          child: IconTheme.merge(
            data: const IconThemeData(size: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                // The label goes as the glass leaves, and comes back letter by letter.
                if (widget.icon != null) GlassPopupLabel(child: widget.icon!),
                GlassPopupText(widget.label),
              ],
            ),
          ),
        ),
      ),
    );

    // 12 px between the parts; a description sits 4 px under the title (`-mt-2`).
    final parts = <Widget>[];
    var closes = 0;
    for (final child in widget.children) {
      if (parts.isNotEmpty) parts.add(SizedBox(height: child is GlassPopoverDescription ? 4 : 12));
      parts.add(child);
    }
    final edge = widget.over == GlassPopupOver.edge;
    return GlassPopup(
      controller: _popup,
      opening: GlassPopupOpening.morph,
      from: widget.from,
      over: widget.sideOffset == null ? widget.over : null,
      side: edge || widget.sideOffset != null ? widget.side : GlassPopupSide.bottom,
      align: widget.align,
      sideOffset: widget.sideOffset ?? 0,
      contentPadding: const EdgeInsets.all(16),
      contentRadius: 26,
      contentWidth: widget.width,
      focusItemOnPointer: false,
      tabCloses: false,
      enabled: widget.enabled,
      tempo: widget.tempo,
      focusNode: widget.focusNode,
      semanticLabel: widget.semanticLabel ?? widget.label,
      trigger: trigger,
      content: _CloseCount(
        next: () => closes++,
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: parts),
        ),
      ),
    );
  }
}

/// Numbers the close buttons in build order, so the first can take the focus from a key.
class _CloseCount extends InheritedWidget {
  const _CloseCount({required this.next, required super.child});
  final int Function() next;
  static _CloseCount? of(BuildContext context) => context.getInheritedWidgetOfExactType<_CloseCount>();
  @override
  bool updateShouldNotify(_CloseCount old) => false;
}

/// Names a [GlassPopover]: 16 px semibold, drawn in a little.
class GlassPopoverTitle extends StatelessWidget {
  const GlassPopoverTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Semantics(
          header: true,
          child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.5, letterSpacing: -0.4)),
        ),
      );
}

/// Says what a [GlassPopover] is for: 14 px at 70%, just under the title.
class GlassPopoverDescription extends StatelessWidget {
  const GlassPopoverDescription(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Opacity(
          opacity: 0.7,
          child: Text(text, style: const TextStyle(fontSize: 14, height: 1.625)),
        ),
      );
}

/// How a [GlassPopoverClose] looks.
enum GlassPopoverCloseVariant {
  /// A soft pill in the popover's own tone (its text colour at 10%).
  quiet,

  /// The main action: dark on light glass, light on dark.
  solid,
}

/// A button that shuts its [GlassPopover]: [onPressed] runs as it does, and the press lights
/// the glass where it lands. A 40 px pill, 14 px semibold.
class GlassPopoverClose extends StatefulWidget {
  const GlassPopoverClose({
    super.key,
    required this.child,
    this.icon,
    this.onPressed,
    this.variant = GlassPopoverCloseVariant.quiet,
    this.alignment = MainAxisAlignment.center,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.semanticLabel,
  });

  final Widget child;
  final Widget? icon;
  final VoidCallback? onPressed;
  final GlassPopoverCloseVariant variant;

  /// Where its label sits along it (the demo's `justify-start`).
  final MainAxisAlignment alignment;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  @override
  State<GlassPopoverClose> createState() => _GlassPopoverCloseState();
}

class _GlassPopoverCloseState extends State<GlassPopoverClose> {
  final _focus = FocusNode();
  GlassPopupScope? _scope;
  int _index = 0;
  bool _hover = false, _down = false, _ring = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = GlassPopupScope.maybeOf(context);
    if (scope?.onItem != _scope?.onItem) {
      _scope?.onItem(_index, null);
      _index = _CloseCount.of(context)?.next() ?? 0;
      scope?.onItem(_index, _focus);
    }
    _scope = scope;
  }

  @override
  void dispose() {
    _scope?.onItem(_index, null);
    _focus.dispose();
    super.dispose();
  }

  void _close({Offset? at}) {
    final scope = GlassPopupScope.maybeOf(context);
    final box = context.findRenderObject() as RenderBox?;
    if (at == null && box != null && box.hasSize) scope?.onPick(box.localToGlobal(box.size.center(Offset.zero)));
    widget.onPressed?.call();
    scope?.onClose(byKey: at == null);
  }

  @override
  Widget build(BuildContext context) {
    final scope = GlassPopupScope.maybeOf(context);
    final dark = scope?.dark ?? false;
    final ink = scope?.ink ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717);
    final solid = widget.variant == GlassPopoverCloseVariant.solid;
    final Color fill, text;
    if (solid) {
      fill = dark ? (_hover ? const Color(0xFFE5E5E5) : Colors.white) : (_hover ? const Color(0xFF262626) : const Color(0xFF171717));
      text = dark ? const Color(0xFF171717) : Colors.white;
    } else {
      fill = ink.withValues(alpha: _hover ? 0.15 : 0.1);
      text = ink;
    }
    Widget button = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 40,
      padding: widget.padding,
      decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w600, height: 20 / 14),
        maxLines: 1,
        softWrap: false,
        child: IconTheme.merge(
          data: IconThemeData(color: text, size: 16),
          child: Row(
            mainAxisAlignment: widget.alignment,
            spacing: 8,
            children: [?widget.icon, Flexible(child: widget.child)],
          ),
        ),
      ),
    );
    // The focus ring: 2 px of blue, 2 px off the pill.
    if (_ring) {
      button = Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          const Positioned(
            left: -4,
            top: -4,
            right: -4,
            bottom: -4,
            child: IgnorePointer(
              child: DecoratedBox(decoration: ShapeDecoration(shape: StadiumBorder(side: BorderSide(color: Color(0xFF3291FF), width: 2)))),
            ),
          ),
        ],
      );
    }
    button = AnimatedScale(
      scale: _down && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) ? 0.97 : 1,
      duration: const Duration(milliseconds: 150),
      child: button,
    );
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      onTap: () => _close(),
      child: FocusableActionDetector(
        focusNode: _focus,
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (f) => setState(() => _ring = f),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            _close();
            return null;
          }),
        },
        // Only a pointer that moves lights it: not one the popover opened under.
        child: MouseRegion(
          onHover: (_) {
            if (!_hover) setState(() => _hover = true);
          },
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            setState(() => _down = true);
            scope?.onPick(d.globalPosition);
          },
          onTapUp: (d) {
            setState(() => _down = false);
            _close(at: d.globalPosition);
          },
          onTapCancel: () => setState(() => _down = false),
          child: button,
        ),
        ),
      ),
    );
  }
}
