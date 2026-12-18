import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show GestureBinding, kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'engine/constants.dart';
import 'engine/glass_lens.dart';
import 'engine/glass_program.dart';
import 'engine/pull.dart';
import 'engine/render_glass.dart';
import 'engine/spring.dart';
import 'glass_scope.dart';
import 'glass_swap.dart';
import 'glass_tempo.dart';
import 'glass_painted.dart';

/// How a popup's surface comes out of its control (glass-popup.tsx `GlassPopupOpening`).
enum GlassPopupOpening {
  /// It swells out of the control and holds on by a neck that thins and snaps; closing plays the
  /// same motion backwards (Select, Dropdown Menu).
  stretch,

  /// The control itself becomes the surface, which then lies over it (Popover).
  morph,

  /// The control's glass grows into the surface wherever it lies, and shrinks back (Menu).
  grow,
}

/// With [GlassPopupOpening.morph], which way the surface comes into place: from above (the
/// control is thrown down) or from below.
enum GlassPopupFrom { top, bottom }

/// The side of its control a surface lies on; it flips when there is no room.
enum GlassPopupSide { top, bottom, left, right }

/// Where a surface lines up along its control's side.
enum GlassPopupAlign { start, center, end }

/// With [GlassPopupOpening.morph]: the surface lies over its control, centred on it or edge on
/// edge with it, growing away from it.
enum GlassPopupOver { center, edge }

/// Opens and shuts a [GlassPopup]. Opened or shut [byKey], the surface is there or gone at once:
/// a key is pressed many times a day and motion would only make it feel slow.
class GlassPopupController extends ChangeNotifier {
  bool _open = false;
  bool _byKey = false;

  bool get isOpen => _open;

  void open({bool byKey = false}) => _set(true, byKey);
  void close({bool byKey = false}) => _set(false, byKey);
  void toggle({bool byKey = false}) => _set(!_open, byKey);

  void _set(bool open, bool byKey) {
    if (open == _open) return;
    _open = open;
    _byKey = byKey;
    notifyListeners();
  }
}

// The control is GlassButton's glass: its tint, no frost, its light and shadow.
const double _tint = 0.6;

/// The glass of everything that opens over the page (glass-popup.tsx `CARD`, the dialog's pane):
/// a 60% tint, white on a light page and black on a dark one, a 10.25 px frost letting 11% of
/// the sharp page through, a little heavier at the rim, 1.5 × as vivid, a bend close to the edge.
abstract final class GlassSurfaceGlass {
  static const tint = 0.6;
  static const darkTint = 0.6;
  static const blur = 10.25;
  static const frostMix = 0.89;
  static const frostEdge = 1.15;
  static const saturation = 1.5;
  static const bendCurve = 12.0;
  static const bendDepth = 0.7;

  /// The 0.3 px line at its edge: black at 8% on light glass, white at 79% on dark.
  static const lineAlpha = 0.08;
  static const lineDarkAlpha = 0.79;
  static const lineWidth = 0.3;
}

/// Under a control painted in its own colour, the surface's tint covers this much.
const double _filled = 0.92;
const double _triggerPad = 16;
const double _seamOverlap = 1;
const double _pad = 28;
const double _padBottom = 56;

/// Closing, a stretching surface's list is gone this long (s) after the close begins.
const double _listOut = 0.07;
const _attach = SpringSpec(28, 1);
const _letGo = SpringSpec(16, 1);

/// How far through the opening the near edge has crossed the gap.
const double _nearEdge = 0.3;

/// Once the popup is back inside it, the control swells as if hovered for this long (s).
const double _settle = 0.16;

/// A morphing control lights up as it takes its surface back: this much of a press.
const double _settleGlow = 0.7;

/// What a morphing popup's light does to the content on it: how much it brightens it.
/// What a morphing popup's light does to the content on it (CONTENT_GLOW): it brightens it
/// (`lift` × the light there) and leaves a soft white bloom around it (`bloom` px at most, its
/// alpha `alpha` × half the light, at most).
const double _contentLift = 0.55, _contentBloom = 7, _contentBloomAlpha = 0.65;

/// A morphing surface's content follows each side of the glass, at most this much off its even size.
const double _maxStretch = 1.06;

/// One frame of an opening, for closing by playing it backwards.
class _Frame {
  const _Frame(this.t, this.open, this.bridge, this.rc, this.reveal, this.snapped, this.cross, this.calm, this.drop);
  final double t, open, bridge, rc, reveal, cross, calm, drop;
  final bool snapped;
}

/// A press's light on the popup, from the control's centre (glass-popup.tsx `lit`).
class _Lit {
  const _Lit(this.x, this.y, this.r, this.amount, this.blob, this.spill);
  final double x, y, r, amount, blob, spill;
}

class _Body {
  const _Body(this.cx, this.cy, this.hx, this.hy);
  final double cx, cy, hx, hy;
}

class _Morphed {
  const _Morphed(this.cx, this.cy, this.hx, this.hy, this.r, this.zoomX, this.zoomY, this.list);
  final double cx, cy, hx, hy, r, zoomX, zoomY;
  final Rect? list;
}

class _Grown {
  const _Grown(this.cx, this.cy, this.hx, this.hy, this.r, this.list);
  final double cx, cy, hx, hy, r;
  final Rect? list;
}

/// Everything both canvases need for one frame, in page px (glass-popup.tsx `measure`).
class _Shape {
  _Shape({
    required this.a,
    required this.c,
    required this.sc,
    required this.seam,
    required this.body,
    required this.blob,
    required this.t,
    required this.card,
    required this.out,
    required this.swayY,
    required this.swaySx,
    required this.swaySy,
    required this.ride,
    required this.lit,
    required this.morph,
    required this.grow,
    required this.onPanel,
    required this.parted,
  });
  final Rect a;
  final Rect? c;
  final double sc;
  final Rect seam;
  final _Body body;
  final GlassBlob? blob;
  final double t, card, out, swayY, swaySx, swaySy, ride;
  final _Lit? lit;
  final _Morphed? morph;
  final _Grown? grow;
  final bool onPanel, parted;
}

/// What a popup tells what is inside its surface: how far its items have come in, its tone,
/// and how to light it and shut it.
class GlassPopupScope extends InheritedWidget {
  const GlassPopupScope({
    super.key,
    required super.child,
    required this.items,
    required this.out,
    required this.dark,
    required this.ink,
    required this.onPick,
    required this.onClose,
    required this.focusIndex,
    required this.moving,
    required this.onItem,
  });

  /// Seconds since the first item started coming in (99: all in).
  final double items;

  /// The list's opacity (0–1).
  final double out;

  /// The glass reads as dark: light text on it.
  final bool dark;

  /// The surface's text colour.
  final Color ink;

  /// Lights the surface where a choice is pressed (global px).
  final void Function(Offset global) onPick;

  /// Shuts the popup ([byKey]: at once).
  final void Function({bool byKey}) onClose;

  /// The item that takes the focus as the popup opens (null: the first).
  final int? focusIndex;

  /// The surface is still on its way: its items do not answer the pointer's hover yet.
  final bool moving;

  /// An item tells the popup its focus node as it comes ([node]) and goes (null), so the popup
  /// can give the focus to the right one as it opens.
  final void Function(int index, FocusNode? node) onItem;

  static GlassPopupScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<GlassPopupScope>();

  /// How far item [index] has come in (0–1): it fades up and rises 6 px into place.
  double revealOf(int index) =>
      clamp01((items - index * Gooey.itemsGap) / math.max(Gooey.itemsFade, 0.01));

  @override
  bool updateShouldNotify(GlassPopupScope old) =>
      old.items != items || old.out != out || old.dark != dark || old.ink != ink || old.focusIndex != focusIndex || old.moving != moving;
}

/// The label of a morphing control: the moment its surface is back in, it comes back letter by
/// letter, out of a blur and the dark (glass-popup.tsx `GlassPopupText`).
class GlassPopupText extends StatelessWidget {
  const GlassPopupText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => GlassPopupLabel(child: Text(text, style: style));
}

/// Any part of a morphing control's label (an icon): it comes back with the glass, a [Text]
/// letter by letter, anything else in one piece out of a soft blur.
class GlassPopupLabel extends StatelessWidget {
  const GlassPopupLabel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final turn = _LabelTurn.of(context);
    return GlassSwap(turn: turn?.turn, tempo: turn?.tempo, child: child);
  }
}

class _LabelTurn extends InheritedWidget {
  const _LabelTurn({required super.child, required this.turn, required this.tempo});
  final int turn;
  final GlassTempo tempo;
  static _LabelTurn? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_LabelTurn>();
  @override
  bool updateShouldNotify(_LabelTurn old) => old.turn != turn || old.tempo != tempo;
}

/// A surface that opens out of its control as one body of liquid glass (glass-popup.tsx): the
/// building block of Select, Dropdown Menu, Popover and Menu. [trigger] is the control's content,
/// laid out at its own size over the control's glass; [content] is the surface's, laid out in the
/// app's overlay against the control ([side], [align], [sideOffset], [over]) inside
/// [contentPadding], and given a [GlassPopupScope]. Put each choice in a [GlassPopupItem].
///
/// Shut, the control is a button: it swells under the pointer and grows when pressed, and the
/// surface opens when the press is let go on it. A press outside, Escape or Tab shut it.
class GlassPopup extends StatefulWidget {
  const GlassPopup({
    super.key,
    required this.controller,
    required this.trigger,
    required this.content,
    this.opening = GlassPopupOpening.stretch,
    this.from = GlassPopupFrom.top,
    this.matchWidth = false,
    this.side = GlassPopupSide.bottom,
    this.align = GlassPopupAlign.center,
    this.sideOffset = 12,
    this.over,
    this.contentPadding = const EdgeInsets.all(6),
    this.contentRadius = 24,
    this.contentWidth,
    this.contentMinWidth = 0,
    this.contentMaxHeight,
    this.itemCount = 0,
    this.focusIndex,
    this.focusItemOnPointer = true,
    this.tabCloses = true,
    this.fill,
    this.enabled = true,
    this.tempo,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
  });

  final GlassPopupController controller;
  final Widget trigger;
  final Widget content;
  final GlassPopupOpening opening;
  final GlassPopupFrom from;

  /// The surface is exactly as wide as its control.
  final bool matchWidth;
  final GlassPopupSide side;
  final GlassPopupAlign align;
  final double sideOffset;

  /// With [GlassPopupOpening.morph]: the surface lies over its control (left out: beside it).
  final GlassPopupOver? over;
  final EdgeInsets contentPadding;

  /// The surface's corners (px).
  final double contentRadius;
  final double? contentWidth;
  final double contentMinWidth;
  final double? contentMaxHeight;

  /// How many items come in one after another (a stretching surface's queue).
  final int itemCount;

  /// The item that takes the focus as the popup opens (null: the first).
  final int? focusIndex;

