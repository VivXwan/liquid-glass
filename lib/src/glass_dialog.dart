import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'engine/outer_shadow.dart';
import 'glass_card.dart';
import 'glass_optics.dart';
import 'glass_popup.dart';
import 'glass_scope.dart';
import 'glass_painted.dart';

/// The pane's glass (glass-dialog.tsx PANE): the surface glass of everything that opens over
/// the page, a 0.3 px line at its edge, black at 8% on light glass and white at 79% on dark.
const _pane = GlassOptics(
  borderColor: Color(0x14000000),
  borderWidth: 0.3,
  frostMix: GlassSurfaceGlass.frostMix,
  frostEdge: GlassSurfaceGlass.frostEdge,
  saturation: GlassSurfaceGlass.saturation,
  bendDepth: GlassSurfaceGlass.bendDepth,
  bendCurve: GlassSurfaceGlass.bendCurve,
  dark: GlassDarkOptics(tintColor: Color(0xFF000000), borderColor: Color(0xC9FFFFFF)),
);

/// Opens [builder]'s [GlassDialog] over the whole page (glass-dialog.tsx): the page dims to
/// [dim] black, the pane rises from 92% on a spring and fades in, and keeps the focus until it is
/// closed. A press outside or Escape closes it with null; an [alert] does not close from outside:
/// only one of its own [GlassDialogClose]s, or Escape, answers it. Resolves to the value the
/// dialog was closed with.
///
/// Inline (glass-dialog.tsx `inline`): with `useRootNavigator: false` the dialog opens on the
/// nearest [Navigator], so a navigator around a frame keeps the pane and its dim inside the frame
/// (take the system's insets off it with [MediaQuery.removePadding]). [dimListenable], if given,
/// says the dim while the dialog is open, in place of [dim], so it can follow a slider.
///
/// The focus starts on the pane's first control (a field's text selected), unless one asks for
/// it with `autofocus`; [focusFirst] `false` leaves it where it was (`initialFocus="none"`, as the
/// tuner's inline dialog has it).
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool alert = false,
  double dim = 0.3,
  ValueListenable<double>? dimListenable,
  bool useRootNavigator = true,
  bool focusFirst = true,
  String? barrierLabel,
}) {
  return Navigator.of(context, rootNavigator: useRootNavigator).push<T>(
    _GlassDialogRoute<T>(
      builder: builder,
      alert: alert,
      dim: dim.clamp(0.0, 1.0),
      dimListenable: dimListenable,
      focusFirst: focusFirst,
      barrierLabel: barrierLabel ?? MaterialLocalizations.of(context).modalBarrierDismissLabel,
      capturedThemes: InheritedTheme.capture(from: context, to: Navigator.of(context, rootNavigator: useRootNavigator).context),
    ),
  );
}

/// The pane's scale opening (MOTION's `linear()`): a spring that overshoots to 109% and settles.
class _Spring extends Curve {
  const _Spring();
  static const _points = [0.0, 0.094, 0.303, 0.54, 0.752, 0.914, 1.02, 1.076, 1.094, 1.089, 1.07, 1.048, 1.027, 1.011, 1.0, 0.993, 0.991, 0.991, 0.993, 0.995, 1.0];

  @override
  double transformInternal(double t) {
    final x = t * (_points.length - 1);
    final i = x.floor().clamp(0, _points.length - 2);
    final f = x - i;
    return _points[i] + (_points[i + 1] - _points[i]) * f;
  }
}

const _closing = Cubic(0.23, 1, 0.32, 1);

class _GlassDialogRoute<T> extends PopupRoute<T> {
  _GlassDialogRoute({
    required this.builder,
    required this.alert,
    required this.dim,
    this.dimListenable,
    this.focusFirst = true,
    required this.barrierLabel,
    required this.capturedThemes,
  });

  final WidgetBuilder builder;
  final bool alert;
  final double dim;
  final ValueListenable<double>? dimListenable;
  final bool focusFirst;
  final CapturedThemes capturedThemes;
  final _pane = GlobalKey(debugLabel: 'GlassDialog pane');

  @override
  final String? barrierLabel;

