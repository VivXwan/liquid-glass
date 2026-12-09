import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'engine/constants.dart';
import 'engine/spring.dart';
import 'glass_layer.dart';
import 'glass_optics.dart';
import 'glass_scope.dart';
import 'glass_tempo.dart';
import 'glass_painted.dart';

/// One result of a [GlassSearchLayer].
class GlassSearchItem {
  const GlassSearchItem({required this.value, required this.label, this.description, this.icon, this.keywords = const [], this.enabled = true});

  /// Names the result inside its layer.
  final String value;

  /// What is shown, and what typing is matched against.
  final String label;

  /// A second, quieter line under the label.
  final String? description;

  /// Left out: its layer's icon.
  final Widget? icon;

  /// More words typing matches.
  final List<String> keywords;
  final bool enabled;
}

/// A place a [GlassSearch] looks in: apps, files, people.
class GlassSearchLayer {
  const GlassSearchLayer({required this.value, required this.label, required this.icon, this.items = const [], this.search});
  final String value;

  /// Names the layer: its droplet's and its chip's name, and the chip's text.
  final String label;
  final Widget icon;

  /// Results known up front: typing ranks them.
  final List<GlassSearchItem> items;

  /// Results that take a while: called with what was typed; what it completes with joins the
  /// list when it comes (ranked, not filtered again). An answer to an older query is dropped.
  final Future<List<GlassSearchItem>> Function(String query)? search;
}

/// GlassSearch's measures and timing (glass-search.tsx `SEARCH`, `SEARCH_QUICK`).
abstract final class GlassSearchMotion {
  static const height = 48.0;
  static const droplets = 4;
  static const gap = 8.0;
  static const bodyMin = 120.0;
  static const opening = (mass: 7.0, stiffness: 586.0, damping: 132.0);
  static const closing = (mass: 4.0, stiffness: 307.0, damping: 132.0);
  static const quickOpening = (mass: 1.0, stiffness: 545.0, damping: 47.0);
  static const quickClosing = (mass: 1.0, stiffness: 841.0, damping: 58.0);
  static const melt = Duration(milliseconds: 91);
  static const row = Duration(milliseconds: 500);
  static const rowBack = Duration(milliseconds: 248);
  static const quickRow = Duration(milliseconds: 250);
  static const quickRowBack = Duration(milliseconds: 200);
  static const iconFrom = 0.7, iconTo = 0.99, iconScale = 0.4, iconBlur = 7.0;

  /// With [GlassSearch.arrive]: the field comes in over this long, from this much larger, out
  /// of a blur this deep, on this curve (glass-search.tsx ARRIVE_CSS).
  static const arrive = Duration(milliseconds: 149);
  static const arriveScale = 1.1, arriveBlur = 4.0;
  static const arriveCurve = Cubic(0.2, 0.9, 0.3, 1.12);

  /// A placeholder too long for the field flows through it at this speed (px a second), its two
  /// copies this far apart, fading out over this much at both ends of its room.
  static const flowSpeed = 44.0, flowGap = 40.0, flowFade = 14.0;
}

/// The field's own glass (glass-search.tsx OPTICS): Button's glass with a frosted face taking a
/// quarter of the light, a dark hairline on its edge, vivid colour, and Card's shadow.
const _optics = GlassOptics(
  outlineColor: Color(0x21000000),
  outlineWidth: 0.85,
  inner: 0.25,
  reflection: 0.25,
  caustic: 0.25,
  rim: 0.75,
  mirror: 0.25,
  saturation: 2,
  shadow: 1.74,
  shadowSoftness: 4.17,
  shadowOffset: 1.82,
  shadowFlush: true,
);

typedef _Row = ({String key, GlassSearchItem item, GlassSearchLayer layer, int score});

/// A search field that looks in several [layers] at once and opens into its results, one body
/// of liquid glass throughout (glass-search.tsx).
///
/// Left empty a while ([layersAfter]) under the focus or the pointer, its layers bud off its end
/// as droplets (up to four, as many as leave room to type); a press on one looks in that layer
/// alone. Typing melts them back in, ranks every layer's results (the start of the label first,
/// then the start of a word, anywhere, a keyword) and the field grows down into the list on a
/// spring, the layers that answered lined up as chips above it. The best match completes the
/// text (Tab or → takes it); arrows move through the results, Enter runs one ([onAction]: the
/// field empties once it has completed), Escape empties the field, Backspace in an empty field
/// lets a chosen layer go.
class GlassSearch extends StatefulWidget {
  const GlassSearch({
    super.key,
    required this.layers,
    required this.label,
    this.placeholder,
    this.onAction,
    this.onQueryChange,
    this.defaultLayer,
    this.onLayerChange,
    this.layersAfter = const Duration(seconds: 2),
    this.empty = 'No results',
    this.limit = 50,
    this.width = 320,
    this.tint = 0.74,
    this.blur = 3.5,
    this.optics,
    this.tempo,
    this.focusNode,
    this.arrive = false,
  });

