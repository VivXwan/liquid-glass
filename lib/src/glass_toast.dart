import 'dart:async';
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
import 'glass_page_ripple.dart';
import 'glass_popup.dart' show GlassSurfaceGlass;
import 'glass_scope.dart';
import 'glass_painted.dart';

/// What a toast says it is: its icon, and how it is announced (an error at once).
enum GlassToastType { plain, success, info, warning, error, loading }

/// Where the stack stands: at the top or the bottom of the screen…
enum GlassToastSide { top, bottom }

/// …and at its start, centre or end (start and end follow the writing direction).
enum GlassToastAlign { start, center, end }

/// A button on a toast: its [label] and what it does. A Future from [onAction] keeps the toast
/// open and the button pending until it settles.
@immutable
class GlassToastButton {
  const GlassToastButton({required this.label, this.onAction});
  final String label;
  final FutureOr<void> Function()? onAction;
}

/// One toast, as the queue holds it.
@immutable
class GlassToastData {
  const GlassToastData({
    required this.id,
    this.title,
    this.description,
    this.type = GlassToastType.plain,
    this.action,
    this.cancel,
    this.duration,
    this.data,
  });

  final String id;
  final String? title, description;
  final GlassToastType type;

  /// The action, like Undo: a soft pill.
  final GlassToastButton? action;

  /// A button that closes the toast, as plain text beside the action (Dismiss).
  final GlassToastButton? cancel;

  /// How long it shows. Left out: the queue's (5 s), or until it changes for a loading toast.
  /// [Duration.zero]… is taken as is; null with [GlassToastType.loading]: until updated.
  final Duration? duration;

  /// Whatever else your own toast needs (a sender, an avatar).
  final Object? data;

  GlassToastData copyWith({String? title, String? description, GlassToastType? type, GlassToastButton? action, GlassToastButton? cancel, Duration? duration, Object? data}) => GlassToastData(
        id: id,
        title: title ?? this.title,
        description: description ?? this.description,
        type: type ?? this.type,
        action: action ?? this.action,
        cancel: cancel ?? this.cancel,
        duration: duration ?? this.duration,
        data: data ?? this.data,
      );
}

/// How a toast's promise reads: what it says while it waits, and once it has an answer.
@immutable
class GlassToastMessage {
  const GlassToastMessage(this.title, {this.description, this.action, this.cancel});
  final String title;
  final String? description;
  final GlassToastButton? action, cancel;
}

/// A queue of toasts (UI SDK's toaster): [show] one from anywhere, and a [GlassToaster] shows
/// them. [page] is the app's own; make another for a second toaster.
///
/// ```dart
/// GlassToasts.page.show('Event created', description: 'Friday at 10:00', action: GlassToastButton(label: 'Undo', onAction: undo));
/// GlassToasts.page.success('Changes saved');
/// GlassToasts.page.promise(save(), loading: GlassToastMessage('Saving…'), success: (_) => GlassToastMessage('Saved'), error: (_) => GlassToastMessage('Could not save'));
/// ```
class GlassToasts extends ChangeNotifier {
  GlassToasts({this.duration = const Duration(seconds: 5)});

  /// The app's own queue.
  static final page = GlassToasts();

  /// How long a toast shows when it does not say.
  final Duration duration;

  final List<GlassToastData> _items = [];
  int _next = 0;

  /// Every toast in the queue, newest first: those shown and those waiting for room.
  List<GlassToastData> get items => List.unmodifiable(_items);

  /// Each toast's version: a toast that changed starts its time again.
  final Map<String, int> _versions = {};
  int versionOf(String id) => _versions[id] ?? 0;

  /// Why each toast went: `swipe`, `close`, `timeout`, `dismiss`.
  final Map<String, String> _reasons = {};
  String? reasonOf(String id) => _reasons[id];

  Duration durationOf(GlassToastData t) => t.duration ?? (t.type == GlassToastType.loading ? const Duration(days: 365) : duration);

  /// Shows a toast and returns its id. With the [id] of one shown, changes it instead.
  String show(String? title, {String? description, GlassToastType type = GlassToastType.plain, GlassToastButton? action, GlassToastButton? cancel, Duration? duration, Object? data, String? id}) {
    if (id != null && _items.any((t) => t.id == id)) {
      update(id, title: title, description: description, type: type, action: action, cancel: cancel, duration: duration, data: data);
      return id;
    }
    final t = GlassToastData(id: id ?? 'glass-toast-${_next++}', title: title, description: description, type: type, action: action, cancel: cancel, duration: duration, data: data);
    _items.insert(0, t);
    notifyListeners();
    return t.id;
  }

  String success(String title, {String? description, GlassToastButton? action, GlassToastButton? cancel, Duration? duration, Object? data}) =>
      show(title, description: description, type: GlassToastType.success, action: action, cancel: cancel, duration: duration, data: data);
  String info(String title, {String? description, GlassToastButton? action, GlassToastButton? cancel, Duration? duration, Object? data}) =>
      show(title, description: description, type: GlassToastType.info, action: action, cancel: cancel, duration: duration, data: data);
  String warning(String title, {String? description, GlassToastButton? action, GlassToastButton? cancel, Duration? duration, Object? data}) =>
      show(title, description: description, type: GlassToastType.warning, action: action, cancel: cancel, duration: duration, data: data);
  String error(String title, {String? description, GlassToastButton? action, GlassToastButton? cancel, Duration? duration, Object? data}) =>
      show(title, description: description, type: GlassToastType.error, action: action, cancel: cancel, duration: duration, data: data);
  String loading(String title, {String? description, Object? data}) => show(title, description: description, type: GlassToastType.loading, data: data);

  /// One toast that loads while [future] runs, then turns into its answer in place.
  Future<T> promise<T>(Future<T> future, {required GlassToastMessage loading, required GlassToastMessage Function(T value) success, required GlassToastMessage Function(Object error) error}) {
    final id = show(loading.title, description: loading.description, type: GlassToastType.loading);
    future.then(
      (value) {
        final m = success(value);
        _replace(id, GlassToastType.success, m);
      },
      onError: (Object e) {
        final m = error(e);
        _replace(id, GlassToastType.error, m);
      },
    );
    return future;
  }

  void _replace(String id, GlassToastType type, GlassToastMessage m) {
    final i = _items.indexWhere((t) => t.id == id);
    if (i == -1) return;
    final was = _items[i];
    _items[i] = GlassToastData(id: id, title: m.title, description: m.description, type: type, action: m.action, cancel: m.cancel, data: was.data);
    _versions[id] = versionOf(id) + 1;
    notifyListeners();
  }

