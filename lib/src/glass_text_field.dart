import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'glass_layer.dart';
import 'glass_optics.dart';
import 'glass_scope.dart';

/// A field of glass to type in: one line in a capsule 48 px high (the search field's), or
/// several in a rounded box, with a [label] over it, a [hint] in it, a [prefix] and a [suffix]
/// (icons, a button) at its ends and an [errorText] under it. Focused, a ring of the ink (red
/// with an error) runs round its edge; a press anywhere on the glass focuses it.
///
/// ```dart
/// GlassTextField(
///   label: 'Name',
///   hint: 'As on the scroll',
///   prefix: Icon(Icons.person_outline),
///   onChanged: (v) => name = v,
/// )
/// ```
class GlassTextField extends StatefulWidget {
  const GlassTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.hint,
    this.prefix,
    this.suffix,
    this.errorText,
    this.minLines,
    this.maxLines = 1,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.autofocus = false,
    this.enabled = true,
    this.readOnly = false,
    this.maxLength,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.tint = 0.6,
    this.blur = 0,
    this.optics = const GlassOptics(),
    this.style,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// Over the field, and what a screen reader calls it.
  final String? label;

  /// In the field while it is empty.
  final String? hint;

  /// At its start and its end (an icon, a button).
  final Widget? prefix;
  final Widget? suffix;

  /// Under the field, in red, with the ring red too.
  final String? errorText;

  /// Lines: one (default) in a capsule; more, or null for as many as it takes, in a rounded box.
  final int? minLines;
  final int? maxLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final bool obscureText;
  final bool autofocus;
  final bool enabled;
  final bool readOnly;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onEditingComplete;

  /// The glass, as [GlassLayer]'s.
  final double tint, blur;
  final GlassOptics optics;

  /// The text's style (the ambient style, 16 px, in the page's ink).
  final TextStyle? style;

  /// The one-line field's height.
  static const height = 48.0;

  @override
  State<GlassTextField> createState() => _GlassTextFieldState();
}

class _GlassTextFieldState extends State<GlassTextField> {
  FocusNode? _own;
  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
  }

  @override
  void didUpdateWidget(GlassTextField old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _own)?.removeListener(_changed);
      _focus.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_changed);
    _own?.dispose();
    super.dispose();
  }

  void _changed() {
    if (_focused != _focus.hasFocus) setState(() => _focused = _focus.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF171717);
    final red = dark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final error = widget.errorText;
    final single = widget.maxLines == 1;
    final radius = BorderRadius.circular(single ? GlassTextField.height / 2 : 20);
    final style = DefaultTextStyle.of(context).style.copyWith(color: ink, fontSize: 16, height: 1.25, letterSpacing: 0).merge(widget.style);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final ring = error != null ? red : (_focused ? ink.withValues(alpha: 0.45) : const Color(0x00000000));

    final field = TextField(
      controller: widget.controller,
      focusNode: _focus,
      style: style,
      cursorColor: ink,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      textCapitalization: widget.textCapitalization,
      obscureText: widget.obscureText,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      maxLength: widget.maxLength,
      inputFormatters: widget.inputFormatters,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      onEditingComplete: widget.onEditingComplete,
      decoration: InputDecoration.collapsed(
        hintText: widget.hint,
        hintStyle: style.copyWith(color: ink.withValues(alpha: 0.45)),
      ).copyWith(counterText: '', semanticCounterText: ''),
    );

    Widget body = Padding(
      padding: EdgeInsetsDirectional.only(start: widget.prefix == null ? 18 : 14, end: widget.suffix == null ? 18 : 8),
      child: IconTheme.merge(
        data: IconThemeData(color: ink.withValues(alpha: 0.6), size: 20),
        child: Row(
          crossAxisAlignment: single ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [
            if (widget.prefix != null)
              Padding(
                padding: EdgeInsetsDirectional.only(end: 10, top: single ? 0 : 14),
                child: widget.prefix,
              ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: single ? 0 : 14),
                child: Material(type: MaterialType.transparency, child: field),
              ),
            ),
            if (widget.suffix != null)
              Padding(
                padding: EdgeInsetsDirectional.only(start: 6, top: single ? 0 : 6),
                child: widget.suffix,
              ),
          ],
        ),
      ),
    );
    body = ConstrainedBox(
      constraints: BoxConstraints(minHeight: GlassTextField.height),
      child: single ? SizedBox(height: GlassTextField.height, child: body) : body,
    );

    final glass = Opacity(
      opacity: widget.enabled ? 1 : 0.5,
      child: GlassLayer(
        tint: widget.tint,
        blur: widget.blur,
        swell: false,
        pull: false,
        optics: widget.optics,
        borderRadius: radius,
        child: Stack(
          children: [
            // A press anywhere on the glass goes to the text.
            GestureDetector(behavior: HitTestBehavior.translucent, onTap: widget.enabled ? _focus.requestFocus : null, child: body),
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: still ? Duration.zero : const Duration(milliseconds: 160),
                  decoration: BoxDecoration(borderRadius: radius, border: Border.all(color: ring, width: 1.5)),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final label = widget.label;
    return Semantics(
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6, bottom: 6),
              child: ExcludeSemantics(
                child: Text(label, style: style.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: ink.withValues(alpha: 0.7))),
              ),
            ),
          glass,
          if (error != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6, top: 6),
              child: Semantics(liveRegion: true, child: Text(error, style: style.copyWith(fontSize: 13, color: red))),
            ),
        ],
      ),
    );
  }
}