  final List<GlassSearchLayer> layers;

  /// The field's name, for a screen reader.
  final String label;
  final String? placeholder;
  final FutureOr<void> Function(GlassSearchItem item, GlassSearchLayer layer)? onAction;
  final ValueChanged<String>? onQueryChange;

  /// The layer the field looks in alone at first (its `value`). Left out: every layer.
  final String? defaultLayer;
  final ValueChanged<String?>? onLayerChange;
  final Duration layersAfter;

  /// Shown when nothing matches.
  final String empty;

  /// The most results listed at once.
  final int limit;
  final double width;
  final double tint, blur;
  final GlassOptics? optics;
  final GlassTempo? tempo;
  final FocusNode? focusNode;

  /// Play the field's arrival as it is built: out of a blur, a little large, in 149 ms (only a
  /// fade under reduced motion). For a field that is summoned, in a dialog or on a shortcut.
  final bool arrive;

  @override
  State<GlassSearch> createState() => _GlassSearchState();
}

class _GlassSearchState extends State<GlassSearch> with SingleTickerProviderStateMixin {
  static const _h = GlassSearchMotion.height;

  final _text = TextEditingController();
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  final _glassKey = GlobalKey(debugLabel: 'GlassSearch glass');
  final _scroll = ScrollController();
  late final Ticker _ticker = createTicker(_tick);
  final _tall = Spring(_h);
  Duration _last = Duration.zero;

  String? _layer;
  final _remote = <String, List<GlassSearchItem>>{};
  int _waiting = 0;
  int _ask = 0;
  bool _focused = false, _hovered = false, _rested = false, _melting = false, _wasApart = false;
  Timer? _rest, _meltTimer;
  double _bodyHeight = 0;
  int _hi = 0;
  bool _pending = false;
  ({List<_Row> rows, List<GlassSearchLayer> chips, bool root})? _kept;

  String get _query => _text.text;
  GlassSearchLayer? get _chosen => widget.layers.where((l) => l.value == _layer).firstOrNull;
  bool get _active => _query.isNotEmpty || _chosen != null;

  @override
  void initState() {
    super.initState();
    _layer = widget.defaultLayer;
    _text.addListener(_typed);
    _focus.addListener(_focusChanged);
  }

