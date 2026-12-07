import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'engine/glass_program.dart';
import 'glass_button.dart' show GlassPressCallback;
import 'glass_layer.dart';
import 'glass_sweep.dart';
import 'glass_scope.dart';
import 'glass_swap.dart';
import 'glass_tempo.dart';
import 'glass_haptics.dart';

/// Where a [GlassActionButton] is in its action.
enum GlassActionState { idle, pending, success }

/// The sizes of a [GlassActionButton] (glass-action-button.tsx `sizes`). The droplet is as tall
/// as the button; apart, the body keeps [apart] px free at its end (droplet and gap), merged just
/// the icon's slot, [merged].
enum GlassActionButtonSize {
  sm(height: 32, paddingStart: 16, fontSize: 13, iconSize: 14, apart: 52, merged: 30),
  md(height: 40, paddingStart: 20, fontSize: 14, iconSize: 16, apart: 65, merged: 36),
  lg(height: 48, paddingStart: 24, fontSize: 15, iconSize: 18, apart: 78, merged: 42);

  const GlassActionButtonSize({
    required this.height,
    required this.paddingStart,
    required this.fontSize,
    required this.iconSize,
    required this.apart,
    required this.merged,
  });
  final double height, paddingStart, fontSize, iconSize, apart, merged;
}

/// A button for one async action, whose arrow is a droplet of glass of its own
/// (glass-action-button.tsx). Pressed, the droplet melts into the body and stays merged while the
/// action runs (a spinner turns where the arrow was) and after it succeeds (a check draws itself
/// in, and the glass swells once, stretching the label with it):
///
/// ```dart
/// GlassActionButton(
///   material: GlassMaterial.tinted,
///   color: const Color(0xFF0A6CFF),
///   pendingLabel: const Text('Deploying'),
///   successLabel: const Text('Deployed'),
///   onAction: deploy, // return the Future: pending lasts until it completes
///   child: const Text('Deploy'),
/// )
/// ```
///
/// If the action throws, the droplet splits off again, [errorLabel] takes the label's place until
/// the next press and [onActionError] is called. [resetAfter] splits it off again after a
/// success; by default it stays merged. Change [resetKey] to split it off yourself ("Start
/// over"). A [Text] label changes letter by letter, each coming out of a blur and the dark; any
/// other label rises in as one piece.
///
/// [sweep] is for the one action that turns the whole page (Pay, Publish, Sign in): under a
/// [GlassSweep], the page leans in while the action runs, and when it succeeds a wave crosses the
/// screen with the next page behind it; the success lands inside the turn, behind the wave.
///
/// ```dart
/// GlassActionButton(
///   onAction: pay,
///   sweep: GlassActionSweep(from: GlassSweepFrom.center, change: () => setState(() => paid = true)),
///   child: const Text('Pay now'),
/// )
/// ```
class GlassActionButton extends StatefulWidget {
  const GlassActionButton({
    super.key,
    required this.child,
    required this.onAction,
    this.onActionError,
    this.pendingLabel,
    this.successLabel,
    this.errorLabel,
    this.resetAfter,
    this.resetKey,
    this.icon,
    this.material = GlassMaterial.clear,
    this.size = GlassActionButtonSize.md,
    this.tint = 0.6,
    this.color,
    this.foregroundColor,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    this.sweep,
  });

  /// Turns the page behind a wave on a success ([GlassSweep]). Where no sweep can play, the
  /// success lands and [GlassActionSweep.change] runs as they would without it.
  final GlassActionSweep? sweep;

  /// The idle label; also what a screen reader calls the button.
  final Widget child;

  /// Runs on press. Return a [Future] to stay pending until it completes. Null: disabled.
  final GlassPressCallback? onAction;

  /// Called when [onAction] throws or its Future fails; the button returns to idle.
  final void Function(Object error, StackTrace stack)? onActionError;

  /// The label while [onAction] runs. Left out: the idle label.
  final Widget? pendingLabel;