  /// Opened by a pointer, the surface's item ([focusIndex]) takes the focus and lights, as a
  /// select's does; false: the surface itself does, as a menu's, and an item lights once the
  /// pointer moves onto it or a key moves to it. Opened by a key an item always takes it.
  final bool focusItemOnPointer;

  /// Tab shuts it, as a list's does; false: Tab moves among the surface's controls (a popover's).
  final bool tabCloses;

  /// A control painted in its own colour: the glass takes it whole, and the surface follows it.
  final Color? fill;
  final bool enabled;

  /// Left out: the app's ([GlassTempo.app]).
  final GlassTempo? tempo;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;

  /// Where the popup at [context] (its own element) has got to, for tests: how far open, how
  /// strong the bridge, whether the two bodies are joined or parted, the list's opacity, whether
  /// the surface is in the overlay and where it was placed (overlay px).
  @visibleForTesting
  static ({double open, double bridge, bool joined, bool parted, double out, bool showing, Rect? surface}) debugMotionOf(BuildContext context) {
    final state = (context as StatefulElement).state as _GlassPopupState;
    return (
      open: state._open.x,
      bridge: state._bridge.x,
      joined: state._joined,
      parted: state._shape?.parted ?? false,
      out: state._out,
      showing: state._portal.isShowing,
      surface: state._c,
    );
  }

  @override
  State<GlassPopup> createState() => _GlassPopupState();
}

class _GlassPopupState extends State<GlassPopup> with SingleTickerProviderStateMixin {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  final _surfaceFocus = FocusScopeNode(debugLabel: 'GlassPopup surface');

  // The control's content and the surface's keep their state (a focus, a label coming back
  // letter by letter) while what wraps them changes from frame to frame.
  final _triggerKey = GlobalKey(debugLabel: 'GlassPopup trigger');
  final _contentKey = GlobalKey(debugLabel: 'GlassPopup content');

  bool get _morphs => widget.opening == GlassPopupOpening.morph;
  bool get _grows => widget.opening == GlassPopupOpening.grow;
  double get _way => widget.from == GlassPopupFrom.bottom ? -1 : 1;
  bool get _quick => (widget.tempo ?? GlassTempo.app.value) == GlassTempo.quick;
  bool get _isOpen => widget.controller.isOpen;

  // The physics (glass-popup.tsx `createMorph`).
  final _open = Spring(), _bridge = Spring(), _recoil = Spring(), _cross = Spring(), _calm = Spring(), _drop = Spring();
  double _waited = 0, _lingered = 0;
  bool _landed = false;
  final _swPress = Spring(), _swX = Spring(), _swY = Spring(), _swScale = Spring(1);

  /// Shut, the control is a button: a pointer that holds it pulls it after itself (PULL), and
  /// the surface opens from wherever the pull has it.
  final _pull = GlassPull();
  final _glow = Spring(), _glowSpread = Spring();
  Offset _glowAt = Offset.zero;
  double _glowHold = 0, _glowLevel = 0, _glowSmall = 0;
  bool _glowWide = false, _glowList = false;
  final _shine = Spring();
  Offset? _shineAt;
  bool _shineHeld = false;
  double _pointerMix = 0;
  bool _hovered = false, _pressed = false;
  bool _wasOpen = false;
  double _settleLeft = 0;
  bool _wasShut = true;
  bool _moving = false, _joined = false, _wasJoined = false, _pushed = false, _snapped = false;
  List<_Frame> _rec = [];
  double _recT = 0;
  double? _rewind;
  bool _rebounding = false;
  bool _panelDrawn = false;
  double _dir = 1;
  double _reveal = 0, _out = 0;
  int _labelTurn = 0;

  // Colours (glass-popup.tsx `readColours`).
  Rgb _surface = (r: 1, g: 1, b: 1), _tintRgb = (r: 1, g: 1, b: 1), _cardTint = (r: 1, g: 1, b: 1);
  double _cover = _tint, _cardCover = GlassSurfaceGlass.tint;
  bool _lightTone = true;

  // Where things are: the control's size and place on screen, and the surface's box once placed.
  Size? _size;
  Offset _ref = Offset.zero;
  Rect? _c;
  bool _mounted = false;
  _Shape? _shape;
  GlassScopeData? _scope;
  int? _pointer;

  /// The control has the focus from the keyboard (Tab, or a popup shut by a key): its ring shows.
  bool _keyFocus = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    if (GlassProgram.program == null) {
      GlassProgram.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = GlassScope.maybeOf(context);
    if (scope?.pointer != _scope?.pointer) {
      _scope?.pointer.removeListener(_wake);
      scope?.pointer.addListener(_wake);
    }
    _scope = scope;
  }

  @override
  void didUpdateWidget(GlassPopup old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
    if (!widget.enabled && _isOpen) widget.controller.close(byKey: true);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _scope?.pointer.removeListener(_wake);
    _unfollowBarrierPress();
    _ticker.dispose();
    _ownFocus?.dispose();
    _surfaceFocus.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (_isOpen) {
      _mounted = true;
      _locate();
      if (!_portal.isShowing) _portal.show();
      _focusSurface();
    } else if (_surfaceFocus.hasFocus) {
      _keyFocus = widget.controller._byKey;
      _focus.requestFocus();
    }
    _wake();
    setState(() {});
  }

