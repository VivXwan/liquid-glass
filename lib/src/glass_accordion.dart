import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'engine/outer_shadow.dart';
import 'glass_button.dart';
import 'glass_card.dart';
import 'glass_layer.dart';
import 'glass_optics.dart';
import 'glass_popup.dart' show GlassSurfaceGlass;
import 'glass_tempo.dart';

/// The two accordions (glass-accordion.tsx `variant`).
enum GlassAccordionVariant {
  /// Pills that each open into a card while the others make room.
  pills,

  /// A block of tiles that part to let one open, for questions and answers.
  tiles,
}

/// Which items of a [GlassAccordion] are open, by their [GlassAccordionItem.value]. Yours, to
/// open and close them from outside, or to show something beside the list that goes with the
/// open one; left out, the accordion keeps its own.
class GlassAccordionController extends ChangeNotifier {
  GlassAccordionController({List<String> value = const []}) : _value = List.of(value);

  List<String> _value;

  /// The open items' values.
  List<String> get value => List.unmodifiable(_value);
  set value(List<String> value) {
    if (listEquals(value, _value)) return;
    _value = List.of(value);
    notifyListeners();
  }

  bool isOpen(String value) => _value.contains(value);

  /// Closes every open item. Returns whether one was open.
  bool closeAll() {
    if (_value.isEmpty) return false;
    value = const [];
    return true;
  }
}

/// One item of a [GlassAccordionList]: its [trigger] (the label) and the [content] it opens.
/// [value] names it in the accordion's value.
@immutable
class GlassAccordionItem {
  const GlassAccordionItem({required this.value, required this.trigger, required this.content, this.enabled = true});
  final String value;
  final Widget trigger;
  final Widget content;
  final bool enabled;
}

/// The glass of everything that opens over the page (Dialog's pane, GlassPopup's surfaces):
/// card's saturation under a 60% tint, a 10.25 px frost that lets 11% of the sharp page through,
/// a bend close to the edge, and a 0.3 px line, black at 8% on light glass, white at 79% on dark.
const _surface = GlassOptics(
  borderColor: Color(0x14000000),
  borderWidth: GlassSurfaceGlass.lineWidth,
  frostMix: GlassSurfaceGlass.frostMix,
  frostEdge: GlassSurfaceGlass.frostEdge,
  saturation: GlassSurfaceGlass.saturation,
  bendDepth: GlassSurfaceGlass.bendDepth,
  bendCurve: GlassSurfaceGlass.bendCurve,
  dark: GlassDarkOptics(tintColor: Color(0xFF000000), borderColor: Color(0xC9FFFFFF)),
);

/// A slight shadow under a pill or a tile: 0 1px 2px black at 5%.
const List<ShadowLayer> _faint = [(y: 1, blur: 2, spread: 0, color: Color(0x0D000000))];

const _ring = Color(0xFF3291FF);
const _quickCurve = Cubic(0.23, 1, 0.32, 1);

/// The pills' motion (Chánh Đại's Apple Accordion): a pill becomes a card over 450 ms on
/// cubic-bezier(0.645, 0.045, 0.355, 1), width and height together; quick, 300 ms out and 250 back.
const _morph = Cubic(0.645, 0.045, 0.355, 1);

/// A list of glass pills that each open into a card, or a block of glass tiles that part to let
/// one open (glass-accordion.tsx). Put a [GlassAccordionList] somewhere in [child], and for pills
/// the up, down and close buttons where you like them ([GlassAccordionPrevious],
/// [GlassAccordionNext], [GlassAccordionClose]): they show only while a card is open.
///
/// ```dart
/// GlassAccordion(
///   child: Row(children: [
///     Column(children: [GlassAccordionPrevious(), GlassAccordionNext()]),
///     GlassAccordionList(items: [
///       GlassAccordionItem(value: 'ahimsa', trigger: Text('Ahimsa'), content: Text('Non-violence…')),
///     ]),
///   ]),
/// )
/// ```
///
/// A pill grows in width and height together into a card that holds its content, while the
/// others make room; its label leaves at once and the content arrives once the card has room.
/// Escape, the close button, or another pill hands the card back. Tiles lie against each other;
/// the open one steps 10 px away, its corners round, and its height springs open a little past
/// its size while the answer clears from a blur; pressing it again closes it.
///
/// One item is open at a time unless [multiple]; [collapsible] `false` keeps one open. Both wear
/// the glass of everything that opens over the page: put the accordion over something.
class GlassAccordion extends StatefulWidget {
  const GlassAccordion({
    super.key,
    required this.child,
    this.variant = GlassAccordionVariant.pills,
    this.controller,
    this.initialValue = const [],
    this.onChanged,
    this.multiple = false,
    this.collapsible = true,
    this.bounce = true,
    this.tempo,
    this.tint = GlassSurfaceGlass.tint,
    this.blur = GlassSurfaceGlass.blur,
    this.optics,
  });

  final Widget child;
  final GlassAccordionVariant variant;

  /// Yours, to read and set what is open. Left out, the accordion keeps its own, starting at
  /// [initialValue].
  final GlassAccordionController? controller;
  final List<String> initialValue;

  /// Told what is open whenever a press, a key or a button changes it.
  final ValueChanged<List<String>>? onChanged;

  /// Several items open at once.
  final bool multiple;

  /// `false`: the open item cannot be closed, only another opened.
  final bool collapsible;

