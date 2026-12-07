import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'engine/spring.dart';
import 'glass_haptics.dart';
import 'glass_scope.dart';
import 'glass_shape.dart';

/// Pull to refresh with a drop of glass. Pulled down from the top of [child] (a scrollable), a
/// drop of glass hangs from the top edge on a neck that thins as it stretches; past
/// [triggerDistance] the neck lets go and the drop rounds. Let go there, it holds below the edge
/// and turns while [onRefresh] runs, then rises back and melts into the edge. Let go short of
/// the line, it is drawn back up.
///
/// Works with a bouncing list (the list comes down with the pull and the drop hangs in the gap)
/// and a clamping one (the drop comes down over the list, which does not glow at its edge).
///
/// ```dart
/// GlassRefreshIndicator(
///   onRefresh: () => verses.reload(),
///   child: ListView(children: [for (final v in verses) ListTile(title: Text(v))]),
/// )
/// ```
class GlassRefreshIndicator extends StatefulWidget {
  const GlassRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.triggerDistance = 88,
    this.edgeOffset = 0,
    this.semanticsLabel = 'Refreshing',
  });

  /// The work; the drop turns until its future completes.
  final Future<void> Function() onRefresh;
  final Widget child;

  /// How far (px) the list must be pulled for a refresh.
  final double triggerDistance;

  /// How far below the top of [child] the drop hangs from (under a bar laid over the list).
  final double edgeOffset;

  /// Read out while it refreshes.
  final String semanticsLabel;

  /// The drop's size, and where it holds while it turns (its centre, px below the edge).
  static const dropSize = 40.0;
  static const holdAt = 52.0;

  @override
  State<GlassRefreshIndicator> createState() => GlassRefreshIndicatorState();
}

enum _Phase { idle, pulling, running, done }

class GlassRefreshIndicatorState extends State<GlassRefreshIndicator> with TickerProviderStateMixin {
  _Phase _phase = _Phase.idle;
  double _pull = 0;
  bool _armed = false;