  void _wake() {
    if (!mounted || _ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  /// The control's top-left in the overlay's space.
  void _locate() {
    final box = context.findRenderObject() as RenderBox?;
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;
    _ref = overlay != null && overlay.attached ? box.localToGlobal(Offset.zero, ancestor: overlay) : box.localToGlobal(Offset.zero);
  }

  /// The popup leaves: the glass is back inside the control.
  void _release() {
    if (_isOpen) return;
    _mounted = false;
    _c = null;
    _panelDrawn = false;
    if (_portal.isShowing) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_mounted && _portal.isShowing) _portal.hide();
      });
    }
  }

  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _tick(Duration now) {
    final dt = GlassStats.frameDt(_last, now);
    _last = now;
    final open = _isOpen;
    // Turned by a key: this one frame puts everything where it ends.
    final snap = _reduced || (open != _wasOpen && widget.controller._byKey);
    _wasOpen = open;
    final morphing = _advance(dt, snap);
    final swelling = _stepSwell(dt, snap) | _stepPull(dt, snap);
    final shining = _stepShine(dt, snap);
    final pointerTarget = _scope?.pointer.value != null ? 1.0 : 0.0;
    _pointerMix = _reduced ? pointerTarget : _pointerMix + (pointerTarget - _pointerMix) * math.min(1, dt * 6);
    if ((_pointerMix - pointerTarget).abs() < 0.002) _pointerMix = pointerTarget;
    if (open) _locate();
    setState(() {});
    if (!morphing && !swelling && !shining && _pointerMix == pointerTarget) _ticker.stop();
  }

  // ---------------------------------------------------------------- light

  GlowTune _glowTune() {
    final wide = _morphs ? GlowTune.morph : GlowTune.regular;
    final small = _morphs ? GlowTune.morphSmall : GlowTune.small;
    return GlowTune.between(wide, small, _glowSmall);
  }

  static double _smallness(double w, double h) => 1 - smooth(2, 2.4, w / math.max(h, 1));

  /// Light at [page] (page px), or at the control's centre (glass-popup.tsx `light`).
  void _light([Offset? page, double gain = 1, bool inList = false, bool? wideArg]) {
    var wide = wideArg ?? (!inList && !_isOpen);
    final size = _size;
    if (size == null || (_grows && inList)) return;
    if (_grows) wide = false;
    final a = _ref & size;
    if (_glow.x < 0.08) _glowSpread.snap(0);
    final reach = inList ? double.infinity : 0.5;
    _glowAt = Offset(
      page == null ? 0 : (page.dx - a.center.dx).clamp(-a.width * reach, a.width * reach),
      page == null ? 0 : (page.dy - a.center.dy).clamp(-a.height * reach, a.height * reach),
    );
    _glowSmall = _smallness(size.width, size.height);
    final tune = _glowTune();
    _glowLevel = math.min(math.max(_glow.x, 0) + gain * (inList ? tune.select : 1), tune.stack);
    _glowWide = wide;
    _glowList = inList;
    _glowHold = tune.hold;
  }

  bool _stepGlow(double dt) {
    final opening = _glowWide && _isOpen;
    final tune = _glowTune();
    final on = opening ? _open.x < tune.coverUntil : _pressed || _glowHold > 0;
    _glowHold = math.max(0, _glowHold - dt);
    final a = _glow.step(on ? _glowLevel : 0, SpringSpec(on ? tune.riseSpeed : (opening ? tune.coverFadeSpeed : tune.fadeSpeed), 1), dt);
    final b = _glowSpread.step(on || _glow.x > 0.004 ? 1 : 0, SpringSpec(tune.spreadSpeed, 1), dt);
    return _glowHold > 0 || a || (b && _glow.x > 0.004);
  }

  /// The engine's light of a press on a surface (LIGHT): it rises while held and fades once let go.
  bool _stepShine(double dt, bool still) {
    if (still) {
      _shine.snap(_shineHeld ? PressLight.press : 0);
      return false;
    }
    final held = _shineHeld;
    return _shine.step(
      held ? PressLight.press : 0,
      held ? SpringSpec(2 * math.pi / PressLight.rise, clamp01(1 - PressLight.riseBounce, 0.05, 1)) : SpringSpec(2 * math.pi / PressLight.fade, 1),
      dt,
    );
  }

  double _maxScale() => 1 + (2 * Swell.maxGrowPx) / math.max(_size?.width ?? 1, 1);

  /// Hover swells the control and a press grows it; an open popup holds it still.
  bool _stepSwell(double dt, bool still) {
    final shut = !_isOpen && _open.x < 0.004;
    if (still) {
      _swPress.snap(0);
      _swX.snap(0);
      _swY.snap(0);
      _swScale.snap(1);
      _glow.snap(0);
      _glowSpread.snap(0);
      _glowHold = 0;
      _settleLeft = 0;
      _wasShut = shut;
      return false;
    }
    if (shut && !_wasShut) {
      if (!(_morphs && Morph.closeSoft > 0.5)) _settleLeft = _settle;
      if (_morphs && Morph.closeSoft <= 0.5 && _glow.x < _settleGlow) _light(null, _settleGlow - math.max(_glow.x, 0), false, false);
      // The label comes back letter by letter, at once.
      if (_morphs) _labelTurn++;
    }
    _wasShut = shut;
    final greeting = _settleLeft > 0;
    _settleLeft = math.max(0, _settleLeft - dt);
    final hov = (_hovered || greeting) && shut ? 1.0 : 0.0;
    final down = _pressed && shut;
    final target = down ? math.min(Swell.pressScale, _maxScale()) : hov > 0 ? math.min(Swell.hoverScale, _maxScale()) : 1.0;
    final a = _swPress.step(down ? 1 : 0, Springs.press, dt);
    final b = _swX.step(hov, Springs.hoverX, dt);
    final c = _swY.step(hov, Springs.hoverY, dt);
    final d = _swScale.step(target, Springs.press, dt);
    final e = _stepGlow(dt);
    return a || b || c || d || e || greeting;
  }

  /// Where the control rests on screen (its centre, without the pull).
  Offset? _restCentre() {
    final size = _size;
    return size == null ? null : glassOnScreen(context.findRenderObject(), size.center(Offset.zero));
  }

  /// The pull on the shut control (glass-popup.tsx: `triggerView.pull = shut`): open, its glass
  /// is the surface's, and the pull lets go of it.
  bool _stepPull(double dt, bool still) {
    if (still) return _pull.reset();
    if (_isOpen) _pull.release();
    final size = _size;
    if (size == null) return false;
    return _pull.step(dt, size.width, size.height, _pull.pointer != null ? _restCentre() : null);
  }

  // ---------------------------------------------------------------- the list

  bool _stepItems(double goal, double dt, bool still, [double? fixed]) {
    if (_grows) {
      final follows = still ? goal : smooth(MenuGrow.contentFrom, math.max(MenuGrow.contentTo, MenuGrow.contentFrom + 0.01), clamp01(_open.x));
      _out = !still && goal == 0 ? math.min(follows, math.max(0.0, _out - dt / math.max(MenuGrow.closeFade, 0.01))) : follows;
      _reveal = _out > 0 ? 99 : 0;
    } else if (_morphs) {
      final follows = still ? goal : smooth(0, math.max(Morph.contentFade, 0.01), clamp01(_calm.x));
      _out = !still && goal == 0 && Morph.closeSoft > 0.5 ? math.min(follows, math.max(0.0, _out - dt / math.max(Morph.closeFade, 0.01))) : follows;
      _reveal = _out > 0 ? 99 : 0;
    } else if (fixed != null) {
      _reveal = fixed;
      _out = math.max(0, _out - dt / _listOut);
    } else if (still) {
      _reveal = goal > 0 ? 99 : 0;
      _out = goal;
    } else if (goal > 0) {
      _out = 1;
      if (_open.x > Gooey.itemsAt) _reveal = math.min(_reveal + dt, 99);
    } else {
      _out = math.max(0, _out - dt / _listOut);
      if (_out == 0) _reveal = 0;
    }
    final count = math.max(widget.itemCount, 1);
    final arriving = !_morphs && !_grows && (goal > 0 || fixed != null) && _reveal < count * Gooey.itemsGap + Gooey.itemsFade;
    return _morphs || _grows ? false : goal > 0 ? arriving : _out > 0;
  }

  /// Seconds the items have had, capped where the last is all in.
  double get _itemsValue {
    if (_reveal == 0) return 0;
    final count = math.max(widget.itemCount, 1);
    return math.min(_reveal, count * Gooey.itemsGap + math.max(Gooey.itemsFade, 0.01));
  }

  // ---------------------------------------------------------------- the motion

  void _reboundNow() {
    if (!_morphs || Morph.closeSoft > 0.5) return;
    final c = _c, size = _size;
    if (size == null) return;
    final a = _ref & size;
    final from = c != null ? c.center.dy - a.center.dy : 0.0;
    _recoil.x = 0;
    _recoil.v = ((from < -4 ? 1 : -1) * Morph.kick * Morph.closeKick) / math.max(Morph.weight, 0.1);
    _rebounding = _recoil.v != 0;
  }

  bool _advance(double dtIn, bool still) {
    var dt = dtIn;
    final goal = _isOpen ? 1.0 : 0.0;
    final live = _c != null;
    if (still) {
      for (final s in [_open, _cross, _calm, _drop]) {
        s.snap(goal);
      }
      for (final s in [_bridge, _recoil]) {
        s.snap(0);
      }
      _rebounding = false;
      _stepItems(goal, dt, true);
      _rec = [];
      _rewind = null;
      if (goal == 0) _release();
      return _moving = false;
    }
    if (goal > 0 && _open.x == 0 && !_pushed) {
      // Opened without a press (the keyboard): the light starts at the control's centre.
      if (!_pressed && _glowHold == 0 && _glow.x < 0.08) _light(null, 1, false, true);
      _rec = [];
      _recT = 0;
    }
    if (_grows) {
      _pushed = goal > 0;
      if (goal > 0 && !live) return _moving = true;
      final spring = goal > 0
          ? SpringSpec(2 * math.pi / math.max(_quick ? QuickPace.menuOpen : MenuGrow.open, 0.05), 1 - clamp01(MenuGrow.openBounce, 0, 0.95))
          : SpringSpec(2 * math.pi / math.max(_quick ? QuickPace.menuClose : MenuGrow.close, 0.05), 1 - clamp01(MenuGrow.closeBounce, 0, 0.95));
      _moving = _open.step(goal, spring, dt);
      _stepItems(goal, dt, false);
      if (goal == 0 && _open.x <= 0.012 && _open.v.abs() <= 0.15) {
        _open.snap(0);
        if (!_landed) {
          _landed = true;
          _stepItems(0, dt, true);
          _release();
        }
        _moving = false;
      } else {
        _landed = false;
      }
      return _moving;
    }
    if (_quick) dt *= goal > 0 ? (_morphs ? QuickPace.morphOpen : QuickPace.stretchOpen) : (_morphs ? QuickPace.morphClose : QuickPace.stretchClose);
    if (goal > 0) {
      _lingered = 0;
      _rebounding = false;
    } else if (_morphs && _rewind == null && _open.x > 0.004 && _lingered < Morph.closeDelay) {
      _lingered += dt;
      return _moving = true;
    }
    final soft = _morphs && Morph.closeSoft > 0.5;
    if (goal == 0 && _rewind == null && _rec.length > 1 && _open.x > 0.004 && !soft) {
      // Closing is the opening played backwards: skip its settled tail.
      final shown = math.max(widget.itemCount, 1) * Gooey.itemsGap + Gooey.itemsFade;
      bool rested(_Frame f) => _morphs
          ? (f.open - 1).abs() < 0.012 && (f.cross - 1).abs() < 0.012 && f.calm > 0.95 && f.rc.abs() < 0.01 && f.drop > 0.995
          : f.open >= 0.995 && f.bridge <= 0.02 && f.reveal >= shown;
      var i = _rec.length - 1;
      while (i > 0 && rested(_rec[i])) {
        i--;
      }
      _rewind = _rec[math.min(i + 1, _rec.length - 1)].t;
    }
    if (goal > 0 && _rewind != null) {
      // Reopened on the way back: the opening carries on from this very frame.
      final at = _rewind!;
      _rec = _rec.where((f) => f.t <= at).toList();
      _recT = at;
      _rewind = null;
      for (final s in [_open, _cross, _calm, _bridge, _recoil]) {
        s.v = 0;
      }
      _pushed = _open.x > 0.02;
    }
    if (_rewind != null) {
      _rewind = _rewind! - dt * (_morphs ? Morph.closePace : Gooey.closeSpeed / math.max(Gooey.openSpeed, 0.1));
      if (_rewind! <= 0) {
        _rewind = null;
        _rec = [];
        for (final s in [_open, _cross, _calm, _drop, _bridge, _recoil]) {
          s.snap(0);
        }
        _pushed = _snapped = _wasJoined = false;
        _stepItems(0, dt, true);
        _reboundNow();
        _release();
        return _moving = _rebounding;
      }
      var j = _rec.length - 2;
      while (j > 0 && _rec[j].t > _rewind!) {
        j--;
      }
      final f0 = _rec[j], f1 = _rec[j + 1];
      final u = clamp01((_rewind! - f0.t) / math.max(f1.t - f0.t, 1e-4));
      _open.x = lerp(f0.open, f1.open, u);
      _bridge.x = lerp(f0.bridge, f1.bridge, u);
      _recoil.x = lerp(f0.rc, f1.rc, u);
      _cross.x = lerp(f0.cross, f1.cross, u);
      _calm.x = lerp(f0.calm, f1.calm, u);
      _drop.x = lerp(f0.drop, f1.drop, u);
      for (final s in [_open, _cross, _calm, _bridge, _recoil, _drop]) {
        s.v = 0;
      }
      _snapped = f0.snapped;
      _wasJoined = _joined;
      _stepItems(0, dt, false, lerp(f0.reveal, f1.reveal, u));
      return _moving = true;
    }
    if (_morphs) {
      final back = SpringSpec(soft ? Morph.closeSpeed : Morph.openSpeed * 1.5, 1);
      final heavy = math.max(Morph.weight, 0.1);
      if (goal > 0 && !_pushed) {
        _pushed = true;
        if (_open.x > 0.02) {
          _waited = math.max(Morph.openDelay, Morph.dropDelay);
        } else {
          _waited = 0;
          _recoil.v += Morph.kick / heavy;
        }
      }
      if (goal == 0) _pushed = false;
      final held = goal == 1 && _waited < Morph.openDelay;
      if (goal > 0) _waited += dt;
      final m1 = held || _open.step(goal, goal > 0 ? const SpringSpec(Morph.openSpeed, Morph.openDamping) : back, dt);
      final m2 = held || _cross.step(goal, goal > 0 ? const SpringSpec(Morph.crossSpeed, Morph.crossDamping) : back, dt);
      final m3 = held || _calm.step(goal, goal > 0 ? const SpringSpec(Morph.calmSpeed, 1) : back, dt);
      final falls = goal == 1 && _waited >= Morph.dropDelay;
      final m5 = (goal == 1 && !falls) ||
          _drop.step(falls ? 1 : goal, goal > 0 ? SpringSpec(Morph.dropSpeed, math.min(Morph.dropDamping, 1)) : back, dt);
      var m4 = _recoil.step(
        0,
        goal > 0 || _rebounding ? SpringSpec(Morph.swingSpeed / math.sqrt(heavy), math.min(Morph.swingDamping, 0.999)) : back,
        dt,
      );
      if (m4 && _recoil.x.abs() < 0.006 && _recoil.v.abs() < 0.02) {
        _recoil.snap(0);
        m4 = false;
      }
      _stepItems(goal, dt, false);
      if (goal == 0 && math.max(_open.x, math.max(_cross.x, _calm.x)) < 0.004) {
        if (_open.x != 0 || _cross.x != 0 || _calm.x != 0) {
          _reboundNow();
          m4 = _rebounding;
        }
        for (final s in [_open, _cross, _calm, _drop]) {
          s.snap(0);
        }
        if (!m4) {
          _recoil.snap(0);
          _rebounding = false;
        }
        if (_rebounding || !_landed) _release();
        _landed = !_rebounding;
        return _moving = _rebounding;
      }
      _landed = false;
      _moving = m1 || m2 || m3 || m4 || m5;
      if (goal > 0 && _moving && _rec.length < 1500) {
        _recT += dt;
        _rec.add(_Frame(_recT, _open.x, 0, _recoil.x, _reveal, false, _cross.x, _calm.x, _drop.x));
      }
      return _moving;
    }
    // The stretch.
    final weight = math.max(Gooey.weight, 0.1);
    final kick = Gooey.kick / weight;
    final m1 = _open.step(goal, goal > 0 ? const SpringSpec(Gooey.openSpeed, Gooey.openDamping) : const SpringSpec(Gooey.closeSpeed, 0.7), dt);
    final attached = live && (goal > 0 ? _open.x < Gooey.detachAt : true);
    final m2 = _bridge.step(attached ? 1 : 0, attached || goal == 0 ? _attach : (_snapped ? _letGo : const SpringSpec(Gooey.snapSpeed, 1)), dt);
    if (goal > 0 && !_pushed && _open.x > 0.02) {
      _pushed = true;
      _recoil.v += kick * 0.5;
    }
    if (goal == 0) _pushed = _snapped = false;
    if (_wasJoined && !_joined && goal > 0 && !_snapped) {
      _snapped = true;
      _recoil.v += kick;
    }
    if (!_wasJoined && _joined && goal == 0) _recoil.v += kick * 0.5;
    _wasJoined = _joined;
    var m3 = _recoil.step(0, SpringSpec(Gooey.recoilSpeed / math.sqrt(weight), math.min(Gooey.recoilDamping, 0.999)), dt);
    if (m3 && _recoil.x.abs() < 0.006 && _recoil.v.abs() < 0.02) {
      _recoil.snap(0);
      m3 = false;
    }
    final m4 = _stepItems(goal, dt, false);
    if (goal == 0 && _open.x < 0.004) _release();
    _moving = m1 || m2 || m3 || m4;
    if (goal > 0 && _moving && _rec.length < 1500) {
      _recT += dt;
      _rec.add(_Frame(_recT, _open.x, _bridge.x, _recoil.x, _reveal, _snapped, 0, 0, 0));
    }
    return _moving;
  }

  // ---------------------------------------------------------------- the shape

  void _readColours() {
    final page = GlassScope.surfaceOf(context);
    _surface = rgbOf(page);
    var light = luminanceOf(_surface) > 0.5;
    _tintRgb = light ? (r: 1, g: 1, b: 1) : (r: 0, g: 0, b: 0);
    _cover = _tint;
    _cardCover = light ? GlassSurfaceGlass.tint : GlassSurfaceGlass.darkTint;
    _cardTint = light ? (r: 1, g: 1, b: 1) : (r: 0, g: 0, b: 0);
    final fill = widget.fill;
    if (fill != null && fill.a > 0.02) {
      _tintRgb = rgbOf(fill);
      _cover = 1;
      _cardCover = _filled;
      _cardTint = _tintRgb;
      light = luminanceOf(_tintRgb) > 0.5;
    }
    _lightTone = light;
  }

  GlassBlobMaterial _surfaceGlass() => GlassBlobMaterial(
        frost: _cardCover,
        blur: GlassSurfaceGlass.blur,
        bendCurve: GlassSurfaceGlass.bendCurve,
        bendDepth: GlassSurfaceGlass.bendDepth,
        borderAlpha: _lightTone ? GlassSurfaceGlass.lineAlpha : GlassSurfaceGlass.lineDarkAlpha,
        borderWidth: GlassSurfaceGlass.lineWidth,
        color: _cardTint,
        saturation: GlassSurfaceGlass.saturation,
        borderShade: _lightTone ? 0 : 1,
      );

  _Shape? _measure(double dpr) {
    final size = _size;
    if (size == null || size.width < 2 || size.height < 2) return null;
    // A pull moves the control (its box comes with it) and stretches its glass.
    final a = (_ref + _pull.offset) & size;
    final sc = math.max(0.5, double.parse(_swScale.x.toStringAsFixed(4)));
    _glowSmall = _smallness(a.width, a.height);
    final sk = lerp(1, math.min(Swell.pressScale, _maxScale()), _swPress.x.clamp(-0.12, 1.15));
    final grow = a.height * Swell.hoverGrow;
    final c = _mounted ? _c : null;
    final b = _bridge.x.clamp(0.0, 1.1);
    final thrown = (_recoil.x * 128).roundToDouble() / 128;
    final rc = _morphs ? 0.0 : thrown;
    if (c != null) _dir = c.top < a.top ? -1 : 1;
    final dir = _dir;
    final hold = c != null ? b * smooth(0, 0.6, clamp01(_open.x)) : 0.0;
    final body = _Body(
      a.center.dx,
      a.center.dy + dir * (Gooey.triggerSag * hold - Gooey.triggerJolt * rc) + (_morphs ? _way * Morph.throwPx * thrown : 0),
      ((a.width / 2) * sk + grow * _swX.x) * _pull.sx - 1.5 * hold + 3.2 * rc,
      ((a.height / 2) * sk + grow * _swY.x) * _pull.sy + hold - 2 * rc,
    );
    GlassBlob? blob;
    var out = 0.0;
    _joined = false;
    if (c != null && !_morphs && !_grows) {
      final y = _open.x.clamp(-0.04, 1.08);
      final t = clamp01(y);
      final edge = dir < 0 ? a.top : a.bottom;
      final panelNear = dir < 0 ? c.bottom : c.top;
      final panelFar = dir < 0 ? c.top : c.bottom;
      final jolt = dir * Gooey.panelJolt * rc * smooth(0, 0.35, t);
      final near = lerp(edge - dir * 6, panelNear - dir * Gooey.neckPull * b, smooth(0, _nearEdge, t)) + jolt;
      final far = lerp(edge - dir, panelFar, y) + jolt * 0.5;
      final hx = lerp(a.width * 0.3, c.width / 2, y) * (1 - 0.012 * rc);
      final hy = math.max((far - near).abs() / 2, 0.5);
      out = smooth(0, 48, dir * (far - edge));
      final small = 1 - smooth(2, 2.4, a.width / a.height);
      final k = math.max(lerp(Gooey.neckSoftness, Gooey.smallNeckSoftness, small) * b * smooth(0, 90, dir * (far - edge)), 0.05);
      _joined = k > 2 * math.max(dir * (near - (body.cy + dir * body.hy)), 0);
      blob = GlassBlob(
        x: lerp(body.cx, c.center.dx, t) - body.cx,
        y: (near + far) / 2 - body.cy,
        hx: hx,
        hy: hy,
        r: math.min(lerp(widget.contentRadius, widget.contentRadius * 1.8, b), math.min(hx, hy)),
        k: k,
        neck: (
          x: 0,
          w: math.max(a.width * lerp(0.2, 0.6, clamp01(b)), small * a.height * lerp(Gooey.smallNeck, Gooey.smallNeckWide, clamp01(b))),
        ),
        fade: (amount: clamp01(Gooey.smallEdgeFade) * small, reach: Gooey.smallEdgeReach),
        material: _surfaceGlass(),
      );
    }
    _Morphed? morph;
    if (c != null && _morphs) {
      final tall = (c.height - a.height).abs() >= (c.width - a.width).abs();
      final lead = _open.x, follow = _cross.x;
      final lean = clamp01(1 - Morph.pinch * (lead - follow), 0.5, 1.3);
      final hx = math.max(lerp(lerp(math.min(body.hx, body.hy), body.hx, clamp01(Morph.seed)), c.width / 2, tall ? follow : lead) * (tall ? lean : 1), 1.0);
      final hy = math.max(lerp(body.hy, c.height / 2, tall ? lead : follow) * (tall ? 1 : lean), 1.0);
      final cx = lerp(body.cx, c.center.dx, tall ? follow : lead);
      final cy = lerp(body.cy, c.center.dy, tall ? lead : follow) - _way * Morph.drop * (clamp01(lead) - math.min(_drop.x, clamp01(lead)));
      final r = math.min(lerp(math.min(hx, hy), widget.contentRadius, smooth(math.min(Morph.cornersFrom, 0.99), 1, clamp01(_calm.x))), math.min(hx, hy));
      out = smooth(0, 48, 2 * math.max(hx - body.hx, hy - body.hy));
      blob = GlassBlob(x: cx - body.cx, y: cy - body.cy, hx: hx, hy: hy, r: r, k: Morph.gooey > 0.5 ? math.max(Morph.softness, 0.05) : 0.05, material: _surfaceGlass());
      final fx = hx / (c.width / 2), fy = hy / (c.height / 2);
      final even = math.sqrt(fx * fy);
      morph = _Morphed(
        cx,
        cy,
        hx,
        hy,
        r,
        lerp(1, (even * clamp01(fx / even, 1 / _maxStretch, _maxStretch)).clamp(0.1, 1.5), clamp01(Morph.zoom)),
        lerp(1, (even * clamp01(fy / even, 1 / _maxStretch, _maxStretch)).clamp(0.1, 1.5), clamp01(Morph.zoom)),
        widget.contentPadding.deflateRect(c),
      );
    }
    _Grown? grown;
    if (c != null && _grows) {
      final p = _open.x;
      final apartY = c.top >= a.bottom - 0.5 || c.bottom <= a.top + 0.5;
      final apartX = c.left >= a.right - 0.5 || c.right <= a.left + 0.5;
      final offX = (c.center.dx - body.cx).abs() / math.max(c.width, 1);
      final offY = (c.center.dy - body.cy).abs() / math.max(c.height, 1);
      final alongY = apartY == apartX ? offY >= offX : apartY;
      double ease(bool leads) => p >= 1
          ? p
          : leads
              ? 1 - math.pow(1 - math.max(p, 0), MenuGrow.lead).toDouble()
              : math.pow(math.max(p, 0), MenuGrow.follow).toDouble();
      final px = ease(!alongY), py = ease(alongY);
      final hx = math.max(lerp(body.hx, c.width / 2, px), 0.5);
      final hy = math.max(lerp(body.hy, c.height / 2, py), 0.5);
      final cx = lerp(body.cx, c.center.dx, px);
      final cy = lerp(body.cy, c.center.dy, py);
      final half = math.min(hx, hy);
      final far = clamp01(p);
      final own = lerp(math.min(body.hx, body.hy), math.min(widget.contentRadius, half), far);
      final round = math.min(half, math.max(own, 2 * MenuGrow.round * half));
      final r = math.min(half, lerp(own, round, 1 - smooth(MenuGrow.roundFrom, math.max(MenuGrow.roundUntil, MenuGrow.roundFrom + 0.01), far)));
      out = smooth(0, 48, 2 * math.max(hx - body.hx, hy - body.hy));
      blob = GlassBlob(x: cx - body.cx, y: cy - body.cy, hx: hx, hy: hy, r: r, k: 0.05, material: _surfaceGlass());
      grown = _Grown(cx, cy, hx, hy, r, widget.contentPadding.deflateRect(c));
    }
    final t = clamp01(_open.x);
    final card = c == null
        ? 0.0
        : _grows
            ? smooth(MenuGrow.frostFrom, math.max(MenuGrow.frostTo, MenuGrow.frostFrom + 0.01), t)
            : _morphs
                ? smooth(Morph.frostFrom, math.max(Morph.frostTo, Morph.frostFrom + 0.01), clamp01(_calm.x))
                : (1 - smooth(0, 0.35, clamp01(b))) * smooth(0.35, 0.8, t);
    final swayY = body.cy - a.center.dy;
    final ride = c != null ? 0.75 * dir * Gooey.panelJolt * rc * smooth(0, 0.35, clamp01(_open.x)) : 0.0;
    final tune = _glowTune();
    final wide = _glowWide && blob != null && tune.cover > 0 ? smooth(0, 1, t) : 0.0;
    final spreading = clamp01(_glowSpread.x);
    final carried = _morphs && _glowList && Morph.closeSoft > 0.5 && !_isOpen;
    final home = carried ? 1 - smooth(0, 1, t) : 0.0;
    final reach = a.height * sc * (_glowList ? tune.selectReach + tune.selectSpread * spreading : tune.reach + tune.spread * spreading);
    final lit = _glow.x > 0.004
        ? _Lit(
            lerp(lerp(_glowAt.dx, 0, home), blob?.x ?? 0, wide),
            lerp(lerp(_glowAt.dy - swayY, 0, home), blob?.y ?? 0, wide),
            lerp(lerp(reach, math.min(reach, a.height * sc * Morph.closeGlowReach), home), math.max(reach, 2 * tune.cover * math.sqrt(math.pow(blob?.hx ?? 0, 2) + math.pow(blob?.hy ?? 0, 2))), wide),
            math.max(0.0, _glow.x) * tune.amount * (_glowList && !carried ? smooth(math.min(tune.selectLeave, 0.99), 1, t) : 1),
            _glowWide || _glowList ? 1 : 0,
            tune.halo,
          )
        : null;
    final onPanel = morph != null && _panelDrawn && (t >= 0.004 || _isOpen);
    double snapPx(double v) => (v * dpr).roundToDouble() / dpr;
    final seam = Rect.fromLTRB(snapPx(a.left), snapPx(a.top), snapPx(a.right), snapPx(a.bottom));
    final whole = grown != null && card >= 0.999 && t >= MenuGrow.labelTo;
    return _Shape(
      a: a,
      c: c,
      sc: sc,
      seam: seam,
      body: body,
      blob: blob,
      t: t,
      card: card,
      out: out,
      swayY: swayY,
      swaySx: 1 + (3.2 * rc - 1.5 * hold) / (a.width / 2),
      swaySy: 1 + (hold - 2 * rc) / (a.height / 2),
      ride: ride,
      lit: lit,
      morph: morph,
      grow: grown,
      onPanel: onPanel,
      parted: _grows ? whole : _morphs ? blob != null && card >= 0.999 : card > 0 && !_joined,
    );
  }

  /// One lens over [box] (page px): `card` 0 draws the control's glass (the surface melted into it
  /// wears its own), 1 the surface alone (glass-popup.tsx `lensFor`).
  GlassLens _lens(
    Rect box,
    _Shape s,
    double card, {
    required double cx,
    required double cy,
    required double hx,
    required double hy,
    required double radius,
    required GlassBlob? blob,
    required GlassGlow? glow,
    bool mirror = false,
  }) {
    final unit = (s.a.height * s.sc) / designHeight;
    final pageL = luminanceOf(_surface);
    final shineAt = _shineAt;
    final aim = glassLightAim(_scope?.pointer.value, context.findRenderObject());
    return GlassLens(
      width: box.width,
      height: box.height,
      unit: unit,
      cx: cx - box.left,
      cy: cy - box.top,
      hx: hx,
      hy: hy,
      radius: radius,
      blob: blob,
      bevel: designHeight * 0.42,
      shadow: 0.12 * lerp(0.55, 1, s.t),
      shadowSoftness: 34 * lerp(0.6, 1, s.t),
      shadowOffset: 22 * lerp(0.5, 1, s.t),
      strength: 1 - card,
      tune: GlassTune(
        bendCurve: lerp(1.6, GlassSurfaceGlass.bendCurve, card),
        bendDepth: lerp(1, GlassSurfaceGlass.bendDepth, card),
        saturation: lerp(1, GlassSurfaceGlass.saturation, card),
        frostEdge: GlassSurfaceGlass.frostEdge,
        fresnel: 1 - card,
      ),
      color: card > 0 ? mixRgb(_tintRgb, _cardTint, card) : _tintRgb,
      border: card > 0 ? (_lightTone ? (r: 0, g: 0, b: 0) : (r: 1, g: 1, b: 1)) : null,
      borderAlpha: card > 0 ? card * (_lightTone ? GlassSurfaceGlass.lineAlpha : GlassSurfaceGlass.lineDarkAlpha) : 1,
      borderWidth: card > 0 ? GlassSurfaceGlass.lineWidth : 1,
      surface: _surface,
      edgeClear: 0.2,
      lightAim: aim,
      lightMix: card < 0.5 ? _pointerMix : 0,
      glow: glow,
      mirrorHeight: mirror ? s.a.height : null,
      refraction: GlassRefraction(
        refract: 44,
        magnify: 0,
        dispersion: lerp(0.12, 0, card),
        blurCenter: 0.35,
        blurEdge: 2.2,
        frost: lerp(_cover, _cardCover, card),
        blur: GlassSurfaceGlass.blur * card,
        blurMix: GlassSurfaceGlass.frostMix,
      ),
      light: _shine.x > 0 && shineAt != null
          ? (
              x: shineAt.dx - cx,
              y: shineAt.dy - cy,
              r: clamp01(PressLight.size * 2 * math.max(hx, hy), PressLight.sizeMin, PressLight.sizeMax),
              amount: clamp01(_shine.x) * clamp01(lerp(PressLight.strengthDark, PressLight.strength, smooth(0.25, 0.6, pageL))),
            )
          : null,
    );
  }

  GlassGlow? _glowOf(_Lit? l, {double dx = 0, double dy = 0, GlassHalo? halo}) =>
      l == null ? null : GlassGlow(x: l.x - dx, y: l.y - dy, r: l.r, amount: l.amount, blob: l.blob, halo: halo);

  /// The control's own lens (in page px), or null when the surface's canvas carries it all.
  ({Rect box, GlassLens lens, Rect? clip})? _anchorLens(_Shape s) {
    if (s.onPanel || (s.grow != null && s.parted && _panelDrawn)) return null;
    final a = s.a;
    final thrownUp = _morphs ? ((Morph.throwPx.abs() * Morph.kick) / (math.sqrt(math.max(Morph.weight, 0.1)) * math.max(Morph.swingSpeed, 1))).ceil() : 0;
    // (And for a pull, which makes the control longer one way.)
    final longX = (math.max(0.0, _pull.sx - 1) * a.width * 0.5).ceilToDouble();
    final longY = (math.max(0.0, _pull.sy - 1) * a.height * 0.5).ceilToDouble();
    final box = Rect.fromLTWH(
      (a.left - _triggerPad - longX).floorToDouble(),
      (a.top - _triggerPad - thrownUp - longY).floorToDouble(),
      (a.width + 2 * (_triggerPad + longX)).ceilToDouble() + 1,
      (a.height * 1.8 + 2 * (_triggerPad + longY) + thrownUp).ceilToDouble() + 1,
    );
    final clip = s.c != null && _panelDrawn && !s.parted ? s.seam.inflate(_seamOverlap) : null;
    final lit = s.lit;
    final g = s.grow;
    final GlassLens lens;
    if (g != null && s.blob != null) {
      lens = _lens(box, s, s.card,
          cx: g.cx, cy: g.cy, hx: g.hx, hy: g.hy, radius: g.r, blob: null, glow: _glowOf(lit, dx: s.blob!.x, dy: s.blob!.y), mirror: true);
    } else {
      final glow = lit == null
          ? null
          : (s.blob != null && !s.parted && lit.blob > 0
              ? _glowOf(lit, halo: GlassHalo(aroundBlob: true, amount: s.out * lit.spill))
              : _glowOf(lit));
      lens = _lens(box, s, 0,
          cx: s.body.cx, cy: s.body.cy, hx: s.body.hx, hy: s.body.hy, radius: 999, blob: s.parted ? null : s.blob, glow: glow, mirror: true);
    }
    return (box: box, lens: lens, clip: clip);
  }

  /// The surface's lens (page px), or null while there is none.
  ({Rect box, GlassLens lens, Rect? hole})? _panelLens(_Shape s) {
    final c = s.c;
    if (c == null || (s.t < 0.004 && !_isOpen)) return null;
    final a = s.a;
    final carried = _morphs ? _way * Morph.drop : 0.0;
    final l = (math.min(a.left, c.left) - _pad).floorToDouble();
    final t = (math.min(a.top, c.top) - _pad - math.max(carried, 0)).floorToDouble();
    final box = Rect.fromLTRB(
      l,
      t,
      l + (math.max(a.right, c.right) + _pad - l).ceilToDouble(),
      t + (math.max(a.bottom, c.bottom) + _padBottom + math.max(-carried, 0) - t).ceilToDouble(),
    );
    final hole = s.parted || s.morph != null ? null : s.seam;
    final lit = s.lit;
    final g = s.grow;
    if (g != null && s.blob != null) {
      return (
        box: box,
        lens: _lens(box, s, s.card,
            cx: g.cx, cy: g.cy, hx: g.hx, hy: g.hy, radius: g.r, blob: null, glow: _glowOf(lit, dx: s.blob!.x, dy: s.blob!.y), mirror: !s.parted),
        hole: hole,
      );
    }
    final blob = s.blob;
    if (s.parted && blob != null) {
      // Parted, this canvas draws the card alone, seen from its own centre.
      return (
        box: box,
        lens: _lens(box, s, 1,
            cx: s.body.cx + blob.x,
            cy: s.body.cy + blob.y,
            hx: blob.hx,
            hy: blob.hy,
            radius: blob.r,
            blob: null,
            glow: lit != null && lit.blob > 0 ? _glowOf(lit, dx: blob.x, dy: blob.y, halo: GlassHalo(amount: s.out * lit.spill)) : null),
        hole: hole,
      );
    }
    final glow = lit == null
        ? null
        : (blob != null && lit.blob > 0 ? _glowOf(lit, halo: GlassHalo(aroundBlob: true, amount: s.out * lit.spill)) : _glowOf(lit));
    return (
      box: box,
      lens: _lens(box, s, s.morph != null ? s.card : 0,
          cx: s.body.cx, cy: s.body.cy, hx: s.body.hx, hy: s.body.hy, radius: 999, blob: blob, glow: glow),
      hole: hole,
    );
  }

  // ---------------------------------------------------------------- input

  /// On the control, wherever the pull has it.
  bool _inside(Offset local) =>
      _size != null &&
      Rect.fromCenter(center: _size!.center(_pull.offset), width: _size!.width * _pull.sx, height: _size!.height * _pull.sy).contains(local);

  void _onDown(PointerDownEvent e) {
    _keyFocus = false;
    if (!widget.enabled || e.buttons & kPrimaryButton == 0 || _pointer != null || _isOpen) return;
    _pointer = e.pointer;
    _pressed = true;
    final rest = _restCentre();
    if (Pull.on && !_reduced && rest != null) _pull.hold(e.pointer, e.position, rest, math.max(_size!.width, _size!.height));
    _locate();
    _light(_ref + e.localPosition);
    _shineAt = _ref + e.localPosition;
    _shineHeld = true;
    _wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (_pull.move(e.pointer, e.position)) _wake();
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pull.release(e.pointer);
    _pointer = null;
    _pressed = false;
    _shineHeld = false;
    _wake();
    // The surface opens when the press is let go on the control.
    if (_inside(e.localPosition) && widget.enabled) widget.controller.open();
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pull.release(e.pointer);
    _pointer = null;
    _pressed = false;
    _shineHeld = false;
    _wake();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    // (Keys pressed in the surface bubble up through here: they are the surface's.)
    if (e is! KeyDownEvent || !widget.enabled || !node.hasPrimaryFocus) return KeyEventResult.ignored;
    if (!_keyFocus) setState(() => _keyFocus = true);
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.numpadEnter || k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      widget.controller.open(byKey: true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// A press outside the surface: it shuts. On the control, it lights the control alone.
  void _outside(PointerDownEvent e) {
    final size = _size;
    if (size != null) {
      final a = _ref & size;
      if (a.contains(e.position)) {
        _light(e.position, 1, false, false);
        _shineAt = e.position;
        _shineHeld = true;
        _pressed = true;
        _pointer = e.pointer;
        // This press was hit on the barrier, not on the control's listener, and the barrier goes
        // as the popup shuts: nothing in the tree hears its up or cancel. Follow the pointer
        // itself, or [_pointer] stays set and the control takes no press again.
        _followBarrierPress(e.pointer);
      }
    }
    widget.controller.close();
  }

  /// A press that shut the popup on the control, followed until it is let go.
  int? _barrierPointer;

  void _followBarrierPress(int pointer) {
    _unfollowBarrierPress();
    _barrierPointer = pointer;
    GestureBinding.instance.pointerRouter.addRoute(pointer, _onBarrierPress);
  }

  void _unfollowBarrierPress() {
    final p = _barrierPointer;
    if (p == null) return;
    _barrierPointer = null;
    GestureBinding.instance.pointerRouter.removeRoute(p, _onBarrierPress);
  }

  void _onBarrierPress(PointerEvent e) {
    if (e is! PointerUpEvent && e is! PointerCancelEvent) return;
    _unfollowBarrierPress();
    if (!mounted || e.pointer != _pointer) return;
    // Let go: the control is free again. It stays shut; the press only shut it.
    _pointer = null;
    _pressed = false;
    _shineHeld = false;
    _wake();
  }

  void _pick(Offset global) {
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    final page = overlay != null && overlay.attached ? overlay.globalToLocal(global) : global;
    _light(page, 1, true);
    _shineAt = page;
    _shineHeld = true;
    _wake();
    // Let go with the press, as the engine's light does.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _shineHeld = false;
      _wake();
    });
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final program = GlassScope.plainOf(context) ? null : GlassProgram.program;
    final drawn = program != null || glassAssumeDrawn;
    _readColours();
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final s = _shape = _measure(dpr);
    final ink = _lightTone ? const Color(0xFF171717) : Colors.white;

    // The control's content takes the sag and the squash, and the swell of the glass under it.
    Widget label = DefaultTextStyle.merge(
      style: TextStyle(color: ink, letterSpacing: 0),
      child: IconTheme.merge(data: IconThemeData(color: ink), child: KeyedSubtree(key: _triggerKey, child: widget.trigger)),
    );
    label = _LabelTurn(turn: _labelTurn, tempo: widget.tempo ?? GlassTempo.app.value, child: label);
    if (s != null && drawn) {
      // The light reaches what lies on the glass too (CSS: the filter, then the transform).
      if (_morphs) label = _lit(_litAt(s, 0, 0), label);
      // The content goes with a pull, stretched as its glass is.
      final m = Matrix4.translationValues(_pull.offset.dx, _pull.offset.dy, 0)
        ..multiply(Matrix4.diagonal3Values(s.sc * _pull.sx, s.sc * _pull.sy, 1))
        ..multiply(Matrix4.translationValues(0, s.swayY, 0))
        ..multiply(Matrix4.diagonal3Values(s.swaySx, s.swaySy, 1));
      label = Transform(transform: m, alignment: Alignment.center, child: label);
      // A morphing or growing control's label goes as its glass leaves it.
      final away = _grows
          ? (s.grow != null ? smooth(MenuGrow.labelFrom, math.max(MenuGrow.labelTo, MenuGrow.labelFrom + 0.01), s.t) : 0.0)
          : _morphs
              ? smooth(0, Morph.labelOut, s.t)
              : 0.0;
      final blur = (_grows ? MenuGrow.labelBlur : Morph.labelBlur) * away;
      if (blur > 0.01) label = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal), child: label);
      if (away > 0) label = Opacity(opacity: 1 - away, child: label);
    }

    final anchorLens = s != null && program != null ? _anchorLens(s) : null;
    final ring = _focus.hasFocus && _keyFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional && !_isOpen;
    Widget control = Stack(
      clipBehavior: Clip.none,
      children: [
        if (anchorLens != null)
          Positioned(
            left: anchorLens.box.left - _ref.dx,
            top: anchorLens.box.top - _ref.dy,
            width: anchorLens.box.width,
            height: anchorLens.box.height,
            child: _clipped(
              anchorLens.clip?.shift(-anchorLens.box.topLeft),
              null,
              IgnorePointer(child: GlassCanvas(program: program!, lens: anchorLens.lens, cohesive: false)),
            ),
          )
        else if (!drawn || program == null)
          Positioned.fill(child: IgnorePointer(child: _plainControl())),
        _Measure(onSize: _sized, child: label),
      ],
    );
    if (ring) control = CustomPaint(foregroundPainter: _Ring(), child: control);

    return Opacity(
      opacity: widget.enabled ? 1 : 0.4,
      child: Semantics(
        button: true,
        enabled: widget.enabled,
        expanded: _isOpen,
        label: widget.semanticLabel,
        onTap: widget.enabled ? () => widget.controller.toggle(byKey: true) : null,
        child: Focus(
          focusNode: _focus,
          autofocus: widget.autofocus,
          canRequestFocus: widget.enabled,
          onKeyEvent: _onKey,
          onFocusChange: (focused) {
            // Focus that did not come with a press came from the keyboard (Tab).
            if (focused && _pointer == null && !_surfaceFocus.hasFocus && !_isOpen) {
              _keyFocus = _keyFocus || HardwareKeyboard.instance.logicalKeysPressed.contains(LogicalKeyboardKey.tab);
            }
            setState(() {});
          },
          child: MouseRegion(
            cursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
            onEnter: (e) {
              if (!widget.enabled || e.kind != ui.PointerDeviceKind.mouse) return;
              _hovered = true;
              _wake();
            },
            onExit: (_) {
              _hovered = false;
              // A held press keeps it pressed outside it too, pulled after the pointer.
              if (_pull.pointer == null) _pressed = false;
              _wake();
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onCancel,
              child: OverlayPortal(
                controller: _portal,
                overlayChildBuilder: (context) => GlassLive(child: _overlay(context, program, ink)),
                child: CompositedTransformTarget(link: _link, child: control),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _sized(Size size) {
    if (size == _size) return;
    _size = size;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _locate();
      setState(() {});
    });
  }

  /// How strong the light is at (x, y) from the control's centre (0: none).
  double _litAt(_Shape s, double x, double y) {
    final l = s.lit;
    if (l == null) return 0;
    final d = math.sqrt(math.pow(x - l.x, 2) + math.pow(y - l.y, 2)) / math.max(l.r, 1);
    final a = l.amount * math.exp(-d * d);
    return a < 0.02 ? 0 : a;
  }

  /// [child] under light [a] (glass-popup.tsx `litAt`): `brightness(1 + a × lift)` and a white
  /// `drop-shadow` of `bloom × min(a, 1)` px at `alpha × min(a / 2, 1)`.
  static Widget _lit(double a, Widget child) {
    if (a <= 0) return child;
    final k = 1 + a * _contentLift;
    // A CSS shadow's blur radius is twice its deviation.
    return _Bloom(
      sigma: _contentBloom * math.min(a, 1) / 2,
      alpha: _contentBloomAlpha * math.min(a / 2, 1),
      child: ColorFiltered(colorFilter: ColorFilter.matrix([k, 0, 0, 0, 0, 0, k, 0, 0, 0, 0, 0, k, 0, 0, 0, 0, 0, 1, 0]), child: child),
    );
  }

  Widget _plainControl() => DecoratedBox(
        decoration: BoxDecoration(
          color: _lightTone ? const Color(0x99FFFFFF) : const Color(0x1AFFFFFF),
          border: Border.all(color: _lightTone ? const Color(0x1A000000) : const Color(0x26FFFFFF)),
          borderRadius: BorderRadius.circular(999),
        ),
      );

  /// [child] kept to [keep] (box px), or everything but [hole]; neither: as it is.
  static Widget _clipped(Rect? keep, Rect? hole, Widget child) {
    if (keep != null) return ClipRect(clipper: _RectClip(keep), child: child);
    if (hole != null) return ClipPath(clipper: _HoleClip(hole), child: child);
    return child;
  }

  Widget _overlay(BuildContext context, ui.FragmentProgram? program, Color ink) {
    final s = _shape;
    final screen = MediaQuery.sizeOf(context);
    final plain = program == null && !glassAssumeDrawn;
    final panel = s != null && program != null ? _panelLens(s) : null;
    if (panel != null && !_panelDrawn) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _panelDrawn || !_mounted) return;
        _panelDrawn = true;
        _wake();
      });
    }
    if (panel == null && _panelDrawn && (s?.c == null)) _panelDrawn = false;
    final size = _size ?? Size.zero;
    final a = _ref & size;
    final blob = s?.blob;
    final shadowRect = s != null && blob != null && s.c != null
        ? Rect.fromCenter(center: Offset(s.body.cx + blob.x, s.body.cy + blob.y), width: 2 * blob.hx, height: 2 * blob.hy)
        : null;

    // The list: it fades with the surface, its items come in one after another, and it rides the
    // glass (a morphing surface's is as large as the glass and cut to it).
    Widget list = KeyedSubtree(key: _contentKey, child: widget.content);
    final c = s?.c;
    if (!plain && s != null && c != null) {
      final m = s.morph, g = s.grow;
      final l = widget.contentPadding.deflateRect(c);
      // (A light kept to the control never reaches the surface's content.) Lit first, then softened and cut.
      if (_morphs && s.lit != null && s.lit!.blob > 0 && m != null) list = _lit(_litAt(s, m.cx - s.body.cx, m.cy - s.body.cy), list);
      if (_grows && g != null) {
        final inset = [g.cy - g.hy - l.top, l.right - (g.cx + g.hx), l.bottom - (g.cy + g.hy), g.cx - g.hx - l.left];
        if (_out > 0 && inset.any((v) => v > 0.5)) {
          list = ClipRRect(
            clipper: _InsetClip(inset, Radius.circular(g.r)),
            child: list,
          );
        }
        final soft = _out > 0 && _out < 1 ? MenuGrow.contentBlur * (1 - _out) : 0.0;
        list = _soften(soft, dpr: MediaQuery.devicePixelRatioOf(context), child: list);
      } else if (_morphs && m != null &&
          !((_open.x - 1).abs() < 1e-3 && (_cross.x - 1).abs() < 1e-3 && _calm.x > 0.999 && _drop.x > 0.9995)) {
        final fit = _fitIn(m, (l.center.dx - c.center.dx) * m.zoomX, (l.center.dy - c.center.dy) * m.zoomY, (l.width / 2) * m.zoomX, (l.height / 2) * m.zoomY);
        final kx = m.zoomX * fit, ky = m.zoomY * fit;
        final x = m.cx + (l.center.dx - c.center.dx) * kx;
        final y = m.cy + (l.center.dy - c.center.dy) * ky;
        final inset = [
          l.height / 2 + (m.cy - m.hy - y) / ky,
          l.width / 2 - (m.cx + m.hx - x) / kx,
          l.height / 2 - (m.cy + m.hy - y) / ky,
          l.width / 2 + (m.cx - m.hx - x) / kx,
        ];
        final soft = Morph.contentBlur * (1 - smooth(0, 1, clamp01(_calm.x)));
        list = _soften(soft, dpr: MediaQuery.devicePixelRatioOf(context), child: list);
        list = ClipRRect(clipper: _InsetClip(inset, Radius.elliptical(m.r / kx, m.r / ky)), child: list);
        list = Transform(
          alignment: Alignment.center,
          transform: Matrix4.translationValues(x - l.center.dx, y - l.center.dy, 0)..multiply(Matrix4.diagonal3Values(kx, ky, 1)),
          child: list,
        );
      } else if (s.ride != 0) {
        list = Transform.translate(offset: Offset(0, s.ride), child: list);
      }
    }
    final out = plain ? (_isOpen ? 1.0 : 0.0) : _out;
    list = Opacity(opacity: out, child: list);
    list = GlassPopupScope(
      items: plain ? 99 : _itemsValue,
      out: out,
      dark: !_lightTone,
      ink: ink,
      onPick: _pick,
      onClose: ({bool byKey = false}) => widget.controller.close(byKey: byKey),
      focusIndex: widget.focusIndex,
      moving: _moving,
      onItem: _onItem,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink, fontSize: 15, height: 1.5, letterSpacing: 0),
        child: IconTheme.merge(data: IconThemeData(color: ink, size: 16), child: list),
      ),
    );

    Widget surface = Padding(padding: widget.contentPadding, child: list);
    if (plain) {
      surface = _PlainSurface(radius: widget.contentRadius, dark: !_lightTone, child: surface);
    }
    surface = FocusScope(
      node: _surfaceFocus,
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) {
            widget.controller.close(byKey: true);
            return null;
          }),
        },
        child: Shortcuts(
          shortcuts: {
            const SingleActivator(LogicalKeyboardKey.escape): const DismissIntent(),
            if (widget.tabCloses) ...const {
              SingleActivator(LogicalKeyboardKey.tab): DismissIntent(),
              SingleActivator(LogicalKeyboardKey.tab, shift: true): DismissIntent(),
            },
          },
          child: Listener(
            onPointerDown: (e) {
              final overlay = Overlay.maybeOf(this.context)?.context.findRenderObject() as RenderBox?;
              _shineAt = overlay != null && overlay.attached ? overlay.globalToLocal(e.position) : e.position;
              _shineHeld = true;
              _wake();
            },
            onPointerUp: (_) {
              _shineHeld = false;
              _wake();
            },
            onPointerCancel: (_) {
              _shineHeld = false;
              _wake();
            },
            child: surface,
          ),
        ),
      ),
    );
    if (widget.contentMaxHeight != null) {
      surface = ConstrainedBox(constraints: BoxConstraints(maxHeight: widget.contentMaxHeight!), child: surface);
    }

    return Stack(
      children: [
        if (_isOpen) Positioned.fill(child: Listener(behavior: HitTestBehavior.opaque, onPointerDown: _outside)),
        Positioned.fill(
          child: CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            offset: -_ref,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (shadowRect != null && !plain && s!.out > 0)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: _CardShadow(shadowRect, blob!.r, s.out, dark: !_lightTone)),
                    ),
                  ),
                if (panel != null)
                  Positioned.fromRect(
                    rect: panel.box,
                    child: IgnorePointer(
                      child: _clipped(null, panel.hole?.shift(-panel.box.topLeft), GlassCanvas(program: program!, lens: panel.lens)),
                    ),
                  ),
                Positioned.fill(
                  child: CustomSingleChildLayout(
                    delegate: _Place(
                      anchor: a,
                      screen: screen,
                      side: widget.side,
                      align: widget.align,
                      offset: widget.sideOffset,
                      over: _morphs ? widget.over : null,
                      width: widget.matchWidth ? size.width : widget.contentWidth,
                      minWidth: widget.contentMinWidth,
                      onPlaced: _placed,
                    ),
                    child: surface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  final Map<int, FocusNode> _items = {};

  void _onItem(int index, FocusNode? node) {
    if (node == null) {
      _items.remove(index);
    } else {
      _items[index] = node;
    }
  }

  /// The surface takes the focus as it opens: the item asked for, the first one, or the surface.
  void _focusSurface() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isOpen) return;
      if (!widget.focusItemOnPointer && !widget.controller._byKey) {
        _surfaceFocus.requestFocus();
        return;
      }
      final keys = _items.keys.toList()..sort();
      final want = widget.focusIndex;
      final node = (want != null ? _items[want] : null) ?? (keys.isEmpty ? null : _items[keys.first]);
      if (node != null && node.canRequestFocus) {
        node.requestFocus();
      } else {
        _surfaceFocus.requestFocus();
      }
    });
  }

  void _placed(Rect c) {
    if (c == _c || !_mounted) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_mounted || c == _c) return;
      _c = c;
      _wake();
      setState(() {});
    });
  }

  /// The content's blur ends at two device px instead of thinning to nothing.
  static Widget _soften(double soft, {required double dpr, required Widget child}) {
    if (soft * dpr < 2) return child;
    return ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: soft, sigmaY: soft, tileMode: TileMode.decal), child: child);
  }

  /// How much (0–1) a box `ox, oy` off the glass's middle, `w × h` half its size, must shrink to
  /// lie inside the rounded glass (glass-popup.tsx `fitIn`).
  static double _fitIn(_Morphed g, double ox, double oy, double w, double h) {
    final r = math.min(g.r, math.min(g.hx, g.hy));
    bool inside(double k) {
      final dx = (ox * k).abs() + w * k;
      final dy = (oy * k).abs() + h * k;
      if (dx > g.hx + 0.5 || dy > g.hy + 0.5) return false;
      final qx = dx - (g.hx - r), qy = dy - (g.hy - r);
      return qx <= 0 || qy <= 0 || qx * qx + qy * qy <= (r + 0.5) * (r + 0.5);
    }

    if (inside(1)) return 1;
    var lo = 0.2, hi = 1.0;
    for (var i = 0; i < 12; i++) {
      final mid = (lo + hi) / 2;
      if (inside(mid)) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }
}