  @override
  bool get barrierDismissible => !alert;

  // The dim is drawn with the pane's own timing, below.
  @override
  Color? get barrierColor => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 600);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    return capturedThemes.wrap(
      Actions(
        actions: {
          // An alert answers Escape too (as null), though not a press outside.
          DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) {
            Navigator.of(context).maybePop();
            return null;
          }),
        },
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _PaneKey(paneKey: _pane, child: _FirstFocus(enabled: focusFirst, child: Builder(builder: builder))),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedBuilder(
      animation: Listenable.merge([animation, dimListenable]),
      builder: (context, child) {
        final dim = (dimListenable?.value ?? this.dim).clamp(0.0, 1.0);
        final closing = animation.status == AnimationStatus.reverse;
        final ms = animation.value * 600;
        double fade, scale, shade;
        if (closing) {
          // 150 ms: it fades and sinks to 97%; the dim goes with it.
          final t = _closing.transform(animation.value);
          fade = t;
          scale = 0.97 + 0.03 * t;
          shade = Curves.easeOut.transform(animation.value);
        } else {
          fade = Curves.easeOut.transform((ms / 200).clamp(0.0, 1.0));
          scale = 0.92 + 0.08 * const _Spring().transform(animation.value);
          shade = Curves.easeOut.transform((ms / 200).clamp(0.0, 1.0));
        }
        if (reduced) scale = 1;
        // The dim is painted over the page after the pane, around it: the pane's glass bends
        // the page as it is, not dimmed (the original's backdrop is `data-glass-skip`).
        return _Dim(
          paneKey: _pane,
          color: Color.fromRGBO(0, 0, 0, dim * shade),
          at: animation.value,
          child: Opacity(opacity: fade, child: Transform.scale(scale: scale, child: child)),
        );
      },
      child: child,
    );
  }
}

/// Hands the route's key to its [GlassDialog], so the dim can leave the pane out.
class _PaneKey extends InheritedWidget {
  const _PaneKey({required this.paneKey, required super.child});
  final GlobalKey paneKey;
  static GlobalKey? of(BuildContext context) => context.getInheritedWidgetOfExactType<_PaneKey>()?.paneKey;
  @override
  bool updateShouldNotify(_PaneKey old) => old.paneKey != paneKey;
}

class _Dim extends SingleChildRenderObjectWidget {
  const _Dim({required this.paneKey, required this.color, required this.at, super.child});
  final GlobalKey paneKey;
  final Color color;
  final double at;

  @override
  _RenderDim createRenderObject(BuildContext context) => _RenderDim(paneKey, color, at);

  @override
  void updateRenderObject(BuildContext context, _RenderDim r) => r
    ..paneKey = paneKey
    ..color = color
    ..at = at;
}

class _RenderDim extends RenderProxyBox {
  _RenderDim(this.paneKey, this._color, this._at);
  GlobalKey paneKey;
  Color _color;
  double _at;

  set color(Color v) {
    if (v == _color) return;
    _color = v;
    markNeedsPaint();
  }

  /// The pane moves while the dim holds still: repaint with it.
  set at(double v) {
    if (v == _at) return;
    _at = v;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (_color.a == 0) return;
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(offset & size);
    final pane = paneKey.currentContext?.findRenderObject();
    if (pane is RenderBox && pane.attached && pane.hasSize) {
      final m = pane.getTransformTo(this);
      final rect = MatrixUtils.transformRect(m, Offset.zero & pane.size).shift(offset);
      final k = rect.width / pane.size.width;
      path.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(GlassDialog.radius * k)));
    }
    context.canvas.drawPath(path, Paint()..color = _color);
  }
}

/// The first control of the pane takes the focus as it opens, unless one asked for it.
class _FirstFocus extends StatefulWidget {
  const _FirstFocus({required this.enabled, required this.child});
  final bool enabled;
  final Widget child;
  @override
  State<_FirstFocus> createState() => _FirstFocusState();
}

class _FirstFocusState extends State<_FirstFocus> {
  @override
  void initState() {
    super.initState();
    if (!widget.enabled) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final scope = FocusScope.of(context);
      if (scope.focusedChild == null) scope.nextFocus();
    });
  }

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(child: widget.child);
}