  /// Back up to the edge, after a pull let go short or the work done (1 → 0).
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 420))
    ..addListener(() => setState(() {}))
    ..addStatusListener((s) {
      if (s == AnimationStatus.dismissed && _phase != _Phase.pulling) {
        setState(() {
          _phase = _Phase.idle;
          _pull = 0;
        });
      }
    });

  /// Where the drop was, and how large, when it began to go back up.
  ({double y, double r}) _goneFrom = (y: 0, r: 4);

  /// The turn while the work runs.
  late final AnimationController _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  /// From the pull, the drop settling into its hold (0 → 1).
  late final AnimationController _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 320))
    ..addListener(() => setState(() {}));
  double _from = 0;

  @override
  void dispose() {
    _back.dispose();
    _turn.dispose();
    _settle.dispose();
    super.dispose();
  }

  /// Refreshes as if pulled: the drop comes down, turns while [GlassRefreshIndicator.onRefresh]
  /// runs, and goes. Completes when the work does.
  Future<void> show() {
    _from = 0;
    return _run();
  }

  Future<void> _run() async {
    setState(() => _phase = _Phase.running);
    _back.value = 1;
    _settle.forward(from: 0);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!still) _turn.repeat();
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        _turn.stop();
        setState(() {
          _phase = _Phase.done;
          _goneFrom = (y: GlassRefreshIndicator.holdAt, r: GlassRefreshIndicator.dropSize / 2);
        });
        await _back.reverse(from: 1);
      }
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (_phase == _Phase.running || _phase == _Phase.done) return false;
    final atTop = n.metrics.extentBefore == 0 || n.metrics.pixels <= n.metrics.minScrollExtent;
    if (n is ScrollStartNotification && n.dragDetails != null && atTop) {
      _back.stop();
      setState(() {
        _phase = _Phase.pulling;
        _pull = 0;
        _armed = false;
      });
    } else if (_phase == _Phase.pulling) {
      // Let go: the list's own motion from here on (springing back, a fling) is not the pull.
      if (n is ScrollEndNotification || (n is ScrollUpdateNotification && n.dragDetails == null) || (n is OverscrollNotification && n.dragDetails == null)) {
        _release();
      } else if (n is ScrollUpdateNotification) {
        final over = n.metrics.minScrollExtent - n.metrics.pixels;
        if (over > 0) {
          // A bouncing list: the pull is how far it has come past its top.
          _setPull(over);
        } else if (_pull > 0 && (n.scrollDelta ?? 0) > 0) {
          // A clamping list scrolled back up under the drop: the pull gives way first.
          _setPull(_pull - n.scrollDelta!);
        } else if (over <= 0 && n.dragDetails != null && n.metrics.pixels > n.metrics.minScrollExtent + 1) {
          _cancel();
        }
      } else if (n is OverscrollNotification && n.dragDetails != null && n.overscroll < 0) {
        // A clamping list: the pull grows with what it would have scrolled, half of it.
        _setPull(_pull - n.overscroll * 0.5);
      }
    }
    return false;
  }

  void _setPull(double v) {
    final pull = math.max(0.0, v);
    final armed = pull >= widget.triggerDistance;
    if (armed && !_armed) GlassHaptic.snap.play(context);
    setState(() {
      _pull = pull;
      _armed = armed;
    });
  }

  void _release() {
    if (_phase != _Phase.pulling) return;
    if (_armed) {
      _from = _dropY(_pull);
      _run();
    } else {
      _cancel();
    }
  }

  void _cancel() {
    if (_pull <= 0) {
      setState(() => _phase = _Phase.idle);
      return;
    }
    setState(() {
      _phase = _Phase.done;
      _goneFrom = (y: _dropY(_pull), r: _dropR(_pull));
    });
    _back.reverse(from: 1);
  }

  /// The drop's radius for a pull: it swells to its size by seven tenths of the way.
  double _dropR(double pull) => lerp(5, GlassRefreshIndicator.dropSize / 2, smooth(0, 0.7, clamp01(pull / widget.triggerDistance)));

  /// The drop's centre below the edge for a pull: it follows the pull, a little behind it.
  double _dropY(double pull) => math.min(pull * 0.72, widget.triggerDistance * 0.72 + math.sqrt(math.max(0.0, pull - widget.triggerDistance)) * 4);

  @override
  Widget build(BuildContext context) {
    final busy = _phase == _Phase.running;
    return NotificationListener<OverscrollIndicatorNotification>(
      onNotification: (n) {
        if (_phase != _Phase.idle && n.leading) n.disallowIndicator();
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: Stack(
          children: [
            Semantics(
              liveRegion: busy,
              label: busy ? widget.semanticsLabel : null,
              child: widget.child,
            ),
            if (_phase != _Phase.idle)
              Positioned(
                top: widget.edgeOffset,
                left: 0,
                right: 0,
                height: GlassRefreshIndicator.holdAt + GlassRefreshIndicator.dropSize + 60,
                child: IgnorePointer(child: _drop(context)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _drop(BuildContext context) {
    const size = GlassRefreshIndicator.dropSize;
    final trigger = widget.triggerDistance;
    // How far along: the pull towards the line, or the way back up (1 at the hold, 0 at the edge).
    final double y, r, k, edge;
    double spin = 0;
    switch (_phase) {
      case _Phase.pulling:
        final t = clamp01(_pull / trigger);
        y = _dropY(_pull);
        r = _dropR(_pull);
        // The neck: soft while the drop is near the edge, thinning to nothing at the line.
        k = _armed ? 0 : lerp(90, 56, t) * (1 - smooth(0.9, 1, t));
        edge = _armed ? 0 : lerp(9, 4, t);
      case _Phase.running:
        final s = Curves.easeOutBack.transform(_settle.value);
        y = lerp(_from == 0 ? -size / 2 : _from, GlassRefreshIndicator.holdAt, s);
        r = size / 2;
        k = 0;
        edge = 0;
        spin = _turn.value;
      case _Phase.done || _Phase.idle:
        // Rising back, it shrinks and the edge reaches down for it; they meet and it is gone.
        final b = _back.value;
        y = lerp(0, _goneFrom.y, Curves.easeIn.transform(b));
        r = lerp(4, _goneFrom.r, b);
        k = lerp(22, 0, smooth(0.3, 0.8, b));
        edge = lerp(8, 0, smooth(0.5, 1, b));
    }
    return LayoutBuilder(
      builder: (context, box) {
        final cx = box.maxWidth / 2;
        final body = Rect.fromCircle(center: Offset(cx, y), radius: math.max(0.5, r));
        final ink = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark ? Colors.white : const Color(0xFF171717);
        return GlassShape(
          body: body,
          // The edge it hangs from: a sliver of glass along the top, most of it above.
          blob: edge > 0.2 || k > 0
              ? GlassShapeBlob(
                  rect: Rect.fromCenter(center: Offset(cx, -12 + edge), width: lerp(30, 70, clamp01(edge / 9)), height: 24),
                  radius: 12,
                  softness: k,
                  neck: (x: 0, width: math.max(3, r * 0.8)),
                )
              : null,
          child: _phase == _Phase.running
              ? Stack(
                  children: [
                    Positioned.fromRect(
                      rect: body.deflate(11),
                      child: Opacity(
                        opacity: clamp01(_settle.value * 2),
                        child: CustomPaint(painter: _Turn(spin, ink)),
                      ),
                    ),
                  ],
                )
              : null,
        );
      },
    );
  }
}

/// Three quarters of a ring that turns: the drop is working.
class _Turn extends CustomPainter {
  _Turn(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Offset.zero & size, t * 2 * math.pi - math.pi / 2, math.pi * 1.5, false, paint);
  }

  @override
  bool shouldRepaint(_Turn old) => old.t != t || old.color != color;
}