  @override
  void didUpdateWidget(GlassSearch old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _ownFocus)?.removeListener(_focusChanged);
      _focus.addListener(_focusChanged);
    }
  }

  @override
  void dispose() {
    _rest?.cancel();
    _meltTimer?.cancel();
    _ticker.dispose();
    _focus.removeListener(_focusChanged);
    _ownFocus?.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _focusChanged() {
    if (_focused != _focus.hasFocus) setState(() => _focused = _focus.hasFocus);
  }

  String _lastQuery = '';
  void _typed() {
    if (_query == _lastQuery) return;
    _lastQuery = _query;
    widget.onQueryChange?.call(_query);
    _hi = 0;
    _askLayers();
    setState(() {});
  }

  void _pick(String? layer) {
    setState(() {
      _layer = layer;
      _hi = 0;
    });
    widget.onLayerChange?.call(layer);
    _askLayers();
    _focus.requestFocus();
  }

  /// The layers that answer later: asked again whenever what is looked for changes.
  void _askLayers() {
    final ask = ++_ask;
    if (!_active) {
      _remote.clear();
      _waiting = 0;
      return;
    }
    final asked = widget.layers.where((l) => l.search != null && (_layer == null || l.value == _layer)).toList();
    _waiting = asked.length;
    final query = _query;
    for (final l in asked) {
      Future.sync(() => l.search!(query)).then(
        (items) {
          if (!mounted || ask != _ask) return;
          setState(() => _remote[l.value] = items);
        },
        onError: (_) {},
      ).whenComplete(() {
        if (!mounted || ask != _ask) return;
        setState(() => _waiting = math.max(0, _waiting - 1));
      });
    }
  }

  static String _fold(String s) {
    const from = 'àáâãäåçèéêëìíîïıñòóôõöùúûüýÿğş';
    const to = 'aaaaaaceeeeiiiiinooooouuuuyygs';
    final b = StringBuffer();
    for (final ch in s.toLowerCase().characters) {
      final i = from.indexOf(ch);
      b.write(i >= 0 ? to[i] : ch);
    }
    return b.toString();
  }

  /// How well a result answers what was typed: 0 = not at all.
  static int _rank(GlassSearchItem item, String typed) {
    if (typed.isEmpty) return 1;
    final text = _fold(item.label);
    if (text.startsWith(typed)) return 5;
    if (text.split(RegExp(r'[\s\-_./]+')).any((w) => w.startsWith(typed))) return 4;
    if (text.contains(typed)) return 3;
    if (item.keywords.any((w) => _fold(w).contains(typed))) return 2;
    return 0;
  }

  ({List<_Row> rows, List<GlassSearchLayer> answered}) _find() {
    if (!_active) return (rows: const [], answered: const []);
    final typed = _fold(_query.trim());
    final chosen = _chosen;
    final seen = <String>{};
    final found = <_Row>[];
    for (final l in widget.layers) {
      if (chosen != null && l != chosen) continue;
      final own = l.items.map((i) => (item: i, score: _rank(i, typed)));
      final sent = (_remote[l.value] ?? const []).map((i) => (item: i, score: math.max(1, _rank(i, typed))));
      for (final r in [...own, ...sent]) {
        final key = '${l.value}:${r.item.value}';
        if (r.score <= 0 || !seen.add(key)) continue;
        found.add((key: key, item: r.item, layer: l, score: r.score));
      }
    }
    final answered = widget.layers.where((l) => found.any((r) => r.layer == l)).toList();
    // The best first; equals keep the layers' order (a stable sort).
    final ranked = [...found.indexed]..sort((a, b) => b.$2.score != a.$2.score ? b.$2.score - a.$2.score : a.$1 - b.$1);
    return (rows: ranked.map((e) => e.$2).take(math.max(1, widget.limit)).toList(), answered: answered);
  }

  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  bool get _quick => (widget.tempo ?? GlassTempo.app.value) == GlassTempo.quick;

  void _tick(Duration now) {
    final dt = math.min(1 / 30, (now - _last).inMicroseconds / 1e6);
    _last = now;
    final goal = _goal;
    final o = _openNow ? (_quick ? GlassSearchMotion.quickOpening : GlassSearchMotion.opening) : (_quick ? GlassSearchMotion.quickClosing : GlassSearchMotion.closing);
    final m = math.max(0.05, o.mass), k = math.max(1.0, o.stiffness);
    final moving = _tall.step(goal, SpringSpec(math.sqrt(k / m), math.max(0.05, o.damping) / (2 * math.sqrt(k * m))), dt);
    if (!moving) {
      _ticker.stop();
      if (!_openNow) _kept = null;
    }
    setState(() {});
  }

  bool _openNow = false;
  double get _goal => _h + (_openNow && !_melting ? _bodyHeight : 0);

  /// The field's height follows its goal: on the spring, or at once when it is open and resting
  /// (typing changes the count of results at every key).
  void _drive() {
    final goal = _goal;
    if (_tall.x == goal && _tall.v == 0) return;
    if (_reduced || (_openNow && _tall.v.abs() <= 0.5 && _tall.x > _h + 0.5 && goal > _h + 0.5)) {
      _tall
        ..x = goal
        ..v = 0;
      if (!_openNow) _kept = null;
      return;
    }
    if (!_ticker.isActive) {
      // The ticker counts from its start.
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _run(_Row row) {
    if (!row.item.enabled || _pending) return;
    final result = widget.onAction?.call(row.item, row.layer);
    if (result is Future) {
      setState(() => _pending = true);
      result.then((_) {
        if (!mounted) return;
        setState(() => _pending = false);
        _text.clear();
      }, onError: (_) {
        if (mounted) setState(() => _pending = false);
      });
    } else {
      _text.clear();
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent e, List<_Row> rows, String completion) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final sel = _text.selection;
    final atEnd = sel.isCollapsed && sel.baseOffset == _query.length;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (completion.isNotEmpty && ((k == LogicalKeyboardKey.tab && !shift) || (k == LogicalKeyboardKey.arrowRight && atEnd))) {
      _text.value = TextEditingValue(text: rows.first.item.label, selection: TextSelection.collapsed(offset: rows.first.item.label.length));
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.backspace && _query.isEmpty && _chosen != null) {
      _pick(null);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape && (_query.isNotEmpty || _chosen != null)) {
      if (_query.isNotEmpty) {
        _text.clear();
      } else {
        _pick(null);
      }
      return KeyEventResult.handled;
    }
    if (rows.isNotEmpty && (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp)) {
      final step = k == LogicalKeyboardKey.arrowDown ? 1 : -1;
      var i = _hi;
      for (var n = 0; n < rows.length; n++) {
        i = (i + step) % rows.length;
        if (rows[i].item.enabled) break;
      }
      setState(() => _hi = i);
      return KeyEventResult.handled;
    }
    if ((k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) && rows.isNotEmpty) {
      _run(rows[_hi.clamp(0, rows.length - 1)]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF171717);
    final found = _find();
    final rows = found.rows;
    final chosen = _chosen;
    final chips = chosen != null ? <GlassSearchLayer>[] : found.answered;
    final loading = _waiting > 0;
    final open = _active && (rows.isNotEmpty || !loading);
    if (open) _kept = (rows: rows, chips: chips, root: chosen == null);
    final shown = open ? (rows: rows, chips: chips, root: chosen == null) : _kept;
    if (_hi >= rows.length) _hi = 0;
    final top = rows.firstOrNull;
    final q = _query;
    final completion = top != null && q.isNotEmpty && q.length < 32 && top.item.label.length > q.length && _fold(top.item.label.substring(0, q.length)) == _fold(q)
        ? top.item.label.substring(q.length)
        : '';

    // The droplets: as many as leave the field room to type in; fewer than two are none.
    final fit = math.min(GlassSearchMotion.droplets, ((widget.width - GlassSearchMotion.bodyMin) / (_h + GlassSearchMotion.gap)).floor());
    final droplets = widget.layers.length > 1 && fit > 1 ? widget.layers.take(fit).toList() : <GlassSearchLayer>[];
    final waitable = (_focused || _hovered) && !_active && droplets.isNotEmpty;
    if (!waitable) {
      _rest?.cancel();
      _rest = null;
      _rested = false;
    } else if (!_rested && _rest == null) {
      _rest = Timer(widget.layersAfter, () {
        if (mounted) setState(() => _rested = true);
      });
    }
    final apart = waitable && _rested;
    if (apart != _wasApart) {
      _wasApart = apart;
      if (!apart) {
        _melting = true;
        _meltTimer?.cancel();
        _meltTimer = Timer(GlassSearchMotion.melt, () {
          if (!mounted) return;
          setState(() => _melting = false);
        });
      }
    }
    _openNow = open;
    _drive();
    final tall = math.max(_h * 0.85, _tall.x);
    final lifted = open || tall > _h + 0.5 || _ticker.isActive && _tall.x > _h;
    final room = droplets.length * (_h + GlassSearchMotion.gap);
    final rowIn = _quick ? GlassSearchMotion.quickRow : GlassSearchMotion.row;
    final rowOut = _quick ? GlassSearchMotion.quickRowBack : GlassSearchMotion.rowBack;

    final style = DefaultTextStyle.of(context).style.copyWith(color: ink, fontSize: 16, height: 1.25, letterSpacing: 0);
    final field = Focus(
      onKeyEvent: (node, e) => _key(node, e, rows, completion),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: _text,
          focusNode: _focus,
          style: style.copyWith(fontWeight: FontWeight.w500),
          cursorColor: ink,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) {},
          decoration: const InputDecoration.collapsed(hintText: null),
        ),
      ),
    );
    final text = Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        if (q.isEmpty && widget.placeholder != null)
          IgnorePointer(child: _Placeholder(widget.placeholder!, style: style.copyWith(color: ink.withValues(alpha: 0.5)), still: _reduced)),
        if (completion.isNotEmpty)
          IgnorePointer(
            child: Text.rich(
              TextSpan(
                style: style.copyWith(fontWeight: FontWeight.w500),
                children: [
                  TextSpan(text: q, style: const TextStyle(color: Color(0x00000000))),
                  // The rest of the best match, on a rounded mark of the text colour at 15%.
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: ink.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(5)),
                      child: Text(completion, style: style.copyWith(fontWeight: FontWeight.w500, height: 1.5)),
                    ),
                  ),
                  TextSpan(text: ' — ${top!.layer.label}', style: TextStyle(fontWeight: FontWeight.w400, color: ink.withValues(alpha: 0.5))),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
            ),
          ),
        Semantics(label: widget.label, expanded: open, child: field),
      ],
    );
    final head = AnimatedPadding(
      duration: _reduced ? Duration.zero : (apart ? rowIn : rowOut),
      curve: const Cubic(0.2, 0.8, 0.2, 1),
      padding: EdgeInsetsDirectional.only(start: 16, end: apart ? room + 8 : 14),
      child: SizedBox(
        height: _h,
        child: Row(
          spacing: 10,
          children: [
            Opacity(opacity: 0.6, child: CustomPaint(size: const Size.square(18), painter: _Lens(ink))),
            if (chosen != null) _Chip(layer: chosen, ink: ink, pressed: true, onTap: () => _pick(null)),
            Expanded(child: text),
            if (open && top != null && !_melting)
              SizedBox.square(dimension: 24, child: Center(child: IconTheme.merge(data: const IconThemeData(size: 20), child: top.item.icon ?? top.layer.icon))),
          ],
        ),
      ),
    );

    Widget line(_Row row, bool root, int i, bool live) {
      final lit = i == _hi;
      Widget r = Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: lit ? ink.withValues(alpha: 0.1) : null, borderRadius: BorderRadius.circular(16)),
        child: Row(
          spacing: 12,
          children: [
            SizedBox.square(dimension: 28, child: Center(child: IconTheme.merge(data: const IconThemeData(size: 20), child: row.item.icon ?? row.layer.icon))),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(row.item.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w500)),
                  if (row.item.description != null)
                    Opacity(opacity: 0.6, child: Text(row.item.description!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 16 / 12))),
                ],
              ),
            ),
            if (root) Padding(padding: const EdgeInsetsDirectional.only(end: 4), child: Opacity(opacity: 0.5, child: Text(row.layer.label, style: const TextStyle(fontSize: 12, height: 16 / 12)))),
          ],
        ),
      );
      if (!row.item.enabled || (_pending && lit)) r = Opacity(opacity: row.item.enabled ? 0.6 : 0.4, child: r);
      if (!live) return r;
      return Semantics(
        button: true,
        selected: lit,
        enabled: row.item.enabled,
        onTap: () => _run(row),
        child: MouseRegion(
          cursor: row.item.enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
          onHover: (_) {
            if (row.item.enabled && _hi != i) setState(() => _hi = i);
          },
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _run(row), child: r),
        ),
      );
    }

    final s = shown;
    final body = s == null
        ? const SizedBox(width: double.infinity)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 16), color: ink.withValues(alpha: 0.1)),
              if (s.chips.length > 1)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Row(spacing: 6, children: [for (final l in s.chips) _Chip(layer: l, ink: ink, pressed: false, onTap: open ? () => _pick(l.value) : null)]),
                ),
              if (s.rows.isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: math.min(320, MediaQuery.sizeOf(context).height * 0.6)),
                  child: SingleChildScrollView(
                    controller: _scroll,
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [for (final (i, r) in s.rows.indexed) line(r, s.root, i, open)],
                    ),
                  ),
                ),
              if (open && !loading && rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                  child: Opacity(opacity: 0.6, child: Text(widget.empty, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, height: 20 / 14))),
                ),
            ],
          );

    final dropWidgets = [
      for (final (i, l) in droplets.indexed)
        Positioned(
          left: widget.width - _h - (droplets.length - 1 - i) * (_h + GlassSearchMotion.gap),
          top: 0,
          width: _h,
          height: _h,
          child: GlassDrop(
            builder: (context, ride, child) {
              final f = ((ride.out - GlassSearchMotion.iconFrom) / math.max(0.01, GlassSearchMotion.iconTo - GlassSearchMotion.iconFrom)).clamp(0.0, 1.0);
              final blur = (1 - f) * GlassSearchMotion.iconBlur / 2;
              Widget icon = Transform.scale(scale: GlassSearchMotion.iconScale + (1 - GlassSearchMotion.iconScale) * f, child: child);
              if (blur > 0.05) icon = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal), child: icon);
              return Transform.translate(
                offset: Offset(ride.dx, 0),
                child: Transform.scale(scale: ride.size, child: Opacity(opacity: f, child: icon)),
              );
            },
            child: Semantics(
              button: true,
              label: l.label,
              excludeSemantics: !apart,
              child: IgnorePointer(
                ignoring: !apart,
                child: ExcludeFocus(
                  excluding: !apart,
                  child: _Press(onTap: () => _pick(l.value), child: Center(child: IconTheme.merge(data: IconThemeData(size: 20, color: ink), child: l.icon))),
                ),
              ),
            ),
          ),
        ),
    ];

    final glass = KeyedSubtree(
      key: _glassKey,
      child: MouseRegion(
        onEnter: (e) {
          if (e.kind == ui.PointerDeviceKind.mouse) setState(() => _hovered = true);
        },
        onExit: (_) => setState(() => _hovered = false),
        child: GlassLayer(
          tint: widget.tint,
          blur: widget.blur,
          swell: false,
          restHeight: _h,
          droplet: apart ? GlassDroplet.apart : GlassDroplet.merged,
          optics: _optics.merge(widget.optics),
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            width: widget.width,
            height: tall,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // The results stay in the glass until it has shut over them: its edge cuts them.
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: 0,
                      maxHeight: double.infinity,
                      child: DefaultTextStyle(
                        style: style.copyWith(fontSize: 15, height: 1.5),
                        child: IconTheme.merge(
                          data: IconThemeData(color: ink, size: 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // A press on the field's own glass goes to the text.
                              GestureDetector(behavior: HitTestBehavior.translucent, onTap: _focus.requestFocus, child: head),
                              _Measure(
                                onHeight: (h) {
                                  if (h == _bodyHeight) return;
                                  SchedulerBinding.instance.addPostFrameCallback((_) {
                                    if (!mounted || h == _bodyHeight) return;
                                    setState(() => _bodyHeight = h);
                                  });
                                },
                                child: body,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                ...dropWidgets,
              ],
            ),
          ),
        ),
      ),
    );

    // Open, the field lies over what comes after it: it is lifted into the overlay, where it
    // stays where it was (the same glass, its state kept).
    if (lifted && !_portal.isShowing) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_portal.isShowing) setState(_portal.show);
      });
    } else if (!lifted && _portal.isShowing) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && _portal.isShowing) setState(_portal.hide);
      });
    }
    final up = _portal.isShowing;
    final built = CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => GlassLive(child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: CompositedTransformFollower(link: _link, showWhenUnlinked: false, child: glass),
            ),
          ],
        )),
        child: SizedBox(width: widget.width, height: _h, child: up ? null : OverflowBox(alignment: Alignment.topCenter, maxHeight: double.infinity, child: glass)),
      ),
    );
    return widget.arrive ? _Arrive(child: built) : built;
  }
}