  /// Changes a toast in place; its time starts again.
  void update(String id, {String? title, String? description, GlassToastType? type, GlassToastButton? action, GlassToastButton? cancel, Duration? duration, Object? data}) {
    final i = _items.indexWhere((t) => t.id == id);
    if (i == -1) return;
    final was = _items[i];
    // A loading toast that becomes something else keeps no loading's endless time.
    final typeChanged = type != null && type != was.type;
    _items[i] = GlassToastData(
      id: id,
      title: title ?? was.title,
      description: description ?? was.description,
      type: type ?? was.type,
      action: action ?? was.action,
      cancel: cancel ?? was.cancel,
      duration: duration ?? (typeChanged ? null : was.duration),
      data: data ?? was.data,
    );
    _versions[id] = versionOf(id) + 1;
    notifyListeners();
  }

  /// Closes one toast, or every toast.
  void dismiss([String? id]) => _close(id, 'dismiss');

  void _close(String? id, String reason) {
    final gone = id == null ? List.of(_items) : _items.where((t) => t.id == id).toList();
    if (gone.isEmpty) return;
    for (final t in gone) {
      _reasons[t.id] = reason;
      _versions.remove(t.id);
    }
    _items.removeWhere((t) => gone.contains(t));
    notifyListeners();
  }
}

/// The toasts' numbers (glass-toast.tsx).
abstract final class GlassToastMotion {
  /// The gap between the toasts of an open list, and the header's row and the room it takes.
  static const gap = 10.0, row = 44.0, head = 54.0;

  /// A toast comes up once the page has leant in half way, 48 ms after it is shown; it grows from
  /// 80% on Dialog's spring (mass 1, stiffness 256, damping 19.2) while it fades up in 0.2 s. The
  /// page softens in a ring of 40 px around where it lands.
  static const wait = 0.5, from = 0.8, stiffness = 256.0, damping = 19.2, haze = 40.0;
  static const lead = Duration(milliseconds: 48);

  /// On the live site the toast's transition begins a few frames after its wait is over (the
  /// style that starts it lands late): it comes up 235 ms after the lean begins, not 180.
  static const late = 0.055;

  /// A toast goes where it stands: within 0.15 s what it says blurs away to 10 px and the glass
  /// fades as it grows to 103%. Swiped, it slides off its own way in 0.3 s.
  static const leave = 0.15, leaveBlur = 10.0, leaveScale = 1.03, slide = 0.3;

  /// The stack's moves: 0.45 s on cubic-bezier(.22, 1, .36, 1).
  static const move = 0.45;
  static const moveCurve = Cubic(0.22, 1, 0.36, 1);

  /// A swipe: 40 px, or a flick of 0.3 px/ms past 8.
  static const swipe = 40.0, slop = 8.0, flick = 0.3;
}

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

/// A soft shadow under the glass: the toast stands off the page (0 10px 30px, black at 10%).
const List<ShadowLayer> _shadow = [(y: 10, blur: 30, spread: 0, color: Color(0x1A000000))];

/// The stack of toasts over [child] (glass-toast.tsx `GlassToaster`). Place it once, near the
/// root of your app; [GlassToasts.page] then shows a toast from anywhere.
///
/// ```dart
/// MaterialApp(builder: (context, child) => GlassToaster(child: child!))
/// ```
///
/// The page leans in towards the place a toast is about to stand, the toast comes up out of it,
/// and a ripple runs out as the page lets go ([GlassPageRipple], which this puts under the
/// stack). Toasts pile up behind the newest; press the pile and it opens into a list under a
/// header of two glass buttons, one that shows less and one that clears it. Each toast is swiped
/// away, closed from its corner, or leaves by itself.
class GlassToaster extends StatefulWidget {
  const GlassToaster({
    super.key,
    required this.child,
    this.toasts,
    this.builder,
    this.gather = true,
    this.offset = 16,
    this.title,
    this.labels = const (less: 'Show less', clear: 'Clear'),
    this.tint = GlassSurfaceGlass.tint,
    this.blur = GlassSurfaceGlass.blur,
    this.optics,
    this.side = GlassToastSide.top,
    this.align = GlassToastAlign.end,
    this.maxVisible = 3,
    this.expanded = false,
    this.width = 360,
    this.semanticLabel = 'Notifications',
  });

  /// The page.
  final Widget child;

  /// The queue it shows (default [GlassToasts.page]).
  final GlassToasts? toasts;

  /// Renders each toast with [GlassToast] and its parts. Left out: the type's icon, the title,
  /// the description, the cancel button and the action.
  final Widget Function(BuildContext context, GlassToastData toast)? builder;

  /// The page leans in towards a toast as it arrives (default). `false` leaves it still.
  final bool gather;

  /// How far the stack keeps from the edges of the screen.
  final double offset;

  /// A name for the open list, at the start of its header.
  final String? title;

  /// The words on the header's buttons.
  final ({String less, String clear}) labels;

  final double tint, blur;
  final GlassOptics? optics;
  final GlassToastSide side;
  final GlassToastAlign align;

  /// How many toasts show at once; the others wait for room.
  final int maxVisible;

  /// Keeps it a list.
  final bool expanded;

  /// The toasts' width, at most the screen's less twice [offset].
  final double width;
  final String semanticLabel;

  @override
  State<GlassToaster> createState() => _GlassToasterState();
}

/// A value on a CSS transition: when its target changes it heads there from where it is.
class _Tr {
  _Tr(this.x) : to = x, from = x;
  double x, to, from;
  double t = 0, d = 0, delay = 0;
  double Function(double) curve = Curves.linear.transform;

  void go(double to, double d, Curve curve, {double delay = 0}) => goWith(to, d, curve.transform, delay: delay);

  void goWith(double to, double d, double Function(double) curve, {double delay = 0}) {
    if (to == this.to) return;
    from = x;
    this.to = to;
    t = 0;
    this.d = d;
    this.delay = delay;
    this.curve = curve;
  }

  void jump(double to) => x = from = this.to = to;

  bool step(double dt) {
    if (x == to && t >= delay + d) return false;
    t += dt;
    if (t < delay) return true;
    final p = d <= 0 ? 1.0 : (t - delay) / d;
    if (p >= 1) {
      x = to;
      return false;
    }
    x = from + (to - from) * curve(p);
    return true;
  }
}

/// Dialog's spring from 0 to 1 (mass 1, stiffness 256, damping 19.2): a little past 1, settled.
double _spring(double t) {
  const omega = 16.0, zeta = 0.6;
  final wd = omega * math.sqrt(1 - zeta * zeta);
  return 1 - math.exp(-zeta * omega * t) * (math.cos(wd * t) + (zeta * omega / wd) * math.sin(wd * t));
}

/// How long the spring runs: until it is within a five-hundredth of its rest.
final double _springTime = math.min(3, math.max(0.15, math.log(500) / (0.6 * 16)));

/// One toast on the screen.
class _Slot {
  _Slot(this.data);
  GlassToastData data;
  int version = 0;

  /// Its natural height, as last laid out.
  double own = 0;
  bool measured = false;