/// Places the surface against its control, as UI SDK's positioner does: on [side], [offset] px
/// away (flipped when there is no room), lined up by [align] and kept 5 px inside the screen.
class _Place extends SingleChildLayoutDelegate {
  _Place({
    required this.anchor,
    required this.screen,
    required this.side,
    required this.align,
    required this.offset,
    required this.over,
    required this.width,
    required this.minWidth,
    required this.onPlaced,
  });
  final Rect anchor;
  final Size screen;
  final GlassPopupSide side;
  final GlassPopupAlign align;
  final double offset;
  final GlassPopupOver? over;
  final double? width;
  final double minWidth;
  final void Function(Rect) onPlaced;
  static const _margin = 5.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final most = math.max(0.0, screen.width - 2 * _margin);
    final w = width;
    return BoxConstraints(
      minWidth: w != null ? math.min(w, most) : math.min(minWidth, most),
      maxWidth: w != null ? math.min(w, most) : most,
      maxHeight: math.max(0.0, screen.height - 2 * _margin),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    final a = anchor;
    double along(double start, double length, double extent, double limit) {
      final v = switch (align) {
        GlassPopupAlign.start => start,
        GlassPopupAlign.center => start + length / 2 - extent / 2,
        GlassPopupAlign.end => start + length - extent,
      };
      return v.clamp(_margin, math.max(_margin, limit - extent - _margin));
    }

    late Offset at;
    if (over == GlassPopupOver.center) {
      at = Offset(along(a.left, a.width, child.width, screen.width), a.center.dy - child.height / 2);
    } else {
      var s = side;
      // Flip to the other side when there is no room on this one and more on that one.
      final below = screen.height - a.bottom - offset - _margin, above = a.top - offset - _margin;
      final right = screen.width - a.right - offset - _margin, left = a.left - offset - _margin;
      if (s == GlassPopupSide.bottom && child.height > below && above > below) s = GlassPopupSide.top;
      if (s == GlassPopupSide.top && child.height > above && below > above) s = GlassPopupSide.bottom;
      if (s == GlassPopupSide.right && child.width > right && left > right) s = GlassPopupSide.left;
      if (s == GlassPopupSide.left && child.width > left && right > left) s = GlassPopupSide.right;
      final edge = over == GlassPopupOver.edge;
      at = switch (s) {
        GlassPopupSide.bottom => Offset(along(a.left, a.width, child.width, screen.width), edge ? a.top : a.bottom + offset),
        GlassPopupSide.top => Offset(along(a.left, a.width, child.width, screen.width), edge ? a.bottom - child.height : a.top - offset - child.height),
        GlassPopupSide.right => Offset(a.right + offset, along(a.top, a.height, child.height, screen.height)),
        GlassPopupSide.left => Offset(a.left - offset - child.width, along(a.top, a.height, child.height, screen.height)),
      };
    }
    onPlaced(at & child);
    return at;
  }