/// The placeholder (glass-search.tsx draws it itself, not the input): still while it fits the
/// room the text has (narrower with the droplets out), flowing through it without end while it
/// does not, as a marquee: two copies [GlassSearchMotion.flowGap] apart sliding by one at
/// [GlassSearchMotion.flowSpeed], faded out at both ends instead of cut. Under reduced motion it
/// stays where it starts.
class _Placeholder extends StatefulWidget {
  const _Placeholder(this.text, {required this.style, required this.still});
  final String text;
  final TextStyle style;
  final bool still;

  @override
  State<_Placeholder> createState() => _PlaceholderState();
}

class _PlaceholderState extends State<_Placeholder> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((elapsed) => _now.value = elapsed);
  final _now = ValueNotifier(Duration.zero);

  @override
  void dispose() {
    _ticker.dispose();
    _now.dispose();
    super.dispose();
  }

  void _run(bool flowing) {
    if (flowing && !_ticker.isActive) {
      _ticker.start();
    } else if (!flowing && _ticker.isActive) {
      _ticker.stop();
      _now.value = Duration.zero;
    }
  }

  @override
  Widget build(BuildContext context) {
    final line = Text(widget.text, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: widget.style);
    return LayoutBuilder(builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(text: widget.text, style: widget.style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      final flowing = w > box.maxWidth + 0.5;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run(flowing && !widget.still);
      });
      if (!flowing) return line;
      const gap = GlassSearchMotion.flowGap, fade = GlassSearchMotion.flowFade;
      final period = w + gap;
      final copies = OverflowBox(
        alignment: AlignmentDirectional.centerStart,
        minWidth: 0,
        maxWidth: double.infinity,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 2; i++) Padding(padding: const EdgeInsetsDirectional.only(end: gap), child: line),
        ]),
      );
      final room = box.maxWidth;
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => LinearGradient(
          colors: const [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
          stops: [0, fade / room, 1 - fade / room, 1],
        ).createShader(r),
        child: ClipRect(
          child: ValueListenableBuilder(
            valueListenable: _now,
            child: copies,
            builder: (context, now, child) {
              final s = now.inMicroseconds / 1e6 * GlassSearchMotion.flowSpeed;
              final dx = s % period;
              final rtl = Directionality.of(context) == TextDirection.rtl;
              return Transform.translate(offset: Offset(rtl ? dx : -dx, 0), child: child);
            },
          ),
        ),
      );
    });
  }
}