  /// The label after [onAction] succeeds. Left out: the idle label.
  final Widget? successLabel;

  /// Replaces the idle label after a failure, until the next press: say what went wrong and that
  /// a press tries again. Left out: the idle label.
  final Widget? errorLabel;

  /// How long after a success the droplet splits off again. Left out: it stays merged.
  final Duration? resetAfter;

  /// Change it to return to idle: the droplet splits off again, and a running action's result is
  /// dropped.
  final Object? resetKey;

  /// The droplet's idle icon. Left out: an arrow.
  final Widget? icon;

  final GlassMaterial material;
  final GlassActionButtonSize size;

  /// Clear glass: how much tint covers what lies behind it (0–1).
  final double tint;

  /// Tinted glass: its colour.
  final Color? color;

  /// The label's and the icon's colour. Left out: dark or white, whichever reads on the glass.
  final Color? foregroundColor;

  /// What a screen reader calls the button when [child] is not a [Text].
  final String? semanticLabel;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<GlassActionButton> createState() => _GlassActionButtonState();
}

/// The page's turn on a [GlassActionButton]'s success ([GlassSweep.turn]), with the action as its
/// work.
@immutable
class GlassActionSweep {
  const GlassActionSweep({this.change, this.from, this.colors, this.tune});

  /// What turns the page (a route pushed, a state set), with the success.
  final FutureOr<void> Function()? change;

  /// Where the wave comes from. Default: the [GlassSweep]'s own.
  final GlassSweepFrom? from;

  /// Four colours of your own, from the back of the wake to its front. Default: the [GlassSweep]'s.
  final List<Color>? colors;
  final GlassSweepTune? tune;
}

// Merged, the icon moves this far in from the droplet's centre (glass-action-button.tsx `MERGED_SHIFT`).
const double _mergedShift = 3;

// Letter by letter at the quick tempo; a label in one piece, and how long the check takes to draw
// itself (seconds); then how long the glass stays swollen after a success.
const double _letter = 0.25, _letterGap = 0.01, _rise = 0.25, _check = 0.54, _successWait = 0.6;

// The label's width and the droplet's room spring over 300 ms.
const _ease = Duration(milliseconds: 300);
const _easeCurve = Cubic(0.2, 0.8, 0.2, 1);

String? _textOf(Widget? w) => w is Text ? (w.data ?? w.textSpan?.toPlainText()) : null;

class _GlassActionButtonState extends State<GlassActionButton> {
  var _state = GlassActionState.idle;
  // The last action failed: the idle label gives way to `errorLabel` until the next press.
  bool _failed = false;
  // Swaps animate only after the first press.
  bool _touched = false;
  // Counts the successes: each one makes the glass swell once.
  int _landed = 0;
  int _runId = 0;
  Timer? _reset;
  bool _keyDown = false;
  bool _focusRing = false;

  bool get _disabled => widget.onAction == null;