  final y = _Tr(0), scale = _Tr(1), height = _Tr(0), opacity = _Tr(0), content = _Tr(1), blur = _Tr(0), leaveX = _Tr(0), leaveY = _Tr(0);
  Offset swipe = Offset.zero;
  bool swiping = false;
  bool arriving = true;
  double arrivedAt = 0;
  double wait = 0;

  /// Its place in the stack: kept as it was once it begins to leave.
  int index = 0;
  double offset = 0;
  int count = 1;
  double stack = 0;
  bool leaving = false;
  double leftAt = 0;
  AxisDirection? swipedTo;

  // Its timer.
  Timer? timer;
  DateTime? startedAt;
  Duration remaining = Duration.zero;
}

class _GlassToasterState extends State<GlassToaster> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _now = 0;
  final List<_Slot> _slots = [];
  final _region = GlobalKey();
  final _rippleHost = GlobalKey();
  bool _listed = false;
  bool _hovered = false, _focused = false, _hidden = false;
  bool _clearing = false;
  bool _kept = false;
  Timer? _keep;
  late final AppLifecycleListener _life = AppLifecycleListener(onStateChange: (s) {
    _hidden = s != AppLifecycleState.resumed;
    _timers();
  });

  GlassToasts get _toasts => widget.toasts ?? GlassToasts.page;

  @override
  void initState() {
    super.initState();
    _toasts.addListener(_sync);
    _life;
  }

  // Toasts sent before the toaster was built arrive once it can read the page (motion settings
  // and size), which initState is too early for.
  bool _caughtUp = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_caughtUp) return;
    _caughtUp = true;
    _sync();
  }

  @override
  void didUpdateWidget(GlassToaster old) {
    super.didUpdateWidget(old);
    if ((old.toasts ?? GlassToasts.page) != _toasts) {
      (old.toasts ?? GlassToasts.page).removeListener(_sync);
      _toasts.addListener(_sync);
      _sync();
    }
  }

  @override
  void dispose() {
    _toasts.removeListener(_sync);
    _life.dispose();
    _keep?.cancel();
    for (final s in _slots) {
      s.timer?.cancel();
    }
    _ticker.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// The queue changed: toasts come, change and go.
  void _sync() {
    final shown = _toasts.items.take(math.max(0, widget.maxVisible)).toList();
    final ids = shown.map((t) => t.id).toSet();
    for (final s in _slots) {
      if (!s.leaving && !ids.contains(s.data.id)) _leave(s);
    }
    for (final t in shown.reversed) {
      final s = _slots.where((s) => s.data.id == t.id && !s.leaving).firstOrNull;
      if (s == null) {
        final slot = _Slot(t)..version = _toasts.versionOf(t.id);
        _slots.add(slot);
        _arrive(slot);
      } else {
        s.data = t;
        final v = _toasts.versionOf(t.id);
        if (v != s.version) {
          s.version = v;
          s.timer?.cancel();
          s.timer = null;
          s.startedAt = null;
          s.remaining = _toasts.durationOf(t);
        }
      }
    }
    _order();
    _timers();
    _run();
    if (mounted) setState(() {});
  }

  /// Newest first: the order the queue has them, the leaving ones where they stood.
  void _order() {
    final ids = _toasts.items.map((t) => t.id).toList();
    final staying = _slots.where((s) => !s.leaving).toList()..sort((a, b) => ids.indexOf(a.data.id).compareTo(ids.indexOf(b.data.id)));
    var offset = 0.0;
    for (final (i, s) in staying.indexed) {
      s.index = i;
      s.offset = offset;
      offset += s.own;
    }
    for (final s in staying) {
      s.count = staying.length;
      s.stack = offset;
    }
    if (staying.length < 2 && _count < 2) _listed = false;
    final many = _count > 1;
    if (many) {
      _keep?.cancel();
      _kept = true;
    } else if (_kept) {
      _keep?.cancel();
      _keep = Timer(const Duration(milliseconds: 320), () {
        if (mounted) setState(() => _kept = false);
      });
    }
  }

  /// How many toasts there are, those on their way out included.
  int get _count => _slots.length;
  int get _staying => _slots.where((s) => !s.leaving).length;
  bool get _isOpen => widget.expanded || (_listed && _count > 1);

  void _arrive(_Slot s) {
    s.remaining = _toasts.durationOf(s.data);
    s.arrivedAt = _now;
    final front = _toasts.items.isNotEmpty && _toasts.items.first.id == s.data.id;
    final met = widget.gather && front && !_still && GlassPageRipple.canGather(_rippleHost.currentContext ?? context);
    s.wait = met ? GlassToastMotion.lead.inMilliseconds / 1000 + GlassGather.lean / 1000 * GlassToastMotion.wait + GlassToastMotion.late : 0;
    s.opacity.jump(0);
    s.scale.jump(front ? GlassToastMotion.from : 1);
    s.content.jump(1);
    if (met) {
      Timer(GlassToastMotion.lead, () {
        if (!mounted || s.leaving || !_slots.contains(s)) return;
        _gatherFor(s);
      });
    }
  }

  /// The page leans in towards the middle of where the newest will stand.
  void _gatherFor(_Slot s) {
    final region = _region.currentContext?.findRenderObject() as RenderBox?;
    final host = _rippleHost.currentContext;
    if (region == null || !region.hasSize || host == null) return;
    final box = region.localToGlobal(Offset.zero) & region.size;
    final h = s.own;
    final behind = math.max(0, _staying - 1);
    final y = widget.side == GlassToastSide.top
        ? box.top + h / 2
        : (_isOpen ? box.top + GlassToastMotion.head + h / 2 : box.bottom - behind * 10 - h / 2);
    GlassPageRipple.gather(host, Offset(box.center.dx, y), haze: GlassToastMotion.haze);
  }

  void _leave(_Slot s) {
    final swiped = s.swipedTo;
    s.leaving = true;
    s.leftAt = _now;
    s.timer?.cancel();
    s.timer = null;
    final still = _still;
    s.opacity.go(0, still ? 0 : GlassToastMotion.leave, Curves.easeOut);
    if (!still) {
      s.scale.go(s.scale.to * GlassToastMotion.leaveScale, GlassToastMotion.leave, Curves.easeOut);
      // What it says blurs away, a fifth of the way in on the very first frame.
      s.blur.goWith(GlassToastMotion.leaveBlur, GlassToastMotion.leave, (p) => 0.2 + 0.8 * Curves.easeOut.transform(p));
    }
    if (swiped != null && !still) {
      const slide = Cubic(0.32, 0.72, 0, 1);
      s.leaveX.x = s.swipe.dx;
      s.leaveY.x = s.swipe.dy;
      final w = _width;
      switch (swiped) {
        case AxisDirection.left:
          s.leaveX.go(-1.1 * w, GlassToastMotion.slide, slide);
        case AxisDirection.right:
          s.leaveX.go(1.1 * w, GlassToastMotion.slide, slide);
        case AxisDirection.up:
          s.leaveY.go(-s.height.x, GlassToastMotion.slide, slide);
        case AxisDirection.down:
          s.leaveY.go(s.height.x, GlassToastMotion.slide, slide);
      }
      s.swipe = Offset.zero;
    }
    _run();
  }

  double _width = 360;

  // ── The timers ──

  void _timers() {
    final pause = _hovered || _focused || _hidden || _slots.any((s) => s.swiping);
    for (final s in _slots) {
      if (s.leaving) continue;
      if (pause) {
        if (s.startedAt != null) {
          s.remaining -= DateTime.now().difference(s.startedAt!);
          s.startedAt = null;
          s.timer?.cancel();
          s.timer = null;
        }
      } else if (s.timer == null) {
        s.startedAt = DateTime.now();
        final id = s.data.id;
        s.timer = Timer(s.remaining.isNegative ? Duration.zero : s.remaining, () {
          s.timer = null;
          s.startedAt = null;
          _toasts._close(id, 'timeout');
        });
      }
    }
  }

  // ── The motion ──

  void _run() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = math.min(0.064, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    _now += dt;
    final moving = _aim(dt);
    // A toast on its way out is gone once it has faded (and slid off, if swiped); at once under
    // reduced motion.
    final still = _still;
    final gone = _slots.where((s) => s.leaving && (still || _now - s.leftAt > math.max(GlassToastMotion.leave, GlassToastMotion.slide) + 0.02)).toList();
    if (gone.isNotEmpty) {
      _slots.removeWhere(gone.contains);
      _order();
    }
    setState(() {});
    if (!moving && gone.isEmpty && _slots.every((s) => !s.leaving)) _ticker.stop();
  }

  /// Heads every toast for its place, and steps everything by [dt]. Returns whether anything moves.
  bool _aim(double dt) {
    final open = _isOpen;
    final still = _still;
    final o = open ? 1.0 : 0.0;
    final head = open && _count > 1 ? GlassToastMotion.head : 0.0;
    final staying = _slots.where((s) => !s.leaving).toList();
    final front = staying.where((s) => s.index == 0).firstOrNull;
    final frontHeight = front?.own ?? 0;
    var moving = false;
    for (final s in _slots) {
      if (!s.measured) {
        moving = true;
        continue;
      }
      final isFront = !s.leaving && s.index == 0;
      final h = isFront ? s.own : o * s.own + (1 - o) * frontHeight;
      final after = math.max(0, s.count - 1 - s.index);
      final y = widget.side == GlassToastSide.top
          ? o * (s.offset + s.index * GlassToastMotion.gap + head) + (1 - o) * s.index * 10
          : -(o * (s.stack - s.offset - s.own + after * GlassToastMotion.gap) + (1 - o) * after * 10);
      final scale = 1 - (1 - o) * s.index * 0.05;
      const move = GlassToastMotion.move, curve = GlassToastMotion.moveCurve;
      if (s.height.to == 0 && s.height.x == 0) {
        s.height.jump(h);
        s.y.jump(y);
      }
      if (still) {
        s.height.jump(h);
        s.y.jump(y);
        if (!s.leaving) s.scale.jump(scale);
      } else {
        s.height.go(h, move, curve);
        s.y.go(y, move, curve);
      }
      if (s.arriving) {
        final t = _now - s.arrivedAt - s.wait;
        if (t < 0) {
          moving = true;
        } else {
          s.opacity.x = still ? 1 : Curves.easeOut.transform((t / 0.2).clamp(0.0, 1.0));
          s.opacity.from = s.opacity.to = s.opacity.x;
          if (s.scale.x != scale && !still) {
            final from = isFront ? GlassToastMotion.from : 1.0;
            s.scale.x = from + (scale - from) * _spring(math.min(t, _springTime));
            s.scale.from = s.scale.to = s.scale.x;
          }
          if (still || t >= math.max(0.2, _springTime)) {
            s.arriving = false;
            s.opacity.jump(1);
            s.scale.jump(scale);
          }
          moving = true;
        }
      } else if (!s.leaving) {
        s.scale.go(scale, still ? 0 : move, curve);
        s.opacity.go(1, still ? 0 : 0.25, Curves.easeOut);
      }
      // What a toast behind the newest says shows only in a list; it goes quiet a moment late.
      if (!isFront && !s.leaving) {
        s.content.go(o, still ? 0 : 0.2, Curves.ease, delay: still ? 0 : (1 - o) * 0.3);
      } else if (isFront) {
        s.content.go(1, still ? 0 : 0.2, Curves.ease);
      }
      for (final tr in [s.y, s.scale, s.height, s.opacity, s.content, s.blur, s.leaveX, s.leaveY]) {
        if (tr.step(dt)) moving = true;
      }
    }
    return moving;
  }

  void _measured(_Slot s, double h) {
    if (s.measured && (s.own - h).abs() < 0.01) return;
    s.own = h;
    s.measured = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _order();
      _run();
      setState(() {});
    });
  }

  // ── Presses and swipes ──

  Offset? _down;

  void _press(Offset at) {
    if (_isOpen || _count < 2) return;
    if (_down != null && (at - _down!).distance > 6) return;
    setState(() => _listed = true);
    _run();
  }

  List<AxisDirection> get _directions {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return [
      widget.side == GlassToastSide.top ? AxisDirection.up : AxisDirection.down,
      if (widget.align == GlassToastAlign.end) rtl ? AxisDirection.left : AxisDirection.right,
      if (widget.align == GlassToastAlign.start) rtl ? AxisDirection.right : AxisDirection.left,
    ];
  }

  @override
  Widget build(BuildContext context) => GlassLive(child: _live(context));

  // Floats over the page's content: it reads what is under it, in a GlassPaintedBackground too.
  Widget _live(BuildContext context) {
    final media = MediaQuery.of(context);
    final padding = media.padding;
    final screen = media.size;
    _width = math.max(0, math.min(widget.width, screen.width - 2 * widget.offset));
    final open = _isOpen;
    final head = open && _count > 1;
    final headed = head && _staying > 1;
    final staying = _slots.where((s) => !s.leaving).toList();
    final frontHeight = staying.where((s) => s.index == 0).firstOrNull?.own ?? 0;
    final stackHeight = staying.fold(0.0, (a, s) => a + s.own);
    final regionHeight = open ? stackHeight + math.max(0, staying.length - 1) * GlassToastMotion.gap + (head ? GlassToastMotion.head : 0) : frontHeight;
    final edge = widget.offset;
    final top = widget.side == GlassToastSide.top;
    final dir = Directionality.of(context);
    final glass = _surface.merge(widget.optics);

    // Painted back to front: the newest on top.
    final order = List.of(_slots)..sort((a, b) => b.index.compareTo(a.index));
    final directions = _directions;

    Widget toastOf(_Slot s) {
      final isFront = !s.leaving && s.index == 0;
      return Positioned(
        key: ObjectKey(s),
        left: 0,
        right: 0,
        top: top ? 0 : null,
        bottom: top ? null : 0,
        child: Transform(
          transform: Matrix4.translationValues(s.swipe.dx + s.leaveX.x, s.y.x + s.swipe.dy + s.leaveY.x, 0),
          child: Transform.scale(
            scale: s.scale.x,
            alignment: Alignment.bottomCenter,
            child: Opacity(
              opacity: s.opacity.x.clamp(0.0, 1.0),
              child: IgnorePointer(
                ignoring: s.leaving,
                child: _SwipeArea(
                  directions: directions,
                  onStart: () {
                    s.swiping = true;
                    _timers();
                  },
                  onMove: (offset) => setState(() => s.swipe = offset),
                  onEnd: (direction) {
                    s.swiping = false;
                    if (direction != null) {
                      // It leaves the way it was swiped (see _leave).
                      s.swipedTo = direction;
                      _toasts._close(s.data.id, 'swipe');
                    } else {
                      setState(() => s.swipe = Offset.zero);
                    }
                    _timers();
                  },
                  child: _Toast(
                    slot: s,
                    front: isFront,
                    open: open,
                    width: _width,
                    tint: widget.tint,
                    blur: widget.blur,
                    optics: glass,
                    builder: widget.builder,
                    toasts: _toasts,
                    onMeasured: (h) => _measured(s, h),
                    touch: _touchFirst && !RendererBinding.instance.mouseTracker.mouseIsConnected,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final header = _count > 1 || _kept
        ? Positioned(
            left: 0,
            right: 0,
            top: top ? 0 : null,
            bottom: top ? null : 0,
            child: _Header(
              shown: headed,
              side: widget.side,
              lift: top ? 0 : -(stackHeight + math.max(0, staying.length - 1) * GlassToastMotion.gap + GlassToastMotion.head - GlassToastMotion.row),
              title: widget.title,
              less: widget.expanded ? null : widget.labels.less,
              clear: widget.labels.clear,
              blur: widget.blur,
              clearing: _clearing,
              onClearing: (v) => setState(() => _clearing = v),
              onLess: () {
                setState(() => _listed = false);
                _run();
              },
              onClear: () => _toasts.dismiss(),
            ),
          )
        : null;

    final region = Semantics(
      container: true,
      label: widget.semanticLabel,
      explicitChildNodes: true,
      child: MouseRegion(
        onEnter: (_) {
          _hovered = true;
          _timers();
        },
        onExit: (_) {
          _hovered = false;
          _timers();
        },
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (f) {
            _focused = f;
            // The keyboard's focus coming in opens the pile: the toasts behind can be reached.
            if (f && FocusManager.instance.highlightMode == FocusHighlightMode.traditional && !_isOpen && _count > 1) setState(() => _listed = true);
            _timers();
            _run();
          },
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape && _toasts.items.isNotEmpty) {
              _toasts._close(_toasts.items.first.id, 'close');
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Listener(
            onPointerDown: (e) => _down = e.position,
            child: GestureDetector(
              behavior: HitTestBehavior.deferToChild,
              onTapUp: (d) => _press(d.globalPosition),
              child: AnimatedContainer(
                key: _region,
                duration: _still ? Duration.zero : const Duration(milliseconds: 450),
                curve: GlassToastMotion.moveCurve,
                width: _width,
                height: math.max(0, regionHeight),
                child: Stack(clipBehavior: Clip.none, children: [?header, for (final s in order) toastOf(s)]),
              ),
            ),
          ),
        ),
      ),
    );

    final double? left, right;
    switch (widget.align) {
      case GlassToastAlign.center:
        left = (screen.width - _width) / 2;
        right = null;
      case GlassToastAlign.start:
        (left, right) = dir == TextDirection.ltr ? (padding.left + edge, null) : (null, padding.right + edge);
      case GlassToastAlign.end:
        (left, right) = dir == TextDirection.ltr ? (null, padding.right + edge) : (padding.left + edge, null);
    }

    return Stack(
      fit: StackFit.passthrough,
      children: [
        GlassPageRipple(child: KeyedSubtree(key: _rippleHost, child: widget.child)),
        Positioned(
          left: left,
          right: right,
          top: top ? padding.top + edge : null,
          bottom: top ? null : media.viewInsets.bottom + padding.bottom + edge,
          child: region,
        ),
      ],
    );
  }
}

/// Follows a swipe on a toast (UI SDK's swipe): the axis is picked once it has gone 8 px; towards
/// a side it may leave by it moves freely, the other way it resists. Let go 40 px out, or flicked
/// at 0.3 px/ms past 8, it leaves that way.
class _SwipeArea extends StatefulWidget {
  const _SwipeArea({required this.directions, required this.onStart, required this.onMove, required this.onEnd, required this.child});
  final List<AxisDirection> directions;
  final VoidCallback onStart;
  final ValueChanged<Offset> onMove;
  final ValueChanged<AxisDirection?> onEnd;
  final Widget child;

  @override
  State<_SwipeArea> createState() => _SwipeAreaState();
}

class _SwipeAreaState extends State<_SwipeArea> {
  Offset? _start;
  Axis? _axis;
  bool _dead = false;
  final List<(Offset, Duration)> _samples = [];

  static double _resist(double d) => d.sign * 4 * math.log(1 + d.abs() / 4);

  Offset _offset(Offset d) {
    final dirs = widget.directions;
    double free(double v, AxisDirection neg, AxisDirection pos) => (v < 0 && dirs.contains(neg)) || (v > 0 && dirs.contains(pos)) ? v : _resist(v);
    return _axis == Axis.horizontal ? Offset(free(d.dx, AxisDirection.left, AxisDirection.right), 0) : Offset(0, free(d.dy, AxisDirection.up, AxisDirection.down));
  }

  double _along(AxisDirection d, Offset v) => switch (d) {
        AxisDirection.up => -v.dy,
        AxisDirection.down => v.dy,
        AxisDirection.left => -v.dx,
        AxisDirection.right => v.dx,
      };

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (e) {
          _start = e.position;
          _axis = null;
          _dead = false;
          _samples
            ..clear()
            ..add((e.position, e.timeStamp));
        },
        onPointerMove: (e) {
          final start = _start;
          if (start == null || _dead) return;
          final d = e.position - start;
          if (_axis == null) {
            if (d.distance < GlassToastMotion.slop) return;
            final axis = d.dx.abs() > d.dy.abs() ? Axis.horizontal : Axis.vertical;
            final allowed = widget.directions.any((x) => axisDirectionToAxis(x) == axis);
            if (!allowed) {
              _dead = true;
              return;
            }
            _axis = axis;
            widget.onStart();
          }
          _samples.add((e.position, e.timeStamp));
          if (_samples.length > 2) _samples.removeAt(0);
          widget.onMove(_offset(d));
        },
        onPointerUp: (e) => _end(e.position, false),
        onPointerCancel: (e) => _end(e.position, true),
        child: widget.child,
      );

  void _end(Offset at, bool canceled) {
    final start = _start;
    _start = null;
    if (start == null || _axis == null) return;
    final d = at - start;
    final x = _axis == Axis.horizontal ? Offset(d.dx, 0) : Offset(0, d.dy);
    AxisDirection? out;
    if (!canceled) {
      final (a, ta) = _samples.first;
      final (b, tb) = _samples.last;
      final ms = math.max(1, (tb - ta).inMicroseconds / 1000);
      final v = _axis == Axis.horizontal ? Offset((b.dx - a.dx) / ms, 0) : Offset(0, (b.dy - a.dy) / ms);
      for (final dir in widget.directions) {
        final distance = _along(dir, x), speed = _along(dir, v);
        if (distance >= GlassToastMotion.swipe || (distance > GlassToastMotion.slop && speed >= GlassToastMotion.flick)) {
          out = dir;
          break;
        }
      }
    }
    _axis = null;
    widget.onEnd(out);
  }
}

/// The toast being drawn, for its parts.
class _ToastScope extends InheritedWidget {
  const _ToastScope({required this.toast, required this.toasts, required super.child});
  final GlassToastData toast;
  final GlassToasts toasts;

  static _ToastScope of(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<_ToastScope>();
    assert(s != null, 'GlassToast and its parts render inside a GlassToaster.');
    return s!;
  }

  @override
  bool updateShouldNotify(_ToastScope old) => old.toast != toast;
}

class _Toast extends StatefulWidget {
  const _Toast({
    required this.slot,
    required this.front,
    required this.open,
    required this.width,
    required this.tint,
    required this.blur,
    required this.optics,
    required this.builder,
    required this.toasts,
    required this.onMeasured,
    required this.touch,
  });
  final _Slot slot;
  final bool front, open, touch;
  final double width, tint, blur;
  final GlassOptics optics;
  final Widget Function(BuildContext, GlassToastData)? builder;
  final GlassToasts toasts;
  final ValueChanged<double> onMeasured;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> {
  bool _hover = false, _focus = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.slot;
    final data = s.data;
    // The corner button shows under the pointer or the keyboard, always on a touch screen; behind
    // the newest only in a list; never once the toast is leaving.
    final corner = !s.leaving && (widget.front || widget.open) && (_hover || _focus || widget.touch);
    final content = Opacity(
      opacity: s.content.x.clamp(0.0, 1.0),
      child: s.blur.x > 0.05
          ? ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: s.blur.x, sigmaY: s.blur.x), child: _body(context, data))
          : _body(context, data),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (f) => setState(() => _focus = f && FocusManager.instance.highlightMode == FocusHighlightMode.traditional),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: SizedBox(
            width: widget.width,
            height: math.max(0, s.height.x),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: GlassCard(
                    tint: widget.tint,
                    blur: widget.blur,
                    optics: widget.optics,
                    borderRadius: const BorderRadius.all(Radius.circular(22)),
                    shadows: _shadow,
                    child: _Cut(onNatural: widget.onMeasured, child: _ToastScope(toast: data, toasts: widget.toasts, child: content)),
                  ),
                ),
                Positioned(
                  left: -6,
                  top: -6,
                  child: IgnorePointer(
                    ignoring: !corner,
                    child: ExcludeFocus(
                      excluding: !corner,
                      child: AnimatedOpacity(
                        opacity: corner ? 1 : 0,
                        duration: s.leaving ? Duration.zero : const Duration(milliseconds: 150),
                        child: _Corner(onPressed: () => widget.toasts._close(data.id, 'close')),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, GlassToastData data) {
    final own = widget.builder;
    if (own != null) return Builder(builder: (context) => own(context, data));
    return GlassToast(
      child: Row(
        spacing: 12,
        children: [
          const Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, spacing: 2, children: [GlassToastTitle(), GlassToastDescription()]),
            ),
          ),
          if (data.cancel != null) const GlassToastClose(),
          if (data.action != null) const GlassToastAction(),
        ],
      ),
    );
  }
}

/// Lays its child out at its own height and tells [onNatural]; is as tall as it is given, and
/// cuts the child there (a toast behind the newest is as tall as the newest).
class _Cut extends SingleChildRenderObjectWidget {
  const _Cut({required this.onNatural, required super.child});
  final ValueChanged<double> onNatural;

  @override
  _RenderCut createRenderObject(BuildContext context) => _RenderCut(onNatural);

  @override
  void updateRenderObject(BuildContext context, _RenderCut r) => r.onNatural = onNatural;
}

class _RenderCut extends RenderProxyBox {
  _RenderCut(this.onNatural);
  ValueChanged<double> onNatural;
  final _clip = LayerHandle<ClipRRectLayer>();

  @override
  void performLayout() {
    final c = child!;
    c.layout(BoxConstraints(minWidth: constraints.maxWidth, maxWidth: constraints.maxWidth), parentUsesSize: true);
    onNatural(c.size.height);
    size = constraints.constrain(Size(constraints.maxWidth, constraints.hasBoundedHeight ? constraints.maxHeight : c.size.height));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _clip.layer = context.pushClipRRect(needsCompositing, offset, Offset.zero & size, RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(22)), super.paint, oldLayer: _clip.layer);
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}

/// A phone or tablet with no mouse seen yet: the corner close shows without a hover.
bool get _touchFirst => switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => true,
      _ => false,
    };

/// The close button in a toast's corner, as a notification has it: a 22 px white disc.
class _Corner extends StatefulWidget {
  const _Corner({required this.onPressed});
  final VoidCallback onPressed;

  @override
  State<_Corner> createState() => _CornerState();
}

class _CornerState extends State<_Corner> {
  bool _down = false, _hover = false;

  @override
  Widget build(BuildContext context) {
    // (It sits on the toast's corner, outside its glass: the page's tone where there is no glass's.)
    final dark = (GlassTone.of(context) ?? (ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark ? GlassTone.dark : GlassTone.light)) == GlassTone.dark;
    return Semantics(
      container: true,
      button: true,
      label: 'Close',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: widget.onPressed,
          child: AnimatedScale(
            scale: _down ? 0.92 : 1,
            duration: const Duration(milliseconds: 150),
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF262626) : Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: dark ? const Color(0x33FFFFFF) : const Color(0x1F000000), spreadRadius: 0.5),
                  BoxShadow(color: dark ? const Color(0x4D000000) : const Color(0x1F000000), offset: const Offset(0, 2), blurRadius: 6),
                ],
              ),
              alignment: Alignment.center,
              child: _Mark(
                const [
                  [Offset(6, 6), Offset(18, 18)],
                  [Offset(18, 6), Offset(6, 18)],
                ],
                size: 10,
                stroke: 2.75,
                color: dark ? (_hover ? Colors.white : const Color(0xFFD4D4D4)) : (_hover ? const Color(0xFF171717) : const Color(0xFF525252)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A stroked mark in a 24 px box.
class _Mark extends StatelessWidget {
  const _Mark(this.lines, {required this.size, required this.stroke, this.color, this.circle, this.circleOpacity = 1, this.closed = false});
  final List<List<Offset>> lines;
  final double size, stroke;
  final Color? color;
  final double? circle;
  final double circleOpacity;
  final bool closed;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _MarkPainter(lines, stroke, color ?? IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717), circle, circleOpacity, closed),
      );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.lines, this.stroke, this.color, this.circle, this.circleOpacity, this.closed);
  final List<List<Offset>> lines;
  final double stroke;
  final Color color;
  final double? circle;
  final double circleOpacity;
  final bool closed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (circle != null) canvas.drawCircle(const Offset(12, 12), circle!, Paint.from(p)..color = color.withValues(alpha: color.a * circleOpacity));
    for (final (i, l) in lines.indexed) {
      // A closed first line is the warning's triangle, drawn at the circle's opacity.
      final paint = closed && i == 0 ? (Paint.from(p)..color = color.withValues(alpha: color.a * circleOpacity)) : p;
      canvas.drawPath(Path()..addPolygon(l, closed && i == 0), paint);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color || !identical(old.lines, lines) || old.stroke != stroke;
}

/// One toast: its pane's content row, 16 px in at the start and 12 at the end and the top and
/// bottom, its parts 12 apart. [icon] stands before the text in place of the type's icon (an
/// avatar); null with [noIcon]: nothing. Its parts read the toast they are in.
class GlassToast extends StatelessWidget {
  const GlassToast({super.key, required this.child, this.icon, this.noIcon = false});
  final Widget child;
  final Widget? icon;
  final bool noIcon;

  @override
  Widget build(BuildContext context) {
    final toast = _ToastScope.of(context).toast;
    final mark = noIcon ? null : icon ?? (toast.type == GlassToastType.plain ? null : _TypeIcon(toast.type));
    return DefaultTextStyle.merge(
      style: const TextStyle(fontSize: 14, height: 1.375, leadingDistribution: TextLeadingDistribution.even),
      child: Padding(
        // (16 in, 12 at the end and above and below, inside the pane's 1 px border.)
        padding: const EdgeInsetsDirectional.fromSTEB(17, 13, 13, 13),
        child: Row(spacing: 12, children: [?mark, Expanded(child: child)]),
      ),
    );
  }
}

/// The toast's title: its `title`, semibold, when it has no [text] of its own.
class GlassToastTitle extends StatelessWidget {
  const GlassToastTitle({super.key, this.text});
  final String? text;

  @override
  Widget build(BuildContext context) {
    final t = text ?? _ToastScope.of(context).toast.title;
    if (t == null) return const SizedBox.shrink();
    return Text(t, style: const TextStyle(fontWeight: FontWeight.w600));
  }
}

/// More detail under the title, at 70%.
class GlassToastDescription extends StatelessWidget {
  const GlassToastDescription({super.key, this.text});
  final String? text;

  @override
  Widget build(BuildContext context) {
    final t = text ?? _ToastScope.of(context).toast.description;
    if (t == null) return const SizedBox.shrink();
    return Opacity(opacity: 0.7, child: Text(t));
  }
}

/// The toast's action, like Undo: a 32 px soft pill in the toast's own tone (its ink at 10%,
/// 15% under the pointer). A Future from it keeps the toast open and the button pending.
class GlassToastAction extends StatelessWidget {
  const GlassToastAction({super.key, this.child, this.onAction});
  final Widget? child;
  final FutureOr<void> Function()? onAction;

  @override
  Widget build(BuildContext context) {
    final scope = _ToastScope.of(context);
    final a = scope.toast.action;
    if (a == null && child == null) return const SizedBox.shrink();
    return _ToastButton(
      soft: true,
      onPressed: () => (onAction ?? a?.onAction)?.call(),
      close: () => scope.toasts._close(scope.toast.id, 'action'),
      child: child ?? Text(a!.label),
    );
  }
}

/// A button that closes the toast, as plain text at 70% beside the action (Dismiss, Got it).
class GlassToastClose extends StatelessWidget {
  const GlassToastClose({super.key, this.child, this.onPressed});
  final Widget? child;
  final FutureOr<void> Function()? onPressed;

  @override
  Widget build(BuildContext context) {
    final scope = _ToastScope.of(context);
    final c = scope.toast.cancel;
    return _ToastButton(
      soft: false,
      onPressed: () => (onPressed ?? c?.onAction)?.call(),
      close: () => scope.toasts._close(scope.toast.id, 'close'),
      child: child ?? Text(c?.label ?? 'Dismiss'),
    );
  }
}

class _ToastButton extends StatefulWidget {
  const _ToastButton({required this.soft, required this.onPressed, required this.close, required this.child});
  final bool soft;
  final FutureOr<void> Function() onPressed;
  final VoidCallback close;
  final Widget child;

  @override
  State<_ToastButton> createState() => _ToastButtonState();
}

class _ToastButtonState extends State<_ToastButton> {
  bool _hover = false, _down = false, _pending = false, _ring = false;

  Future<void> _go() async {
    if (_pending) return;
    final r = widget.onPressed();
    if (r is Future) {
      setState(() => _pending = true);
      try {
        await r;
      } finally {
        if (mounted) setState(() => _pending = false);
      }
    }
    widget.close();
  }

  @override
  Widget build(BuildContext context) {
    final ink = DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717);
    return Focus(
      onFocusChange: (f) => setState(() => _ring = f && FocusManager.instance.highlightMode == FocusHighlightMode.traditional),
      onKeyEvent: (node, e) {
        if (e is KeyDownEvent && (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.space)) {
          _go();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Semantics(
        button: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTapDown: (_) => setState(() => _down = true),
            onTapCancel: () => setState(() => _down = false),
            onTapUp: (_) => setState(() => _down = false),
            onTap: _go,
            child: AnimatedScale(
              scale: _down ? 0.97 : 1,
              duration: const Duration(milliseconds: 150),
              child: AnimatedOpacity(
                opacity: _pending ? 0.6 : (widget.soft ? 1 : (_hover ? 1 : 0.7)),
                duration: const Duration(milliseconds: 150),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 32,
                  margin: widget.soft ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: -6),
                  padding: EdgeInsets.symmetric(horizontal: widget.soft ? 14 : 10),
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: widget.soft ? ink.withValues(alpha: ink.a * (_hover ? 0.15 : 0.1)) : const Color(0x00000000),
                    shape: StadiumBorder(side: _ring ? const BorderSide(color: Color(0xFF3291FF), width: 2, strokeAlign: 3) : BorderSide.none),
                  ),
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1),
                    maxLines: 1,
                    softWrap: false,
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The icon of a toast's type, 20 px; a plain toast has none.
class _TypeIcon extends StatefulWidget {
  const _TypeIcon(this.type);
  final GlassToastType type;

  @override
  State<_TypeIcon> createState() => _TypeIconState();
}

class _TypeIconState extends State<_TypeIcon> with SingleTickerProviderStateMixin {
  AnimationController? _spin;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _turn();
  }

  @override
  void didUpdateWidget(_TypeIcon old) {
    super.didUpdateWidget(old);
    _turn();
  }

  void _turn() {
    final spin = widget.type == GlassToastType.loading && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (spin && _spin == null) {
      _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 800))..repeat();
    } else if (!spin && _spin != null) {
      _spin!.dispose();
      _spin = null;
    }
  }

  @override
  void dispose() {
    _spin?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const size = 20.0, stroke = 2.0;
    switch (widget.type) {
      case GlassToastType.plain:
        return const SizedBox.shrink();
      case GlassToastType.success:
        return const _Mark([
          [Offset(8, 12.5), Offset(10.75, 15.25), Offset(16, 9.5)],
        ], size: size, stroke: stroke, circle: 9, circleOpacity: 0.35);
      case GlassToastType.info:
        return const _Mark([
          [Offset(12, 11), Offset(12, 16.5)],
          [Offset(12, 7.75), Offset(12, 7.76)],
        ], size: size, stroke: stroke, circle: 9, circleOpacity: 0.35);
      case GlassToastType.warning:
        return const _Mark([
          [Offset(12, 4.5), Offset(20.5, 19), Offset(3.5, 19)],
          [Offset(12, 10.5), Offset(12, 14.25)],
          [Offset(12, 16.9), Offset(12, 16.91)],
        ], size: size, stroke: stroke, circleOpacity: 0.35, closed: true);
      case GlassToastType.error:
        return const _Mark([
          [Offset(9, 9), Offset(15, 15)],
          [Offset(15, 9), Offset(9, 15)],
        ], size: size, stroke: stroke, circle: 9, circleOpacity: 0.35);
      case GlassToastType.loading:
        final mark = CustomPaint(size: const Size.square(size), painter: _Spinner(IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717)));
        final spin = _spin;
        return spin == null ? mark : RotationTransition(turns: spin, child: mark);
    }
  }
}

class _Spinner extends CustomPainter {
  _Spinner(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(const Offset(12, 12), 9, p..color = color.withValues(alpha: color.a * 0.2));
    canvas.drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 9), -math.pi / 2, math.pi / 2, false, p..color = color);
  }

  @override
  bool shouldRepaint(_Spinner old) => old.color != color;
}

/// The header of an open list, as a notification centre has it: the list's name, a button that
/// folds the list back into a pile, and one that clears it. The clear button is a cross until the
/// pointer is on it; then it opens into its word, and the other folds into an arrow. Its row only
/// frosts the page behind it, in four layers each more blurred and begun a step further in.
class _Header extends StatelessWidget {
  const _Header({
    required this.shown,
    required this.side,
    required this.lift,
    required this.title,
    required this.less,
    required this.clear,
    required this.blur,
    required this.clearing,
    required this.onClearing,
    required this.onLess,
    required this.onClear,
  });
  final bool shown, clearing;
  final GlassToastSide side;
  final double lift, blur;
  final String? title, less;
  final String clear;
  final ValueChanged<bool> onClearing;
  final VoidCallback onLess, onClear;

  /// The frost: 40 px past the row on either side, 50 above, 40 below; growing to twice the
  /// toasts' blur 143 px in from the sides and 120 from the top, in four layers.
  static const _x = 40.0, _top = 50.0, _bottom = 40.0, _rampX = 143.0, _rampTop = 120.0, _layers = 4, _peak = 2.0;

  @override
  Widget build(BuildContext context) {
    final top = side == GlassToastSide.top;
    // The page's own ink: the header lies on the page, not on glass.
    final ink = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark ? Colors.white : const Color(0xFF171717);
    const squares = _layers * (_layers + 1) * (2 * _layers + 1) / 6;
    final most = math.max(0.0, blur * _peak);
    final frost = [
      for (var i = 0; i < _layers; i++)
        Positioned(
          left: _rampX * i / _layers,
          right: _rampX * i / _layers,
          top: _rampTop * i / _layers,
          bottom: 0,
          child: ClipRect(child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: most * (i + 1) / math.sqrt(squares) / 2, sigmaY: most * (i + 1) / math.sqrt(squares) / 2), child: const SizedBox.expand())),
        ),
    ];
    const chevronUp = [
      [Offset(6, 15), Offset(12, 9), Offset(18, 15)],
    ];
    const chevronDown = [
      [Offset(6, 9), Offset(12, 15), Offset(18, 9)],
    ];
    const cross = [
      [Offset(6, 6), Offset(18, 18)],
      [Offset(18, 6), Offset(6, 18)],
    ];
    return IgnorePointer(
      ignoring: !shown,
      child: ExcludeFocus(
        excluding: !shown,
        child: AnimatedSlide(
          offset: Offset(0, shown ? 0 : 8 / GlassToastMotion.row),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          child: Transform.translate(
            offset: Offset(0, top ? 0 : lift),
            child: AnimatedOpacity(
              opacity: shown ? 1 : 0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              child: SizedBox(
                height: GlassToastMotion.row,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(left: -_x, right: -_x, top: -_top, bottom: -_bottom, child: IgnorePointer(child: Stack(children: frost))),
                    Positioned.fill(
                      child: Padding(
                      padding: const EdgeInsetsDirectional.only(start: 16, end: 6),
                      child: Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            child: Text(title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink)),
                          ),
                          if (less != null)
                            GlassButton(
                              size: GlassButtonSize.sm,
                              tint: 1,
                              pull: false,
                              semanticLabel: less,
                              padding: clearing ? 10 : 14,
                              onPressed: onLess,
                              child: clearing ? _Mark(top ? chevronUp : chevronDown, size: 12, stroke: 2.5) : Text(less!),
                            ),
                          MouseRegion(
                            onEnter: (_) => onClearing(true),
                            onExit: (_) => onClearing(false),
                            child: GlassButton(
                              size: GlassButtonSize.sm,
                              tint: 1,
                              pull: false,
                              semanticLabel: clear,
                              padding: clearing ? 14 : 12,
                              onPressed: onClear,
                              child: clearing ? Text(clear) : const _Mark(cross, size: 12, stroke: 2.5),
                            ),
                          ),
                        ],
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
    );
  }
}