/// A pane of frosted glass for [showGlassDialog] (glass-dialog.tsx `GlassDialogContent`, as the
/// site has it): [width] wide at most (448; an alert's 320), radius 38, its [children] 16 px apart
/// (a [GlassDialogDescription] 6 px under the title, a [GlassDialogFooter] 26 px under the rest),
/// a deeper shadow than a card's under it.
class GlassDialog extends StatelessWidget {
  const GlassDialog({super.key, required this.children, this.width = 448, this.tint, this.blur, this.optics, this.shadows = shadow, this.semanticLabel});

  final List<Widget> children;
  final double width;

  /// Left out: the surface glass's 60% and 10.25 px.
  final double? tint, blur;
  final GlassOptics? optics;

  /// The shadow under the pane, painted only outside it (default [shadow]).
  final List<ShadowLayer> shadows;
  final String? semanticLabel;

  static const radius = 38.0;
  static const _radius = BorderRadius.all(Radius.circular(radius));

  /// Under the card's own shadow: the pane stands off the page.
  static const List<ShadowLayer> shadow = [(y: 28, blur: 70, spread: 0, color: Color(0x29000000))];

  @override
  Widget build(BuildContext context) => GlassLive(child: _live(context));

  // Floats over the page's content: it reads what is under it, in a GlassPaintedBackground too.
  Widget _live(BuildContext context) {
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF171717);
    final parts = <Widget>[];
    for (final child in children) {
      if (parts.isNotEmpty) {
        parts.add(SizedBox(height: switch (child) { GlassDialogDescription() => 6, GlassDialogFooter() => 26, _ => 16 }));
      }
      // The footer and a field reach 8 px further out than the words.
      final bleeds = child is GlassDialogFooter || child is GlassDialogField;
      parts.add(bleeds ? child : Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: child));
    }
    return ConstrainedBox(
      key: _PaneKey.of(context),
      constraints: BoxConstraints(maxWidth: width),
      child: CustomPaint(
        painter: OuterShadow(_radius, Directionality.of(context), shadows),
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: semanticLabel,
          child: GlassCard(
            tint: tint ?? GlassSurfaceGlass.tint,
            blur: blur ?? GlassSurfaceGlass.blur,
            optics: _pane.merge(optics),
            borderRadius: _radius,
            // 23 px down, 23 in, 15 up from the bottom (the site's padding and its 1 px border),
            // less the 8 px the footer reaches out.
            padding: const EdgeInsets.fromLTRB(15, 24, 15, 15),
            child: DefaultTextStyle(
              style: TextStyle(color: ink, fontSize: 15, height: 1.5, fontFamily: DefaultTextStyle.of(context).style.fontFamily),
              child: IconTheme.merge(
                data: IconThemeData(color: ink, size: 16),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: parts),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Names a [GlassDialog]: 17 px semibold.
class GlassDialogTitle extends StatelessWidget {
  const GlassDialogTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 22 / 17)),
      );
}

/// Says what a [GlassDialog] is about: 15 px at 70%.
class GlassDialogDescription extends StatelessWidget {
  const GlassDialogDescription(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Opacity(opacity: 0.7, child: Text(text, style: const TextStyle(fontSize: 15, height: 20 / 15)));
}

/// An alert's mark above its title: a 48 px disc of the text colour at 8% with a 24 px [icon].
class GlassDialogIcon extends StatelessWidget {
  const GlassDialogIcon(this.icon, {super.key});
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    final ink = DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        width: 48,
        height: 48,
        margin: const EdgeInsets.only(bottom: 0),
        decoration: BoxDecoration(color: ink.withValues(alpha: 0.08), shape: BoxShape.circle),
        child: Center(child: IconTheme.merge(data: const IconThemeData(size: 24), child: icon)),
      ),
    );
  }
}