  @override
  void initState() {
    super.initState();
    if (GlassProgram.program == null) {
      GlassProgram.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didUpdateWidget(GlassActionButton old) {
    super.didUpdateWidget(old);
    // A new resetKey returns to idle from wherever the button is: a running action's result no
    // longer reaches it.
    if (old.resetKey != widget.resetKey) {
      _runId++;
      _reset?.cancel();
      _state = GlassActionState.idle;
      _failed = false;
    }
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  void _run() {
    if (_state != GlassActionState.idle || _disabled) return;
    GlassHaptic.press.play(context);
    final id = ++_runId;
    bool current() => mounted && id == _runId;
    setState(() {
      _touched = true;
      _failed = false;
      _state = GlassActionState.pending;
    });
    // An action that throws at once fails as one whose Future fails does.
    final work = Future.sync(widget.onAction!);
    final turn = widget.sweep;
    if (turn != null) {
      void fail(Object error, StackTrace stack) {
        if (current()) {
          setState(() {
            _state = GlassActionState.idle;
            _failed = true;
          });
        }
        widget.onActionError?.call(error, stack);
      }

      // The page turns on the success: it lands inside the sweep's change, with the caller's own,
      // so that it is behind the wave and not ahead of it.
      FutureOr<void> change() {
        if (current()) {
          setState(() {
            _state = GlassActionState.success;
            _landed++;
          });
        }
        return turn.change?.call();
      }

      // Clear glass shows the page: kept clear of the ring it would be a hole in the wave.
      final played = GlassSweep.turn(context, control: context, from: turn.from, colors: turn.colors, tune: turn.tune, work: work, change: change, keepClear: widget.material != GlassMaterial.clear);
      if (played) {
        work.then((_) {}, onError: fail);
      } else {
        work.then((_) => change(), onError: fail);
      }
      return;
    }
    work.then(
      (_) {
        if (!current()) return;
        setState(() {
          _state = GlassActionState.success;
          _landed++;
        });
        final after = widget.resetAfter;
        if (after != null && after > Duration.zero) {
          _reset?.cancel();
          _reset = Timer(after, () {
            if (current()) setState(() => _state = GlassActionState.idle);
          });
        }
      },
      onError: (Object error, StackTrace stack) {
        if (current()) {
          setState(() {
            _state = GlassActionState.idle;
            _failed = true;
          });
        }
        widget.onActionError?.call(error, stack);
      },
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final key = e.logicalKey;
    if (key != LogicalKeyboardKey.space && key != LogicalKeyboardKey.enter && key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (_state != GlassActionState.idle || _disabled) return KeyEventResult.handled;
    if (e is KeyDownEvent) {
      setState(() => _keyDown = true);
    } else if (e is KeyUpEvent && _keyDown) {
      setState(() => _keyDown = false);
      _run();
    }
    return KeyEventResult.handled;
  }

  Widget get _label => switch (_state) {
        GlassActionState.pending => widget.pendingLabel ?? widget.child,
        GlassActionState.success => widget.successLabel ?? widget.child,
        GlassActionState.idle => _failed ? (widget.errorLabel ?? widget.child) : widget.child,
      };

  String get _status => _textOf(switch (_state) {
            GlassActionState.pending => widget.pendingLabel,
            GlassActionState.success => widget.successLabel,
            GlassActionState.idle => _failed ? widget.errorLabel : null,
          }) ??
      '';

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final idle = _state == GlassActionState.idle;
    final drawn = !GlassScope.plainOf(context) && (GlassProgram.program != null || glassAssumeDrawn);
    final label = _label;
    // How long the success swell holds: the label's own entrance (the check's, if longer), then the wait.
    final text = _textOf(label);
    final entrance = !_touched ? 0.0 : (text != null ? _letter + _letterGap * math.max(0, text.characters.length - 1) : _rise);
    final swollen = math.max(entrance, _touched ? _check : 0.0) + _successWait;

    final body = Builder(
      builder: (context) {
        final fg = widget.foregroundColor ??
            (GlassTone.of(context) == GlassTone.dark ? Colors.white : const Color(0xFF171717));
        final bend = GlassBend.of(context);
        Widget bent(Widget child) =>
            bend == const Offset(1, 1) ? child : Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(bend.dx, bend.dy, 1), child: child);
        final glyph = switch (_state) {
          GlassActionState.pending => _Glyph(_GlyphKind.spinner, color: fg, size: s.iconSize),
          GlassActionState.success => _Glyph(_GlyphKind.check, color: fg, size: s.iconSize),
          GlassActionState.idle => widget.icon ?? _Glyph(_GlyphKind.arrow, color: fg, size: s.iconSize),
        };
        return DefaultTextStyle.merge(
          style: TextStyle(fontSize: s.fontSize, fontWeight: FontWeight.w600, color: fg, height: 1.5, letterSpacing: 0),
          maxLines: 1,
          softWrap: false,
          child: IconTheme.merge(
            data: IconThemeData(color: fg, size: s.iconSize),
            child: SizedBox(
              height: s.height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: s.paddingStart, end: s.merged),
                    child: SizedBox(
                      height: s.height,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _LabelBox(
                            sizer: label,
                            child: bent(GlassSwap(tempo: GlassTempo.quick, turn: _state, child: label)),
                          ),
                          AnimatedContainer(duration: _ease, curve: _easeCurve, width: idle ? s.apart - s.merged : 0),
                        ],
                      ),
                    ),
                  ),
                  // A divider for the plain look, where no glass draws the droplet.
                  if (idle && !drawn)
                    PositionedDirectional(
                      end: s.height,
                      top: 8,
                      bottom: 8,
                      width: 1,
                      child: ColoredBox(color: fg.withValues(alpha: fg.a * 0.2)),
                    ),
                  PositionedDirectional(
                    end: 0,
                    top: 0,
                    width: s.height,
                    height: s.height,
                    child: GlassDrop(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: idle ? 0 : -_mergedShift),
                        duration: _ease,
                        curve: _easeCurve,
                        builder: (context, dx, child) => Transform.translate(
                          offset: Offset(Directionality.of(context) == TextDirection.rtl ? -dx : dx, 0),
                          child: child,
                        ),
                        child: bent(Center(child: GlassSwap(tempo: GlassTempo.quick, turn: _state, child: glyph))),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    Widget button = GlassLayer(
      material: widget.material,
      tint: widget.tint,
      color: widget.color,
      enabled: !_disabled,
      busy: !idle,
      pressed: _keyDown,
      droplet: idle ? GlassDroplet.apart : GlassDroplet.merged,
      pulse: _landed,
      pulseHold: swollen,
      child: ExcludeSemantics(child: body),
    );

    // A keyboard focus shows a ring 2 px outside the glass, 2 px off it.
    button = CustomPaint(foregroundPainter: _focusRing ? const _FocusRing() : null, child: button);

    return Opacity(
      opacity: _disabled ? 0.4 : 1,
      child: Semantics(
        container: true,
        button: true,
        enabled: !_disabled,
        label: widget.semanticLabel ?? _textOf(widget.child),
        child: Focus(
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          canRequestFocus: !_disabled,
          onKeyEvent: _onKey,
          onFocusChange: (focused) {
            final ring = focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
            if (ring != _focusRing) setState(() => _focusRing = ring);
            if (!focused && _keyDown) setState(() => _keyDown = false);
          },
          child: MouseRegion(
            cursor: _disabled ? SystemMouseCursors.forbidden : (idle ? SystemMouseCursors.click : MouseCursor.defer),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: idle && !_disabled ? _run : null,
              child: Stack(
                children: [
                  button,
                  // What the action is doing, said as it changes.
                  if (_status.isNotEmpty)
                    Positioned.fill(child: Semantics(container: true, liveRegion: true, label: _status, child: const SizedBox.shrink())),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The label's box: as wide as [sizer] (springing to a new width), and what is in it shown
/// through a box 16 px larger on every side that fades out over its outer 8 px, so a letter's blur
/// is never cut off at a hard edge.
class _LabelBox extends StatelessWidget {
  const _LabelBox({required this.sizer, required this.child});
  final Widget sizer, child;

  static Shader _fade(Rect r, Alignment from, Alignment to, double extent) {
    final e = (8 / extent).clamp(0.0, 0.5);
    return LinearGradient(
      begin: from,
      end: to,
      colors: const [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
      stops: [0, e, 1 - e, 1],
    ).createShader(r);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: AlignmentDirectional.centerStart,
      children: [
        AnimatedSize(
          duration: _ease,
          curve: _easeCurve,
          alignment: AlignmentDirectional.centerStart,
          clipBehavior: Clip.none,
          child: Opacity(opacity: 0, child: sizer),
        ),
        Positioned(
          left: -16,
          right: -16,
          top: -16,
          bottom: -16,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => _fade(r, Alignment.centerLeft, Alignment.centerRight, r.width),
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => _fade(r, Alignment.topCenter, Alignment.bottomCenter, r.height),
              child: ClipRect(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: OverflowBox(
                    alignment: AlignmentDirectional.centerStart,
                    minWidth: 0,
                    maxWidth: double.infinity,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

enum _GlyphKind { arrow, spinner, check }

/// The droplet's own icons, drawn as the original's (a 24-unit box, round ends): an arrow set one
/// unit left of the centre (the head carries the weight), a spinner that turns once in 0.8 s
/// (breathes under reduced motion), and a check that draws itself in.
class _Glyph extends StatefulWidget {
  const _Glyph(this.kind, {required this.color, required this.size});
  final _GlyphKind kind;
  final Color color;
  final double size;

  @override
  State<_Glyph> createState() => _GlyphState();
}

class _GlyphState extends State<_Glyph> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this);
  bool? _reduced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced == _reduced) return;
    _reduced = reduced;
    switch (widget.kind) {
      case _GlyphKind.arrow:
        break;
      case _GlyphKind.spinner:
        _t.duration = Duration(milliseconds: reduced ? 1600 : 800);
        _t.repeat();
      case _GlyphKind.check:
        _t.duration = const Duration(milliseconds: 540);
        if (reduced) {
          _t.value = 1;
        } else {
          _t.forward(from: 0);
        }
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, _) {
          var t = _t.value;
          var opacity = 1.0;
          if (widget.kind == _GlyphKind.spinner && _reduced == true) {
            // Breathing: down to 0.35 and back, eased.
            opacity = 1 - 0.65 * Curves.easeInOut.transform(t < 0.5 ? t * 2 : 2 - t * 2);
            t = 0;
          }
          if (widget.kind == _GlyphKind.check) {
            // Drawn over 0.42 s from 0.12 s in.
            t = const Cubic(0.65, 0, 0.35, 1).transform(((t * 0.54 - 0.12) / 0.42).clamp(0.0, 1.0));
          }
          return CustomPaint(painter: _GlyphPainter(widget.kind, widget.color.withValues(alpha: widget.color.a * opacity), t));
        },
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.kind, this.color, this.t);
  final _GlyphKind kind;
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = kind == _GlyphKind.arrow ? 2 : 2.5;
    switch (kind) {
      case _GlyphKind.arrow:
        canvas.drawPath(
          Path()
            ..moveTo(4, 12)
            ..lineTo(18, 12)
            ..moveTo(11, 5)
            ..lineTo(18, 12)
            ..lineTo(11, 19),
          paint,
        );
      case _GlyphKind.spinner:
        // M21 12 a9 9 0 1 1 -6.22 -8.56: from 3 o'clock round 288° clockwise.
        canvas.translate(12, 12);
        canvas.rotate(t * 2 * math.pi);
        canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: 9), 0, 288 * math.pi / 180, false, paint);
      case _GlyphKind.check:
        // M4.5 12.75 l6 6 9 -13.5, dashed 25 long, its offset running from 25 to 0.
        final path = Path()
          ..moveTo(4.5, 12.75)
          ..lineTo(10.5, 18.75)
          ..lineTo(19.5, 5.25);
        if (t >= 1) {
          canvas.drawPath(path, paint);
        } else if (t > 0) {
          for (final m in path.computeMetrics()) {
            canvas.drawPath(m.extractPath(0, 25 * t), paint);
          }
        }
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.kind != kind || old.color != color || old.t != t;
}

class _FocusRing extends CustomPainter {
  const _FocusRing();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).inflate(3), Radius.circular(size.height / 2 + 3)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF3291FF),
    );
  }

  @override
  bool shouldRepaint(_FocusRing old) => false;
}