/// The field's arrival, once, as it is built: from transparent, 1.1× and blurred 4 px to itself,
/// on a curve that overshoots a little; under reduced motion only a 150 ms fade.
class _Arrive extends StatefulWidget {
  const _Arrive({required this.child});
  final Widget child;

  @override
  State<_Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<_Arrive> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this);
  bool? _still;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still != null) return;
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _t.duration = _still! ? const Duration(milliseconds: 150) : GlassSearchMotion.arrive;
    _t.forward();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _t,
        child: widget.child,
        builder: (context, child) {
          if (_t.isCompleted) return child!;
          final t = _t.value;
          if (_still!) return Opacity(opacity: Curves.easeOut.transform(t), child: child);
          // CSS keyframes ease every property on the one curve, overshoot and all; the opacity
          // is held within 0–1.
          final k = GlassSearchMotion.arriveCurve.transform(t);
          final blur = GlassSearchMotion.arriveBlur * (1 - k);
          Widget c = child!;
          if (blur > 0.05) c = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: c);
          return Opacity(
            opacity: k.clamp(0.0, 1.0),
            child: Transform.scale(scale: GlassSearchMotion.arriveScale + (1 - GlassSearchMotion.arriveScale) * k, child: c),
          );
        },
      );
}

/// A layer's chip: a 28 px pill of the text colour at 10%, its icon and name.
class _Chip extends StatefulWidget {
  const _Chip({required this.layer, required this.ink, required this.pressed, this.onTap});
  final GlassSearchLayer layer;
  final Color ink;
  final bool pressed;
  final VoidCallback? onTap;
  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        toggled: widget.pressed,
        label: widget.layer.label,
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Container(
              height: 28,
              padding: const EdgeInsetsDirectional.only(start: 8, end: 10),
              decoration: ShapeDecoration(color: widget.ink.withValues(alpha: _hover ? 0.15 : 0.1), shape: const StadiumBorder()),
              child: IconTheme.merge(
                data: const IconThemeData(size: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [widget.layer.icon, Text(widget.layer.label, style: const TextStyle(fontSize: 13, height: 1, fontWeight: FontWeight.w500))],
                ),
              ),
            ),
          ),
        ),
      );
}

/// A droplet's button: a press anywhere on it, or Enter or Space once it has the focus.
class _Press extends StatelessWidget {
  const _Press({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) => FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            onTap();
            return null;
          }),
        },
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: child),
      );
}

/// The magnifier: a circle of 7 round (11, 11) and its handle, 2 wide, in a 24-unit box.
class _Lens extends CustomPainter {
  _Lens(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(const Offset(11, 11), 7, p);
    canvas.drawLine(const Offset(20, 20), const Offset(16.5, 16.5), p);
  }

  @override
  bool shouldRepaint(_Lens old) => old.color != color;
}

/// Tells its height after each layout.
class _Measure extends SingleChildRenderObjectWidget {
  const _Measure({required this.onHeight, super.child});
  final ValueChanged<double> onHeight;
  @override
  _RenderMeasure createRenderObject(BuildContext context) => _RenderMeasure(onHeight);
  @override
  void updateRenderObject(BuildContext context, _RenderMeasure r) => r.onHeight = onHeight;
}

class _RenderMeasure extends RenderProxyBox {
  _RenderMeasure(this.onHeight);
  ValueChanged<double> onHeight;
  @override
  void performLayout() {
    super.performLayout();
    onHeight(size.height);
  }
}