/// A text field in a [GlassDialog]: a 48 px pill of the text colour at 8%, reaching 8 px further
/// out than the words.
class GlassDialogField extends StatelessWidget {
  const GlassDialogField({super.key, this.controller, this.autofocus = false, this.semanticLabel, this.hintText, this.onSubmitted});
  final TextEditingController? controller;
  final bool autofocus;
  final String? semanticLabel, hintText;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final ink = style.color ?? const Color(0xFF171717);
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      alignment: Alignment.centerLeft,
      decoration: ShapeDecoration(color: ink.withValues(alpha: 0.08), shape: const StadiumBorder()),
      child: Semantics(
        label: semanticLabel,
        // The browser's selection: light blue on light glass.
        child: TextSelectionTheme(
          data: TextSelectionThemeData(selectionColor: ink.computeLuminance() > 0.5 ? const Color(0x993291FF) : const Color(0xFFB3D4FC)),
          child: Material(
            type: MaterialType.transparency,
            child: TextField(
          controller: controller,
          autofocus: autofocus,
          onSubmitted: onSubmitted,
          style: style.copyWith(fontSize: 15),
          cursorColor: ink,
          decoration: InputDecoration.collapsed(hintText: hintText, hintStyle: style.copyWith(color: ink.withValues(alpha: 0.5))),
            ),
          ),
        ),
      ),
    );
  }
}

/// A [GlassDialog]'s buttons: side by side, sharing the width 10 px apart; where they do not
/// fit, stacked, the first at the bottom.
class GlassDialogFooter extends StatelessWidget {
  const GlassDialogFooter({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final each = (box.maxWidth - 10 * (children.length - 1)) / children.length;
          if (each >= 96) {
            return Row(spacing: 10, children: [for (final c in children) Expanded(child: c)]);
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: children.reversed.toList(),
          );
        },
      );
}

/// How a [GlassDialogClose] looks.
enum GlassDialogCloseVariant {
  /// A soft pill of the text colour at 10%.
  quiet,

  /// The main action: blue, white words.
  solid,

  /// A choice that destroys: red, white words.
  destructive,
}

/// A button that closes its dialog with [value]: [onPressed] runs first. A 48 px pill, 15 px
/// semibold; it sinks to 97% while pressed.
class GlassDialogClose<T> extends StatefulWidget {
  const GlassDialogClose({super.key, required this.child, this.value, this.onPressed, this.variant = GlassDialogCloseVariant.quiet, this.icon, this.autofocus = false});
  final Widget child;
  final Widget? icon;
  final T? value;
  final VoidCallback? onPressed;
  final GlassDialogCloseVariant variant;
  final bool autofocus;

  @override
  State<GlassDialogClose<T>> createState() => _GlassDialogCloseState<T>();
}

class _GlassDialogCloseState<T> extends State<GlassDialogClose<T>> {
  bool _hover = false, _down = false, _ring = false;

  void _close() {
    widget.onPressed?.call();
    Navigator.of(context).pop<T>(widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final ink = DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717);
    final dark = ink.computeLuminance() > 0.5;
    final (Color fill, Color text) = switch (widget.variant) {
      GlassDialogCloseVariant.quiet => (ink.withValues(alpha: _hover ? 0.15 : 0.1), ink),
      GlassDialogCloseVariant.solid => (
          dark ? (_hover ? const Color(0xFF26A1FF) : const Color(0xFF0091FF)) : (_hover ? const Color(0xFF0081F2) : const Color(0xFF0088FF)),
          Colors.white,
        ),
      GlassDialogCloseVariant.destructive => (_hover ? const Color(0xFFB91C1C) : const Color(0xFFDC2626), Colors.white),
    };
    Widget button = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w600, height: 1.5),
        maxLines: 1,
        softWrap: false,
        child: IconTheme.merge(
          data: IconThemeData(color: text, size: 16),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [?widget.icon, Flexible(child: widget.child)]),
        ),
      ),
    );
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
      onTap: _close,
      child: FocusableActionDetector(
        autofocus: widget.autofocus,
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (h) => setState(() => _hover = h),
        onShowFocusHighlight: (f) => setState(() => _ring = f),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            _close();
            return null;
          }),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) {
            setState(() => _down = false);
            _close();
          },
          onTapCancel: () => setState(() => _down = false),
          child: button,
        ),
      ),
    );
  }
}