  /// Tiles: the height goes a little past its size before it settles (default). `false`: it
  /// settles without a bounce.
  final bool bounce;

  /// [GlassTempo.quick]: a pill grows into its card in 300 ms and shrinks in 250; tiles part in
  /// 250 with a subtler bounce. Left out: the app's tempo ([GlassTempo.app]).
  final GlassTempo? tempo;

  /// The glass: how much tint covers the page (0–1, default 0.6) and how much it frosts it (px).
  final double tint, blur;

  /// Fine-tuning of the glass, merged over the accordion's own.
  final GlassOptics? optics;

  /// The pills' card: at most this wide (and never wider than the accordion less 80 px).
  static const cardWidth = 400.0;

  @override
  State<GlassAccordion> createState() => _GlassAccordionState();
}

class _GlassAccordionState extends State<GlassAccordion> {
  GlassAccordionController? _own;
  GlassAccordionController get _controller => widget.controller ?? (_own ??= GlassAccordionController(value: widget.initialValue));

  /// The items, in order, as the list last built them: the up and down buttons step through them.
  List<GlassAccordionItem> _entries = const [];
  final _area = FocusNode(debugLabel: 'GlassAccordion', canRequestFocus: false, skipTraversal: true);

  /// Each open pill's label: focus goes back to it when its card closes.
  final Map<String, FocusNode> _labels = {};

  /// A button of the accordion's own closed the card: focus goes back to the pill.
  bool _refocus = false;

  @override
  void dispose() {
    _own?.dispose();
    _area.dispose();
    super.dispose();
  }

  void _set(List<String> value) {
    if (listEquals(value, _controller.value)) return;
    _controller.value = value;
    widget.onChanged?.call(_controller.value);
  }

  void _press(GlassAccordionItem item) {
    if (!item.enabled) return;
    final open = _controller.value;
    if (open.contains(item.value)) {
      if (!widget.collapsible && open.length == 1) return;
      _set([for (final v in open) if (v != item.value) v]);
    } else {
      _set(widget.multiple ? [...open, item.value] : [item.value]);
    }
  }

  GlassAccordionItem? _next(int offset) {
    final open = _controller.value;
    var i = _entries.indexWhere((e) => open.contains(e.value));
    if (i == -1) return null;
    do {
      i += offset;
    } while (i >= 0 && i < _entries.length && !_entries[i].enabled);
    return i >= 0 && i < _entries.length ? _entries[i] : null;
  }

  void _step(int offset) {
    final to = _next(offset);
    if (to != null) _set([to.value]);
  }

  void _closeAll({bool refocus = false}) {
    if (_controller.value.isEmpty) return;
    _refocus = refocus;
    _set(const []);
  }

  void _report(List<GlassAccordionItem> items) {
    final was = _entries.map((e) => '${e.value}${e.enabled}').join('|');
    _entries = items;
    if (items.map((e) => '${e.value}${e.enabled}').join('|') != was) {
      // The buttons read them: tell them once this frame is built.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final quick = (widget.tempo ?? GlassTempo.app.value) == GlassTempo.quick;
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth.isFinite ? constraints.maxWidth - 80 : double.infinity;
        return _Scope(
          notifier: _controller,
          state: this,
          quick: quick,
          cap: math.max(0, math.min(GlassAccordion.cardWidth, room)),
          optics: _surface.merge(widget.optics),
          child: Focus(
            focusNode: _area,
            onKeyEvent: (node, event) {
              // Escape hands the open card back to its pill.
              if (widget.variant != GlassAccordionVariant.pills || event is KeyUpEvent || event.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
              if (_controller.value.isEmpty) return KeyEventResult.ignored;
              _closeAll(refocus: true);
              return KeyEventResult.handled;
            },
            child: widget.child,
          ),
        );
      },
    );
  }
}

class _Scope extends InheritedNotifier<GlassAccordionController> {
  const _Scope({required super.notifier, required this.state, required this.quick, required this.cap, required this.optics, required super.child});
  final _GlassAccordionState state;
  final bool quick;
  final double cap;
  final GlassOptics optics;

  GlassAccordion get accordion => state.widget;
  GlassAccordionController get controller => notifier!;

  static _Scope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_Scope>();
    assert(scope != null, 'A GlassAccordionList or its buttons must be inside a GlassAccordion.');
    return scope!;
  }

  @override
  bool updateShouldNotify(_Scope old) => true;
}

/// The items of a [GlassAccordion]: pills one under the other, each as wide as its own label,
/// 12 px apart; or, for tiles, a block as wide as the space it is given.
class GlassAccordionList extends StatefulWidget {
  const GlassAccordionList({super.key, required this.items, this.semanticLabel});
  final List<GlassAccordionItem> items;
  final String? semanticLabel;

  @override
  State<GlassAccordionList> createState() => _GlassAccordionListState();
}

class _GlassAccordionListState extends State<GlassAccordionList> {
  final Map<String, FocusNode> _triggers = {};