  @override
  bool shouldRelayout(_Place old) =>
      old.anchor != anchor || old.screen != screen || old.side != side || old.align != align || old.offset != offset || old.over != over || old.width != width || old.minWidth != minWidth;
}

/// Reports its child's size after each layout.
class _Measure extends SingleChildRenderObjectWidget {
  const _Measure({required this.onSize, super.child});
  final void Function(Size) onSize;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasure(onSize);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasure renderObject) => renderObject.onSize = onSize;
}

class _RenderMeasure extends RenderProxyBox {
  _RenderMeasure(this.onSize);
  void Function(Size) onSize;

  @override
  void performLayout() {
    super.performLayout();
    onSize(size);
  }
}

class _RectClip extends CustomClipper<Rect> {
  _RectClip(this.rect);
  final Rect rect;
  @override
  Rect getClip(Size size) => rect;
  @override
  bool shouldReclip(_RectClip old) => old.rect != rect;
}

class _HoleClip extends CustomClipper<Path> {
  _HoleClip(this.hole);
  final Rect hole;
  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addRect(hole);
  @override
  bool shouldReclip(_HoleClip old) => old.hole != hole;
}

/// CSS `inset(top right bottom left round r)`.
class _InsetClip extends CustomClipper<RRect> {
  _InsetClip(this.inset, this.radius);
  final List<double> inset;
  final Radius radius;
  @override
  RRect getClip(Size size) {
    final r = Rect.fromLTRB(inset[3], inset[0], size.width - inset[1], size.height - inset[2]);
    return RRect.fromRectAndRadius(r, radius);
  }

