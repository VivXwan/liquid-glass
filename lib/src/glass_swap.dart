import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'glass_tempo.dart';

/// What a glass control says or shows, changing as it does in every glass button
/// (glass-layer.tsx `GlassSwap`): when [child] becomes something else, a [Text] comes in letter
/// by letter, each letter out of a blur and the dark, and anything else (an icon) rises in as
/// one piece out of a soft blur. Nothing plays for the child it was built with.
///
/// Whether the child changed: a [Text] by its words, an [Icon] by its icon, anything else by its
/// type and key (give it a new key to swap it).
class GlassSwap extends StatefulWidget {
  const GlassSwap({super.key, required this.child, this.tempo, this.turn});

  final Widget child;

  /// Changed, the child comes in again even if it looks the same (the original's `key={state}`).
  final Object? turn;

  /// Left out: the app's ([GlassTempo.app]).
  final GlassTempo? tempo;

  @override
  State<GlassSwap> createState() => _GlassSwapState();
}

bool _sameLook(Widget a, Widget b) {
  if (identical(a, b)) return true;
  if (a.runtimeType != b.runtimeType || a.key != b.key) return false;
  if (a is Text && b is Text) return a.data == b.data && a.textSpan == b.textSpan;
  if (a is Icon && b is Icon) return a.icon == b.icon;
  return true;
}

class _GlassSwapState extends State<GlassSwap> with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(vsync: this);
  int _turn = 0;

  @override
  void didUpdateWidget(GlassSwap old) {
    super.didUpdateWidget(old);
    if (!_sameLook(old.child, widget.child) || old.turn != widget.turn) {
      _turn++;
      final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      final tempo = widget.tempo ?? GlassTempo.app.value;
      final text = _textOf(widget.child);
      // Each letter starts 10 ms after the one before it.
      _run.duration = reduced
          ? const Duration(milliseconds: 150)
          : text != null
              ? tempo.letter + Duration(milliseconds: 10 * math.max(0, text.characters.length - 1))
              : tempo.swap;
      _run.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  static String? _textOf(Widget w) => w is Text ? (w.data ?? w.textSpan?.toPlainText()) : null;

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    if (_turn == 0) return child;
    return AnimatedBuilder(
      animation: _run,
      builder: (context, _) {
        if (_run.isCompleted) return child;
        final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        final tempo = widget.tempo ?? GlassTempo.app.value;
        final elapsed = _run.value * (_run.duration?.inMicroseconds ?? 1) / 1e6;
        // Reduced motion keeps what is not movement: the change fades.
        if (reduced) return Opacity(opacity: Curves.easeOut.transform(_run.value), child: child);
        final text = _textOf(child);
        if (text == null || child is! Text) {
          final t = tempo.swapCurve.transform(clamp(elapsed / (tempo.swap.inMicroseconds / 1e6)));
          return _faded(t, blur: 3 * (1 - t), dy: 4 * (1 - t), dark: false, child: child);
        }
        final letters = text.characters.toList();
        final letterSeconds = tempo.letter.inMicroseconds / 1e6;
        return Semantics(
          label: text,
          excludeSemantics: true,
          child: Text.rich(
            TextSpan(
              children: [
                for (var i = 0; i < letters.length; i++)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: _letter(letters[i], tempo.letterCurve.transform(clamp((elapsed - i * 0.01) / letterSeconds)), child),
                  ),
              ],
            ),
            style: child.style,
            textAlign: child.textAlign,
            maxLines: 1,
            softWrap: false,
          ),
        );
      },
    );
  }

  /// One letter `t` of the way in: from a 10 px blur, no light and no opacity.
  Widget _letter(String char, double t, Text from) =>
      _faded(t, blur: 10 * (1 - t), dy: 0, dark: true, child: Text(char, style: from.style));

  static double clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  static Widget _faded(double t, {required double blur, required double dy, required bool dark, required Widget child}) {
    if (t >= 1) return child;
    Widget out = child;
    if (dark) {
      // CSS brightness(t): every colour channel × t.
      out = ColorFiltered(
        colorFilter: ColorFilter.matrix([t, 0, 0, 0, 0, 0, t, 0, 0, 0, 0, 0, t, 0, 0, 0, 0, 0, 1, 0]),
        child: out,
      );
    }
    if (blur > 0.01) {
      out = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal), child: out);
    }
    if (dy != 0) out = Transform.translate(offset: Offset(0, dy), child: out);
    return Opacity(opacity: t, child: out);
  }
}