  @override
  void dispose() {
    for (final node in _triggers.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _trigger(String value) => _triggers.putIfAbsent(value, () => FocusNode(debugLabel: 'GlassAccordion trigger $value'));

  /// The arrows walk the labels that can take the focus.
  KeyEventResult _walk(int from, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final offset = key == LogicalKeyboardKey.arrowDown ? 1 : key == LogicalKeyboardKey.arrowUp ? -1 : 0;
    final items = widget.items;
    if (offset == 0 && key != LogicalKeyboardKey.home && key != LogicalKeyboardKey.end) return KeyEventResult.ignored;
    var i = key == LogicalKeyboardKey.home ? -1 : key == LogicalKeyboardKey.end ? items.length : from;
    final dir = offset != 0 ? offset : (key == LogicalKeyboardKey.home ? 1 : -1);
    for (var n = 0; n < items.length; n++) {
      i += dir;
      if (i < 0 || i >= items.length) break;
      final node = _triggers[items[i].value];
      if (items[i].enabled && node != null && node.canRequestFocus && node.context != null) {
        node.requestFocus();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final scope = _Scope.of(context);
    scope.state._report(widget.items);
    final open = scope.controller.value;
    final accordion = scope.accordion;
    final Widget list;
    if (accordion.variant == GlassAccordionVariant.pills) {
      list = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          for (final (i, item) in widget.items.indexed)
            _Pill(
              key: ValueKey(item.value),
              item: item,
              open: open.contains(item.value),
              scope: scope,
              label: _trigger(item.value),
              onKey: (event) => _walk(i, event),
            ),
        ],
      );
    } else {
      list = _Tiles(items: widget.items, open: open, scope: scope, trigger: _trigger, onKey: _walk);
    }
    return Semantics(container: true, label: widget.semanticLabel, explicitChildNodes: true, child: list);
  }
}

// ── What both accordions share ──

/// A value on its way somewhere on a CSS transition: `delay` seconds still, then `d` along `curve`.
class _Fade {
  _Fade(this.x) : from = x, to = x;
  double x, from, to;
  double t = 0, delay = 0, d = 0;
  Curve curve = Curves.easeOut;

  bool get moving => x != to;

  void go(double to, {required double delay, required double d, required Curve curve}) {
    from = x;
    this.to = to;
    t = 0;
    this.delay = delay;
    this.d = d;
    this.curve = curve;
  }

  void jump(double to) => x = from = this.to = to;

  bool step(double dt) {
    if (x == to) return false;
    t += dt;
    if (t < delay) return true;
    final p = d <= 0 ? 1.0 : (t - delay) / d;
    if (p >= 1) {
      x = to;
      return false;
    }
    x = from + (to - from) * curve.transform(p);
    return true;
  }
}

/// A stroked icon drawn in a 24 px box (Lucide's): lines through [points], and a circle of [ring].
class _Lines extends StatelessWidget {
  const _Lines(this.lines, {required this.size, required this.stroke, this.ring});
  final List<List<Offset>> lines;
  final double size, stroke;
  final double? ring;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _LinesPainter(lines, stroke, ring, IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717)),
      );
}

class _LinesPainter extends CustomPainter {
  _LinesPainter(this.lines, this.stroke, this.ring, this.color);
  final List<List<Offset>> lines;
  final double stroke;
  final double? ring;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (ring != null) canvas.drawCircle(const Offset(12, 12), ring!, paint);
    for (final line in lines) {
      canvas.drawPath(Path()..addPolygon(line, false), paint);
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) => old.color != color || old.stroke != stroke || !identical(old.lines, lines);
}

/// The keyboard's focus ring: 2 px of #3291FF, [inset] px inside the box (negative: outside).
class _Ring extends CustomPainter {
  _Ring(this.radius, this.inset);
  final BorderRadius radius;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(inset + 1);
    canvas.drawRRect(
      radius.toRRect(rect).deflate(0),
      Paint()
        ..color = _ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.radius != radius || old.inset != inset;
}

bool get _keyboard => FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

// ── The pills ──

/// One side of a pill on its way from one size to another (glass-accordion.tsx `Tween`).
class _Side {
  double from = 0, to = 0, x = 0, t = 0, d = 0, k = 1;

  /// Heads for a new size from where it is. Turned back before it arrived, the way back takes as
  /// much less time as the way it had come was short of the whole: what a CSS transition does
  /// when it is reversed, so a pill pressed again half way does not crawl back.
  void head(double from, double to, double open, double close) {
    final back = t < d && (to - this.from).abs() < 0.5;
    final come = d > 0 ? _morph.transform(math.min(1, t / d)) : 1.0;
    k = back ? (come * k + (1 - k)).clamp(0.0, 1.0) : 1;
    this.from = x = from;
    this.to = to;
    t = 0;
    d = (to >= from ? open : close) * k;
  }

  bool walk(double dt) {
    t += dt;
    if (t >= d) {
      x = to;
      return false;
    }
    x = from + (to - from) * _morph.transform(t / d);
    return true;
  }
}

class _Pill extends StatefulWidget {
  const _Pill({super.key, required this.item, required this.open, required this.scope, required this.label, required this.onKey});
  final GlassAccordionItem item;
  final bool open;
  final _Scope scope;
  final FocusNode label;
  final KeyEventResult Function(KeyEvent) onKey;

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  final _box = GlobalKey();
  final _card = FocusNode(debugLabel: 'GlassAccordion card', skipTraversal: true);
  final _w = _Side(), _h = _Side();
  bool _moving = false;

  /// The label (1 seen, 0 gone) and the content (1 arrived).
  late final _label = _Fade(widget.open ? 0 : 1);
  late final _content = _Fade(widget.open ? 1 : 0);