  @override
  bool shouldReclip(_InsetClip old) =>
      old.radius != radius || old.inset[0] != inset[0] || old.inset[1] != inset[1] || old.inset[2] != inset[2] || old.inset[3] != inset[3];
}

/// The surface's drop shadow (the original's CSS `box-shadow`), drawn outside the glass only, so
/// the glass does not read it.
class _CardShadow extends CustomPainter {
  _CardShadow(this.rect, this.radius, this.opacity, {required this.dark});
  final Rect rect;
  final double radius, opacity;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(200))
      ..addRRect(shape));
    void cast(double dy, double blur, double alpha) {
      canvas.drawRRect(
        shape.shift(Offset(0, dy)),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, alpha * opacity)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2),
      );
    }

    if (dark) {
      cast(22, 55, 0.34);
    } else {
      cast(20, 48, 0.105);
      cast(3, 10, 0.045);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CardShadow old) => old.rect != rect || old.radius != radius || old.opacity != opacity || old.dark != dark;
}

/// Without glass: a plain frosted panel (the original's `data-glass-off` look).
class _PlainSurface extends StatelessWidget {
  const _PlainSurface({required this.radius, required this.dark, required this.child});
  final double radius;
  final bool dark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: dark
            ? const [BoxShadow(color: Color(0x57000000), offset: Offset(0, 22), blurRadius: 55)]
            : const [BoxShadow(color: Color(0x1B000000), offset: Offset(0, 20), blurRadius: 48), BoxShadow(color: Color(0x0B000000), offset: Offset(0, 3), blurRadius: 10)],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: dark ? const Color(0xDB171717) : const Color(0xDBFFFFFF),
              border: Border.all(color: dark ? const Color(0x24FFFFFF) : const Color(0x1A000000)),
              borderRadius: shape,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).inflate(4), Radius.circular(size.height / 2 + 4)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF3291FF),
    );
  }

  @override
  bool shouldRepaint(_Ring old) => false;
}

