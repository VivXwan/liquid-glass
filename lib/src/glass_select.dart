import 'package:flutter/material.dart';

import 'glass_popup.dart';
import 'glass_tempo.dart';

/// One choice of a [GlassSelect].
class GlassSelectOption<T> {
  const GlassSelectOption({required this.value, required this.label, this.enabled = true});
  final T value;
  final String label;
  final bool enabled;
}

/// A select whose list is one body of liquid glass with its button (glass-select.tsx): the list
/// swells out of the whole button, holds on by a neck that thins and snaps, and the options come
/// in one after another. Closing plays the same motion backwards ([GlassPopup]).
class GlassSelect<T> extends StatefulWidget {
  const GlassSelect({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.label,
    this.placeholder,
    this.enabled = true,
    this.tempo,
    this.width = 256,
    this.focusNode,
  });

  final List<GlassSelectOption<T>> options;

  /// The chosen option's value; null: none yet ([placeholder] shows).
  final T? value;
  final ValueChanged<T>? onChanged;

  /// Named above the button.
  final String? label;
  final String? placeholder;
  final bool enabled;

  /// `quick`: it opens in 250 ms and shuts in 200, the same motion played faster. Left out: the app's.
  final GlassTempo? tempo;
  final double width;
  final FocusNode? focusNode;

  @override
  State<GlassSelect<T>> createState() => _GlassSelectState<T>();
}

class _GlassSelectState<T> extends State<GlassSelect<T>> {
  final _popup = GlassPopupController();

  @override
  void dispose() {
    _popup.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chosen = widget.options.indexWhere((o) => o.value == widget.value && widget.value != null);
    final firstOn = widget.options.indexWhere((o) => o.enabled);
    final shown = chosen >= 0 ? widget.options[chosen].label : (widget.placeholder ?? '');
    final enabled = widget.enabled && widget.onChanged != null;

    final trigger = SizedBox(
      width: widget.width,
      height: 48,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 20, end: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                shown,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, height: 1.5),
              ),
            ),
            const Opacity(opacity: 0.6, child: GlassChevron()),
          ],
        ),
      ),
    );

    final list = Builder(
      builder: (context) {
        final dark = GlassPopupScope.maybeOf(context)?.dark ?? false;
        return ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 288),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < widget.options.length; i++)
                    GlassPopupItem(
                      index: i,
                      enabled: widget.options[i].enabled,
                      selected: i == chosen,
                      highlight: dark ? const Color(0x1FFFFFFF) : const Color(0x14000000),
                      onSelected: () => widget.onChanged?.call(widget.options[i].value),
                      child: Text(
                        widget.options[i].label,
                        style: TextStyle(fontWeight: i == chosen ? FontWeight.w600 : FontWeight.w500),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );

    final select = GlassPopup(
      controller: _popup,
      matchWidth: true,
      sideOffset: 12,
      contentRadius: 24,
      contentPadding: const EdgeInsets.all(6),
      itemCount: widget.options.length,
      focusIndex: chosen >= 0 ? chosen : (firstOn >= 0 ? firstOn : 0),
      enabled: enabled,
      tempo: widget.tempo,
      focusNode: widget.focusNode,
      semanticLabel: [if (widget.label != null) widget.label!, shown].join(', '),
      trigger: trigger,
      content: list,
    );

    if (widget.label == null) return select;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        ExcludeSemantics(
          child: Builder(
            builder: (context) {
              final dark = ThemeData.estimateBrightnessForColor(Theme.of(context).scaffoldBackgroundColor) == Brightness.dark;
              return Text(
                widget.label!,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 20 / 14, letterSpacing: 0, color: dark ? Colors.white : const Color(0xFF171717)),
              );
            },
          ),
        ),
        select,
      ],
    );
  }
}

/// The chevron of a select or a menu's control: `m6 9 6 6 6-6` in a 24-unit box, 2 wide with
/// round ends, 16 px, in the icon colour.
class GlassChevron extends StatelessWidget {
  const GlassChevron({super.key});

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717);
    return CustomPaint(size: const Size.square(16), painter: _ChevronPainter(color));
  }
}

class _ChevronPainter extends CustomPainter {
  _ChevronPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      Path()
        ..moveTo(6, 9)
        ..lineTo(12, 15)
        ..lineTo(18, 9),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ChevronPainter old) => old.color != color;
}