  /// How long the label stays to be seen once its card opens, and the card once it closes (s).
  late final _labelShown = _Fade(widget.open ? 0 : 1);
  late final _cardShown = _Fade(widget.open ? 1 : 0);
  bool _labelRing = false, _cardRing = false;

  @override
  void initState() {
    super.initState();
    widget.scope.state._labels[widget.item.value] = widget.label;
    widget.label.addListener(_rings);
    _card.addListener(_rings);
  }

  void _rings() {
    final label = widget.label.hasPrimaryFocus && _keyboard, card = _card.hasPrimaryFocus && _keyboard;
    if (label != _labelRing || card != _cardRing) {
      setState(() {
        _labelRing = label;
        _cardRing = card;
      });
    }
  }

  @override
  void didUpdateWidget(_Pill old) {
    super.didUpdateWidget(old);
    if (old.label != widget.label) {
      old.label.removeListener(_rings);
      widget.label.addListener(_rings);
    }
    widget.scope.state._labels[widget.item.value] = widget.label;
    if (old.open != widget.open) _turn(widget.open);
  }

  void _turn(bool open) {
    final quick = widget.scope.quick;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final box = _box.currentContext?.findRenderObject() as _RenderPillBox?;
    if (box != null && box.hasSize && !still) {
      final was = open ? box.labelSize : box.cardSize;
      final arriving = open ? box.cardSize : box.labelSize;
      final from = _moving ? Size(_w.x, _h.x) : (was ?? box.size);
      if (arriving != null) {
        final (o, c) = quick ? (0.3, 0.25) : (0.45, 0.45);
        _w.head(from.width, arriving.width, o, c);
        _h.head(from.height, arriving.height, o, c);
        _moving = true;
      }
    } else {
      _moving = false;
    }
    final ease = quick ? _quickCurve : Curves.easeOut;
    if (open) {
      _label.go(0, delay: 0, d: 0.15, curve: ease);
      _labelShown.go(0, delay: 0.15, d: 0, curve: Curves.linear);
      // The live site shows the content at once as the card begins to grow (its arrival
      // transition, from `starting-style`, does not play there); it leaves in 150 ms.
      _content.jump(1);
      _cardShown.jump(1);
    } else {
      _label.go(1, delay: quick ? 0.15 : 0.2, d: quick ? 0.15 : 0.3, curve: ease);
      _labelShown.jump(1);
      _content.go(0, delay: 0, d: quick ? 0.12 : 0.15, curve: ease);
      _cardShown.go(0, delay: quick ? 0.25 : 0.45, d: 0, curve: Curves.linear);
    }
    if (still) {
      for (final f in [_label, _labelShown, _content, _cardShown]) {
        f.jump(f.to);
      }
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    // A pill that opens is lit softly as it grows.
    if (open && !still) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        final c = _box.currentContext;
        if (c != null) GlassLayer.light(c);
      });
    }
    // Focus follows the card: into the one a pill has just opened from its label, and back to
    // the pill when its card closes and no other opens.
    final state = widget.scope.state;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final focus = FocusManager.instance.primaryFocus;
      final onLabel = state._labels.values.contains(focus);
      if (open && onLabel) {
        _card.requestFocus();
      } else if (!open && widget.scope.controller.value.isEmpty && (state._refocus || (state._area.hasFocus && !onLabel))) {
        state._refocus = false;
        widget.label.requestFocus();
      }
    });
  }

  void _tick(Duration elapsed) {
    final dt = math.min(0.064, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    var moving = false;
    if (_moving) {
      final wide = _w.walk(dt), tall = _h.walk(dt);
      _moving = wide || tall;
      moving = _moving;
    }
    for (final f in [_label, _labelShown, _content, _cardShown]) {
      if (f.step(dt)) moving = true;
    }
    setState(() {});
    if (!moving) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    widget.label.removeListener(_rings);
    _card.dispose();
    if (widget.scope.state._labels[widget.item.value] == widget.label) widget.scope.state._labels.remove(widget.item.value);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final item = widget.item;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    const radius = BorderRadius.all(Radius.circular(28));
    final labelGone = _labelShown.x == 0;
    final cardGone = _cardShown.x == 0;
    final c = _content.x;

    final label = ExcludeFocus(
      excluding: labelGone,
      child: Visibility(
        visible: !labelGone,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: Semantics(
          button: true,
          expanded: widget.open,
          enabled: item.enabled,
          child: Focus(
            focusNode: widget.label,
            canRequestFocus: item.enabled,
            onKeyEvent: (node, event) {
              final key = event.logicalKey;
              if (event is KeyDownEvent && (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.numpadEnter)) {
                scope.state._press(item);
                return KeyEventResult.handled;
              }
              return widget.onKey(event);
            },
            child: MouseRegion(
              cursor: item.enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: item.enabled ? () => scope.state._press(item) : null,
                child: CustomPaint(
                  foregroundPainter: _labelRing ? _Ring(radius, 0) : null,
                  child: Opacity(
                    opacity: (item.enabled ? 1.0 : 0.4) * _label.x,
                    child: Transform.scale(
                      scale: 0.9 + 0.1 * _label.x,
                      alignment: rtl ? Alignment.centerRight : Alignment.centerLeft,
                      child: SizedBox(
                        height: 56,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 14, end: 32),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 12,
                            children: [
                              const _Lines(_plus, size: 28, stroke: 1.5, ring: 10),
                              DefaultTextStyle.merge(
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, height: 1.5, leadingDistribution: TextLeadingDistribution.even),
                                maxLines: 1,
                                softWrap: false,
                                child: item.trigger,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final card = ExcludeFocus(
      excluding: cardGone,
      child: Visibility(
        visible: !cardGone,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: Focus(
          focusNode: _card,
          canRequestFocus: widget.open,
          child: CustomPaint(
            foregroundPainter: _cardRing ? _Ring(radius, 0) : null,
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Opacity(
                opacity: c,
                child: Transform.translate(
                  offset: Offset(0, 16 * (1 - c)),
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(fontSize: 16, height: 1.5, leadingDistribution: TextLeadingDistribution.even),
                    child: item.content,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return GlassCard(
      tint: scope.accordion.tint,
      blur: scope.accordion.blur,
      optics: scope.optics,
      borderRadius: radius,
      shadows: _faint,
      child: _PillBox(
        key: _box,
        open: widget.open,
        size: _moving ? Size(_w.x, _h.x) : null,
        cap: scope.cap,
        children: [label, card],
      ),
    );
  }
}

const _plus = [
  [Offset(8, 12), Offset(16, 12)],
  [Offset(12, 8), Offset(12, 16)],
];

/// A pill's two faces, its label and its card, both from its top-start corner, cut to its
/// shape. At rest it is as large as what it shows; on its way, as large as [size].
class _PillBox extends MultiChildRenderObjectWidget {
  const _PillBox({super.key, required this.open, required this.size, required this.cap, required super.children});
  final bool open;
  final Size? size;
  final double cap;

  @override
  _RenderPillBox createRenderObject(BuildContext context) => _RenderPillBox(open, size, cap, Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, _RenderPillBox r) => r
    ..open = open
    ..forced = size
    ..cap = cap
    ..direction = Directionality.of(context);
}

class _PillData extends ContainerBoxParentData<RenderBox> {}

class _RenderPillBox extends RenderBox with ContainerRenderObjectMixin<RenderBox, _PillData>, RenderBoxContainerDefaultsMixin<RenderBox, _PillData> {
  _RenderPillBox(this._open, this._forced, this._cap, this._direction);

  bool _open;
  set open(bool v) {
    if (v == _open) return;
    _open = v;
    markNeedsLayout();
  }

  Size? _forced;
  set forced(Size? v) {
    if (v == _forced) return;
    _forced = v;
    markNeedsLayout();
  }

  double _cap;
  set cap(double v) {
    if (v == _cap) return;
    _cap = v;
    markNeedsLayout();
  }

  TextDirection _direction;
  set direction(TextDirection v) {
    if (v == _direction) return;
    _direction = v;
    markNeedsLayout();
  }

  Size? labelSize, cardSize;
  final _clip = LayerHandle<ClipRRectLayer>();

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! _PillData) child.parentData = _PillData();
  }

  @override
  void performLayout() {
    final label = firstChild!, card = childAfter(label)!;
    label.layout(const BoxConstraints(), parentUsesSize: true);
    card.layout(BoxConstraints(maxWidth: _cap), parentUsesSize: true);
    labelSize = label.size;
    cardSize = card.size;
    size = constraints.constrain(_forced ?? (_open ? card.size : label.size));
    final rtl = _direction == TextDirection.rtl;
    (label.parentData! as _PillData).offset = Offset(rtl ? size.width - label.size.width : 0, 0);
    (card.parentData! as _PillData).offset = Offset(rtl ? size.width - card.size.width : 0, 0);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _clip.layer = context.pushClipRRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(28)),
      defaultPaint,
      oldLayer: _clip.layer,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (!(Offset.zero & size).contains(position)) return false;
    final label = firstChild!, card = childAfter(label)!;
    final child = _open ? card : label;
    final data = child.parentData! as _PillData;
    return result.addWithPaintOffset(offset: data.offset, position: position, hitTest: (r, p) => child.hitTest(r, position: p));
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}

// ── The controls ──

/// An up, down or close button: a 36 px glass disc, there only while a card is open. It fades
/// and grows in from 90% (250 ms) and out in 150.
class _Control extends StatelessWidget {
  const _Control({required this.icon, required this.label, required this.onPressed, this.child});
  final List<List<Offset>> icon;
  final String label;
  final VoidCallback? Function(_Scope) onPressed;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scope = _Scope.of(context);
    final shown = scope.controller.value.isNotEmpty;
    final press = onPressed(scope);
    return IgnorePointer(
      ignoring: !shown,
      child: ExcludeFocus(
        excluding: !shown,
        child: ExcludeSemantics(
          excluding: !shown,
          child: AnimatedOpacity(
            opacity: shown ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            child: AnimatedScale(
              scale: shown ? 1 : 0.9,
              duration: Duration(milliseconds: shown ? 250 : 150),
              curve: Curves.easeOut,
              child: GlassButton(
                width: 36,
                height: 36,
                padding: 0,
                pull: false,
                semanticLabel: label,
                onPressed: press,
                child: IconTheme.merge(data: const IconThemeData(size: 20), child: child ?? _Lines(icon, size: 20, stroke: 2.5)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the item above the open one, without closing the card. Dimmed when there is none.
class GlassAccordionPrevious extends StatelessWidget {
  const GlassAccordionPrevious({super.key, this.child, this.semanticLabel = 'Previous', this.onPressed});
  final Widget? child;
  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _Control(
        icon: const [
          [Offset(18, 15), Offset(12, 9), Offset(6, 15)],
        ],
        label: semanticLabel,
        onPressed: (scope) => scope.state._next(-1) == null
            ? null
            : () {
                scope.state._step(-1);
                onPressed?.call();
              },
        child: child,
      );
}

/// Opens the item below the open one, without closing the card. Dimmed when there is none.
class GlassAccordionNext extends StatelessWidget {
  const GlassAccordionNext({super.key, this.child, this.semanticLabel = 'Next', this.onPressed});
  final Widget? child;
  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _Control(
        icon: const [
          [Offset(6, 9), Offset(12, 15), Offset(18, 9)],
        ],
        label: semanticLabel,
        onPressed: (scope) => scope.state._next(1) == null
            ? null
            : () {
                scope.state._step(1);
                onPressed?.call();
              },
        child: child,
      );
}

/// Closes the open card; the focus goes back to its pill.
class GlassAccordionClose extends StatelessWidget {
  const GlassAccordionClose({super.key, this.child, this.semanticLabel = 'Close', this.onPressed});
  final Widget? child;
  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _Control(
        icon: const [
          [Offset(18, 6), Offset(6, 18)],
          [Offset(6, 6), Offset(18, 18)],
        ],
        label: semanticLabel,
        onPressed: (scope) => () {
          scope.state._closeAll(refocus: true);
          onPressed?.call();
        },
        child: child,
      );
}

// ── The tiles ──

/// The tiles' spring (Skiper UI's "Bouncy accordion"): stiffness 300, damping 20 on a mass of 1;
/// it goes 11% past its size about 240 ms in and has settled by 650 ms. Flat: critically damped
/// (35). Quick: 545 and 35, flat 47.
class _Spring {
  _Spring(this.x) : to = x;
  double x, v = 0, to;

  bool get resting => x == to && v == 0;

  /// One step, in slices of a quarter of a millisecond at most (coarser ones lose some bounce).
  bool step(double k, double c, double dt) {
    if (resting) return false;
    final slices = math.max(1, (dt / 0.00025).ceil());
    final h = dt / slices;
    for (var i = 0; i < slices; i++) {
      v += (-k * (x - to) - c * v) * h;
      x += v * h;
    }
    if ((x - to).abs() < 0.05 && v.abs() < 0.5) {
      x = to;
      v = 0;
      return false;
    }
    return true;
  }

  void jump() {
    x = to;
    v = 0;
  }
}

/// How far the open tile steps away from its neighbours, and how round a tile's free corners are.
const double _gap = 10;
const double _corner = 18;

class _Tile {
  _Tile({required bool open, required double top, required double bottom, required double marginTop, required double marginBottom})
      : open = open,
        settled = open,
        top = _Spring(top),
        bottom = _Spring(bottom),
        marginTop = _Spring(marginTop),
        marginBottom = _Spring(marginBottom);

  /// The panel's height: under 0 it is the space the tile gives up below.
  final height = _Spring(0);

  /// Open and settled: the panel is its content's own height.
  bool settled;
  bool open;
  final _Spring top, bottom, marginTop, marginBottom;

  /// The panel content's own height, as last laid out.
  double natural = 0;

  /// The panel stays to be seen this long after it closes (s): 0.7 covers the bounce, 0.4 quick.
  double hide = 0;

  List<_Spring> get springs => [height, top, bottom, marginTop, marginBottom];
}

class _Tiles extends StatefulWidget {
  const _Tiles({required this.items, required this.open, required this.scope, required this.trigger, required this.onKey});
  final List<GlassAccordionItem> items;
  final List<String> open;
  final _Scope scope;
  final FocusNode Function(String) trigger;
  final KeyEventResult Function(int, KeyEvent) onKey;

  @override
  State<_Tiles> createState() => _TilesState();
}

class _TilesState extends State<_Tiles> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  final Map<String, _Tile> _tiles = {};
  String _aimed = '';

  ({double k, double c}) get _feel {
    final a = widget.scope.accordion;
    return widget.scope.quick ? (k: 545, c: a.bounce ? 35 : 47) : (k: 300, c: a.bounce ? 20 : 35);
  }

  /// Aims every tile at its rest for what is open now. A tile met for the first time is where it
  /// rests: nothing plays as the page loads.
  void _aim() {
    final items = widget.items;
    final open = [for (final item in items) widget.open.contains(item.value)];
    final key = [for (final (i, item) in items.indexed) '${item.value}:${open[i]}'].join('|');
    if (key == _aimed) return;
    final first = _aimed.isEmpty;
    _aimed = key;
    final still = first || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    var moving = false;
    for (final (i, item) in items.indexed) {
      final above = i > 0 && open[i - 1];
      final below = i < items.length - 1 && open[i + 1];
      final marginTop = open[i] ? _gap : (i == 0 || above ? 0.0 : -1.0);
      final marginBottom = open[i] ? _gap : 0.0;
      final top = open[i] || i == 0 || above ? _corner : 0.0;
      final bottom = open[i] || i == items.length - 1 || below ? _corner : 0.0;
      var tile = _tiles[item.value];
      if (tile == null) {
        _tiles[item.value] = _Tile(open: open[i], top: top, bottom: bottom, marginTop: marginTop, marginBottom: marginBottom);
        continue;
      }
      // A tile that opens is lit softly as it parts from the others.
      if (open[i] && !tile.open && !still) {
        final value = item.value;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          final c = _glass[value]?.currentContext;
          if (c != null) GlassLayer.light(c);
        });
      }
      tile.open = open[i];
      tile.marginTop.to = marginTop;
      tile.marginBottom.to = marginBottom;
      tile.top.to = top;
      tile.bottom.to = bottom;
      if (open[i]) {
        tile.hide = widget.scope.quick ? 0.4 : 0.7;
        if (!tile.settled) tile.height.to = tile.natural;
      } else {
        // A tile at rest comes down from the height it has; one caught half way turns where it is.
        if (tile.settled) {
          tile.height
            ..x = tile.natural
            ..v = 0;
          tile.settled = false;
        }
        tile.height.to = 0;
      }
      if (still) {
        for (final s in tile.springs) {
          s.jump();
        }
        if (open[i]) tile.settled = true;
      }
      if (tile.springs.any((s) => !s.resting) || (!open[i] && tile.hide > 0)) moving = true;
    }
    _tiles.removeWhere((value, _) => !items.any((item) => item.value == value));
    if (moving && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = math.min(0.064, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    final (:k, :c) = _feel;
    var moving = false;
    for (final tile in _tiles.values) {
      final height = tile.height.step(k, c, dt);
      final edges = [tile.marginTop, tile.marginBottom, tile.top, tile.bottom].map((s) => s.step(k, c, dt)).fold(false, (a, b) => a || b);
      // Open and at rest: the content keeps its own height from here (it may wrap, or grow).
      if (!height && tile.height.to > 0 && !tile.settled && tile.open) tile.settled = true;
      if (!tile.open && tile.hide > 0) {
        tile.hide = math.max(0, tile.hide - dt);
        if (tile.hide > 0) moving = true;
      }
      moving = moving || height || edges;
    }
    setState(() {});
    if (!moving) _ticker.stop();
  }

  final Map<String, GlobalKey> _glass = {};

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _aim();
    final scope = widget.scope;
    final items = widget.items;
    final tiles = [for (final item in items) _tiles[item.value]!];
    return _TileColumn(
      margins: [for (final t in tiles) (t.marginTop.x, t.marginBottom.x)],
      children: [
        for (final (i, item) in items.indexed)
          _TileView(
            key: ValueKey(item.value),
            glassKey: _glass.putIfAbsent(item.value, GlobalKey.new),
            item: item,
            tile: tiles[i],
            scope: scope,
            focus: widget.trigger(item.value),
            onKey: (event) => widget.onKey(i, event),
          ),
      ],
    );
  }
}

class _TileView extends StatefulWidget {
  const _TileView({super.key, required this.glassKey, required this.item, required this.tile, required this.scope, required this.focus, required this.onKey});
  final GlobalKey glassKey;
  final GlassAccordionItem item;
  final _Tile tile;
  final _Scope scope;
  final FocusNode focus;
  final KeyEventResult Function(KeyEvent) onKey;

  @override
  State<_TileView> createState() => _TileViewState();
}

class _TileViewState extends State<_TileView> {
  bool _hover = false, _ring = false;

  @override
  void initState() {
    super.initState();
    widget.focus.addListener(_rings);
  }

  @override
  void didUpdateWidget(_TileView old) {
    super.didUpdateWidget(old);
    if (old.focus != widget.focus) {
      old.focus.removeListener(_rings);
      widget.focus.addListener(_rings);
    }
  }

  @override
  void dispose() {
    widget.focus.removeListener(_rings);
    super.dispose();
  }

  void _rings() {
    final ring = widget.focus.hasPrimaryFocus && _keyboard;
    if (ring != _ring) setState(() => _ring = ring);
  }

  @override
  Widget build(BuildContext context) {
    final tile = widget.tile;
    final item = widget.item;
    final scope = widget.scope;
    final open = tile.open;
    final shown = open || tile.hide > 0 || !tile.height.resting || tile.height.x != 0;
    final radius = BorderRadius.vertical(top: Radius.circular(math.max(0, tile.top.x)), bottom: Radius.circular(math.max(0, tile.bottom.x)));
    const ease = Duration(milliseconds: 300);
    const answerCurve = Cubic(0.22, 1, 0.36, 1);

    final trigger = Semantics(
      button: true,
      expanded: open,
      enabled: item.enabled,
      child: Focus(
        focusNode: widget.focus,
        canRequestFocus: item.enabled,
        onKeyEvent: (node, event) {
          final key = event.logicalKey;
          if (event is KeyDownEvent && (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.numpadEnter)) {
            scope.state._press(item);
            return KeyEventResult.handled;
          }
          return widget.onKey(event);
        },
        child: MouseRegion(
          cursor: item.enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: item.enabled ? () => scope.state._press(item) : null,
            child: CustomPaint(
              foregroundPainter: _ring ? _Ring(const BorderRadius.all(Radius.circular(10)), -4) : null,
              child: Opacity(
                opacity: item.enabled ? 1 : 0.4,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 16,
                    children: [
                      Expanded(
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1.5,
                            leadingDistribution: TextLeadingDistribution.even,
                            decoration: _hover && item.enabled ? TextDecoration.underline : TextDecoration.none,
                          ),
                          child: item.trigger,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Opacity(
                          opacity: 0.6,
                          child: AnimatedRotation(
                            turns: open ? 0.5 : 0,
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.ease,
                            child: const _Lines(
                              [
                                [Offset(6, 9), Offset(12, 15), Offset(18, 9)],
                              ],
                              size: 16,
                              stroke: 2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final panel = ExcludeFocus(
      excluding: !open,
      child: ExcludeSemantics(
        excluding: !open,
        child: Visibility(
          visible: shown,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            // The answer clears as it comes: 0.3 s, from a 2 px blur and nothing to sharp.
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: open ? 1 : 0),
              duration: ease,
              curve: answerCurve,
              builder: (context, x, child) {
                final blur = 2 * (1 - x);
                return Opacity(
                  opacity: x.clamp(0.0, 1.0),
                  child: blur > 0.01 ? ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: child) : child,
                );
              },
              child: Builder(
                builder: (context) {
                  final ink = DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717);
                  return DefaultTextStyle.merge(
                    style: TextStyle(fontSize: 16, height: 1.625, leadingDistribution: TextLeadingDistribution.even, color: ink.withValues(alpha: ink.a * 0.7)),
                    child: item.content,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    return GlassCard(
      key: widget.glassKey,
      tint: scope.accordion.tint,
      blur: scope.accordion.blur,
      optics: scope.optics,
      borderRadius: radius,
      shadows: _faint,
      // 24 px in, and the 1 px line around it.
      padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 1),
      child: _TileBody(
        panel: tile.settled ? null : tile.height.x,
        onNatural: (h) => tile.natural = h,
        children: [trigger, panel],
      ),
    );
  }
}

/// A tile's trigger and, under it, its panel cut to [panel] px (null: the content's own height).
/// Under 0 the tile's own end comes up by as much. Tells [onNatural] the content's own height.
class _TileBody extends MultiChildRenderObjectWidget {
  const _TileBody({required this.panel, required this.onNatural, required super.children});
  final double? panel;
  final ValueChanged<double> onNatural;

  @override
  _RenderTileBody createRenderObject(BuildContext context) => _RenderTileBody(panel, onNatural);

  @override
  void updateRenderObject(BuildContext context, _RenderTileBody r) => r
    ..panel = panel
    ..onNatural = onNatural;
}

class _TileData extends ContainerBoxParentData<RenderBox> {}

class _RenderTileBody extends RenderBox with ContainerRenderObjectMixin<RenderBox, _TileData>, RenderBoxContainerDefaultsMixin<RenderBox, _TileData> {
  _RenderTileBody(this._panel, this.onNatural);

  double? _panel;
  set panel(double? v) {
    if (v == _panel) return;
    _panel = v;
    markNeedsLayout();
  }

  ValueChanged<double> onNatural;
  final _clip = LayerHandle<ClipRectLayer>();
  double _cut = 0, _head = 0;

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! _TileData) child.parentData = _TileData();
  }

  @override
  void performLayout() {
    final trigger = firstChild!, panel = childAfter(trigger)!;
    final width = constraints.maxWidth;
    trigger.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    panel.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    onNatural(panel.size.height);
    _head = trigger.size.height;
    final h = _panel ?? panel.size.height;
    _cut = math.max(0, h);
    (panel.parentData! as _TileData).offset = Offset(0, _head);
    size = constraints.constrain(Size(width, math.max(0, _head + h)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final trigger = firstChild!, panel = childAfter(trigger)!;
    context.paintChild(trigger, offset);
    if (_cut <= 0) {
      _clip.layer = null;
      return;
    }
    _clip.layer = context.pushClipRect(needsCompositing, offset, Rect.fromLTWH(0, _head, size.width, _cut), (context, offset) => context.paintChild(panel, offset + Offset(0, _head)), oldLayer: _clip.layer);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final trigger = firstChild!, panel = childAfter(trigger)!;
    if (position.dy >= _head && position.dy < _head + _cut) {
      if (result.addWithPaintOffset(offset: Offset(0, _head), position: position, hitTest: (r, p) => panel.hitTest(r, position: p))) return true;
    }
    return trigger.hitTest(result, position: position);
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}

/// The tiles, one under the other, each with the space its springs give it above and below
/// (−1 between two closed tiles: they overlap so their lines do not double).
class _TileColumn extends MultiChildRenderObjectWidget {
  const _TileColumn({required this.margins, required super.children});
  final List<(double, double)> margins;

  @override
  _RenderTileColumn createRenderObject(BuildContext context) => _RenderTileColumn(margins);

  @override
  void updateRenderObject(BuildContext context, _RenderTileColumn r) => r.margins = margins;
}

class _RenderTileColumn extends RenderBox with ContainerRenderObjectMixin<RenderBox, _TileData>, RenderBoxContainerDefaultsMixin<RenderBox, _TileData> {
  _RenderTileColumn(this._margins);

  List<(double, double)> _margins;
  set margins(List<(double, double)> v) {
    if (listEquals(v, _margins)) return;
    _margins = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! _TileData) child.parentData = _TileData();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 448.0;
    var y = 0.0;
    var i = 0;
    var child = firstChild;
    while (child != null) {
      final (top, bottom) = i < _margins.length ? _margins[i] : (0.0, 0.0);
      y += top;
      child.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      (child.parentData! as _TileData).offset = Offset(0, y);
      y += child.size.height + bottom;
      child = childAfter(child);
      i++;
    }
    size = constraints.constrain(Size(width, math.max(0, y)));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}