/// One choice on a popup's surface (a select's option, a menu's item): a 40 px row with 14 px
/// sides and 16 px corners, highlighted while it has the focus (the pointer over it gives it the
/// focus). It comes in at its [index] in the queue. Pressed, it lights the surface where it lands,
/// then runs [onSelected] and, unless told otherwise, shuts the popup.
class GlassPopupItem extends StatefulWidget {
  const GlassPopupItem({
    super.key,
    required this.index,
    required this.child,
    this.onSelected,
    this.enabled = true,
    this.closeOnSelect = true,
    this.highlight,
    this.color,
    this.semanticLabel,
    this.selected,
    this.checked,
  });

  final int index;
  final Widget child;
  final VoidCallback? onSelected;
  final bool enabled;
  final bool closeOnSelect;

  /// The row's background while highlighted. Left out: its text colour at 10%.
  final Color? highlight;

  /// Its text colour (a destructive item's red). Left out: the surface's.
  final Color? color;
  final String? semanticLabel;
  final bool? selected, checked;

  @override
  State<GlassPopupItem> createState() => _GlassPopupItemState();
}

class _GlassPopupItemState extends State<GlassPopupItem> {
  final _focus = FocusNode();
  bool _focused = false;
  GlassPopupScope? _scope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = GlassPopupScope.maybeOf(context);
    if (scope?.onItem != _scope?.onItem) {
      _scope?.onItem(widget.index, null);
      scope?.onItem(widget.index, _focus);
    }
    _scope = scope;
  }

  @override
  void dispose() {
    _scope?.onItem(widget.index, null);
    _focus.dispose();
    super.dispose();
  }

  void _choose({Offset? at}) {
    final scope = GlassPopupScope.maybeOf(context);
    if (!widget.enabled) return;
    final box = context.findRenderObject() as RenderBox?;
    final byKey = at == null;
    if (at == null && box != null && box.hasSize) scope?.onPick(box.localToGlobal(box.size.center(Offset.zero)));
    widget.onSelected?.call();
    if (widget.closeOnSelect) scope?.onClose(byKey: byKey);
  }

  @override
  Widget build(BuildContext context) {
    final scope = GlassPopupScope.maybeOf(context);
    final ink = widget.color ?? scope?.ink ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF171717);
    final reveal = scope?.revealOf(widget.index) ?? 1;
    final base = widget.enabled ? 1.0 : 0.4;
    final lit = _focused && widget.enabled;
    Widget row = Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: AlignmentDirectional.centerStart,
      decoration: BoxDecoration(
        color: lit ? (widget.highlight ?? (scope?.ink ?? ink).withValues(alpha: 0.1)) : null,
        borderRadius: BorderRadius.circular(16),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w500, height: 1.5, letterSpacing: 0),
        maxLines: 1,
        softWrap: false,
        child: IconTheme.merge(data: IconThemeData(color: ink, size: 16), child: widget.child),
      ),
    );
    row = Semantics(
      button: widget.checked == null && widget.selected == null,
      selected: widget.selected,
      checked: widget.checked,
      enabled: widget.enabled,
      label: widget.semanticLabel,
      onTap: widget.enabled ? _choose : null,
      child: FocusableActionDetector(
        focusNode: _focus,
        enabled: widget.enabled,
        mouseCursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
        onFocusChange: (f) => setState(() => _focused = f),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            _choose();
            return null;
          }),
        },
        // Only a pointer that moves lights an item: not one the list opened under.
        child: MouseRegion(
          onHover: (_) {
            if (widget.enabled && !_focus.hasFocus) _focus.requestFocus();
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: widget.enabled ? (d) => scope?.onPick(d.globalPosition) : null,
            onTapUp: widget.enabled ? (d) => _choose(at: d.globalPosition) : null,
            child: row,
          ),
        ),
      ),
    );
    if (reveal < 1 || base < 1) {
      row = Opacity(opacity: base * reveal, child: Transform.translate(offset: Offset(0, (1 - reveal) * 6), child: row));
    }
    return row;
  }
}

/// A hairline between items: 1 px of the text colour at 15%, 14 px in from the sides.
class GlassPopupSeparator extends StatelessWidget {
  const GlassPopupSeparator({super.key, this.index});

  /// Its place in the queue, if it comes in with the items.
  final int? index;

  @override
  Widget build(BuildContext context) {
    final scope = GlassPopupScope.maybeOf(context);
    final ink = scope?.ink ?? const Color(0xFF171717);
    final reveal = index == null ? 1.0 : (scope?.revealOf(index!) ?? 1);
    return Opacity(
      opacity: reveal,
      child: Container(
        height: 1,
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        color: ink.withValues(alpha: 0.15),
      ),
    );
  }
}

/// A soft white bloom around [child]'s own shape (CSS `drop-shadow(0 0 r white)`). While it shows,
/// the child is painted once, off screen (as [SnapshotWidget] does), and its picture drawn twice:
/// white at [alpha] and blurred by [sigma] under it, then as it is. (Painting the child itself
/// twice would take its kept layers from the first.)
class _Bloom extends SingleChildRenderObjectWidget {
  const _Bloom({required this.sigma, required this.alpha, required super.child});
  final double sigma, alpha;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBloom(sigma, alpha, MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, _RenderBloom r) => r
    ..sigma = sigma
    ..alpha = alpha
    ..dpr = MediaQuery.devicePixelRatioOf(context);
}

class _RenderBloom extends RenderProxyBox {
  _RenderBloom(this._sigma, this._alpha, this._dpr);

  double _sigma, _alpha, _dpr;
  set sigma(double v) {
    if (v == _sigma) return;
    _sigma = v;
    markNeedsPaint();
  }

  set alpha(double v) {
    if (v == _alpha) return;
    _alpha = v;
    markNeedsPaint();
  }

  set dpr(double v) {
    if (v == _dpr) return;
    _dpr = v;
    markNeedsPaint();
  }

  /// Content a little past the box (a glyph's overhang) is kept in the picture.
  static const _margin = 4.0;

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null || size.isEmpty || _alpha <= 0.004) return super.paint(context, offset);
    final bounds = (Offset.zero & size).inflate(_margin);
    final layer = OffsetLayer();
    final off = PaintingContext(layer, bounds);
    off.paintChild(c, Offset.zero);
    // ignore: invalid_use_of_protected_member
    off.stopRecordingIfNeeded();
    if (!layer.supportsRasterization()) {
      layer.dispose();
      return super.paint(context, offset);
    }
    final image = layer.toImageSync(bounds, pixelRatio: _dpr);
    layer.dispose();
    final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final dst = bounds.shift(offset);
    final white = ColorFilter.matrix([0, 0, 0, 0, 255, 0, 0, 0, 0, 255, 0, 0, 0, 0, 255, 0, 0, 0, _alpha, 0]);
    final bloom = Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = white;
    if (_sigma > 0.05) bloom.imageFilter = ui.ImageFilter.blur(sigmaX: _sigma, sigmaY: _sigma, tileMode: TileMode.decal);
    context.canvas
      ..drawImageRect(image, src, dst, bloom)
      ..drawImageRect(image, src, dst, Paint()..filterQuality = FilterQuality.medium);
    image.dispose();
  }
}
