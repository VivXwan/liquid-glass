import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'card.dart';

// The tuner (the site's glass-tuner.tsx): three views under one panel, as the site has them.
// * Lens: Glisse's "As a lens" (github.com/0kzh/glisse, MIT): a round glass to drag over a
//   picture, under its six sliders, drawn by the kit through its bezel bend.
// * Card: two stages over the Card demo's sliding rows, today's card above and the tuning below.
// * Dialog: the real GlassDialog, open inside a frame over a page of text, with a tuning of its own
//   and its dim.
// Sections, ranges, steps, defaults and presets are the site's; colours are kept per theme. Copy
// values puts the view's settings on the clipboard as Dart. The tuning of each view, the dialog's
// dim and the view are kept across launches (the site's localStorage), unless a capture sets them:
// TUNE_VIEW=lens|card|dialog, TUNE_DARK and TUNE_PRESET.

class _Tone {
  const _Tone(this.tint, this.tintAlpha, this.border, this.borderAlpha, this.shine);
  final Color tint, border;
  final double tintAlpha, borderAlpha, shine;
  _Tone copyWith({Color? tint, double? tintAlpha, Color? border, double? borderAlpha, double? shine}) =>
      _Tone(tint ?? this.tint, tintAlpha ?? this.tintAlpha, border ?? this.border, borderAlpha ?? this.borderAlpha, shine ?? this.shine);

  @override
  bool operator ==(Object o) => o is _Tone && o.tint == tint && o.tintAlpha == tintAlpha && o.border == border && o.borderAlpha == borderAlpha && o.shine == shine;

  @override
  int get hashCode => Object.hash(tint, tintAlpha, border, borderAlpha, shine);
}

class _Tuning {
  _Tuning(this.light, this.dark, this.values, this.bendMode, this.cursorLight);
  _Tone light, dark;
  final Map<String, double> values;
  GlassBendMode bendMode;
  bool cursorLight;

  _Tone tone(bool isDark) => isDark ? dark : light;

  @override
  bool operator ==(Object o) =>
      o is _Tuning && o.light == light && o.dark == dark && mapEquals(o.values, values) && o.bendMode == bendMode && o.cursorLight == cursorLight;

  @override
  int get hashCode => Object.hash(light, dark, bendMode, cursorLight);

  Map<String, Object> toJson() => {
        'light': _toneJson(light),
        'dark': _toneJson(dark),
        'values': values,
        'bendMode': bendMode.name,
        'cursorLight': cursorLight,
      };

  /// [base] with what [json] says over it: anything missing, unknown or of the wrong kind is
  /// left as [base] has it (the site's `merged`).
  static _Tuning merged(_Tuning base, Object? json) {
    if (json is! Map) return base;
    final values = json['values'];
    if (values is Map) {
      for (final key in base.values.keys) {
        final v = values[key];
        if (v is num && v.isFinite) base.values[key] = v.toDouble();
      }
    }
    base.light = _toneOf(base.light, json['light']);
    base.dark = _toneOf(base.dark, json['dark']);
    base.bendMode = GlassBendMode.values.firstWhere((m) => m.name == json['bendMode'], orElse: () => base.bendMode);
    if (json['cursorLight'] is bool) base.cursorLight = json['cursorLight'] as bool;
    return base;
  }
}

Map<String, Object> _toneJson(_Tone t) =>
    {'tint': t.tint.toARGB32(), 'tintAlpha': t.tintAlpha, 'border': t.border.toARGB32(), 'borderAlpha': t.borderAlpha, 'shine': t.shine};

_Tone _toneOf(_Tone base, Object? json) {
  if (json is! Map) return base;
  Color? colour(Object? v) => v is int ? Color(v) : null;
  double? number(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
  return base.copyWith(
    tint: colour(json['tint']),
    tintAlpha: number(json['tintAlpha']),
    border: colour(json['border']),
    borderAlpha: number(json['borderAlpha']),
    shine: number(json['shine']),
  );
}

/// Today's look: what GlassCard draws with no tuning (DEFAULTS).
_Tuning _today() => _Tuning(
      const _Tone(Color(0xFFFFFFFF), 0.85, Color(0xFF000000), 0.08, 0),
      const _Tone(Color(0xFF282828), 0.62, Color(0xFFFFFFFF), 0.08, 0),
      {
        'borderWidth': 0.5,
        'frostedRadius': 6,
        'frostedOverlay': 1,
        'frostEdge': 1,
        'saturation': 1.5,
        'clearBlur': 0.35,
        'clearBlurEdge': 2.2,
        'zoom': 1,
        'refract': 1,
        'bendDepth': 0.7,
        'bendCurve': 12,
        'dispersion': 0,
        'magnify': 0,
        'lighting': 0,
        'rim': 1,
        'rimWidth': 1,
        'bevel': 1,
        'fresnel': 1,
        'inner': 1,
        'reflection': 1,
        'caustic': 1,
        'shadow': 1,
        'shadowSoftness': 1,
        'shadowOffset': 1,
      },
      GlassBendMode.radial,
      false,
    );

/// The card's glass before 2.2.1: a heavier tint and frost, a wide deep bend, a white line.
_Tuning _previous() => _today()
  ..light = const _Tone(Color(0xFFFFFFFF), 0.7, Color(0xFFFFFFFF), 0.6, 0)
  ..dark = const _Tone(Color(0xFF000000), 0.7, Color(0xFFFFFFFF), 0.25, 0)
  ..values.addAll({'borderWidth': 1.3, 'frostedRadius': 10, 'saturation': 1, 'bendDepth': 1.35, 'bendCurve': 9.75});

/// Glisse's glass over a picture: a white tint at 0.6, a bezel 0.41 of half the card wide bent
/// by 2 with its colours split by 0.6, a lit rim.
_Tuning _glisse(double frostedRadius) => _today()
  ..light = const _Tone(Color(0xFFFFFFFF), 0.6, Color(0xFF000000), 0.08, 0.3)
  ..dark = const _Tone(Color(0xFF282828), 0.62, Color(0xFFFFFFFF), 0.08, 0.13)
  ..bendMode = GlassBendMode.bezel
  ..values.addAll({'borderWidth': 0.5, 'frostedRadius': frostedRadius, 'frostedOverlay': 1, 'frostEdge': 1, 'saturation': 1.5, 'refract': 2, 'bendDepth': 0.41, 'dispersion': 0.6, 'zoom': 1, 'magnify': 0});

/// The dialog's pane today: the glass of every surface that opens over the page, a heavier
/// frost and a bend close to the edge (DIALOG_DEFAULTS).
_Tuning _pane() => _today()
  ..light = const _Tone(Color(0xFFFFFFFF), 0.6, Color(0xFF000000), 0.08, 0)
  ..dark = const _Tone(Color(0xFF000000), 0.6, Color(0xFFFFFFFF), 0.79, 0)
  ..values.addAll({'borderWidth': 0.3, 'frostedRadius': 20.5, 'frostedOverlay': 0.89, 'frostEdge': 1.15, 'bendDepth': 0.7, 'bendCurve': 12});

const _dim = 0.3;

enum _View { lens, card, dialog }

final _cardPresets = <(String, _Tuning Function())>[
  ('Today', _today),
  ('Before 2.2.1', _previous),
  ('Glisse · Regular', () => _glisse(32)),
  ('Glisse · Default', () => _glisse(6)),
];
final _dialogPresets = <(String, _Tuning Function())>[
  ('Today', _pane),
  ('Card', _today),
  ('Card before 2.2.1', _previous),
];

/// Glisse's lens: its six settings, with its ranges, steps and starting values.
const _lensSpecs = [
  ('size', 'Size', 80.0, 240.0, 2.0, 150.0, 0),
  ('depth', 'Depth', 0.05, 1.0, 0.01, 0.55, 2),
  ('bend', 'Bend', -1.0, 3.0, 0.05, 1.7, 2),
  ('dispersion', 'Dispersion', 0.0, 3.0, 0.05, 1.4, 2),
  ('zoom', 'Zoom', 1.0, 2.0, 0.01, 1.29, 2),
  ('blur', 'Frost', 0.0, 12.0, 0.5, 0.0, 1),
];
Map<String, double> _lensDefaults() => {for (final s in _lensSpecs) s.$1: s.$6};

class _Control {
  const _Control(this.key, this.label, this.min, this.max, this.step, {this.digits = 2, this.hint});
  final String key, label;
  final double min, max, step;
  final int digits;
  final String Function(Map<String, double> v)? hint;
}

String _x(Map<String, double> _) => '×';

final _sections = <(String, String?, List<_Control>)>[
  (
    'Frost',
    'Radius is the reference’s: the blur is half of it. Clear blur only shows where the frost does not cover (overlay below 1, or radius 0).',
    [
      _Control('frostedRadius', 'Frosted radius', 0, 40, 0.5, digits: 1, hint: (v) => 'blur ${(v['frostedRadius']! / 2).toStringAsFixed(1)} px'),
      const _Control('frostedOverlay', 'Frosted overlay', 0, 1, 0.01),
      _Control('frostEdge', 'Rim frost', 0.1, 3, 0.05, hint: _x),
      const _Control('saturation', 'Saturation', 0, 2.5, 0.05),
      _Control('clearBlur', 'Clear blur · middle', 0, 6, 0.05, hint: (_) => 'mip'),
      _Control('clearBlurEdge', 'Clear blur · rim', 0, 6, 0.05, hint: (_) => 'mip'),
    ],
  ),
  (
    'Refraction',
    'Radial (the card’s own): the rim pulls what is behind towards the centre, strength × 6.5% of the window, depth × half the card; curve is how fast it fades. '
        'Edge (a button’s): along the rim, through a band 0.15 of the height × depth. Bezel (Glisse’s): straight in from the rim; depth is the bevel’s width as a '
        'share of half the card’s shorter side (0–1), strength Glisse’s bend (half of it × the bevel is the pull at the very edge), and dispersion and zoom are '
        'Glisse’s. Curve and magnify do nothing there.',
    [
      _Control('refract', 'Refract strength', 0, 3, 0.05, hint: _x),
      _Control('bendDepth', 'Bend depth', 0.05, 3, 0.01, hint: _x),
      _Control('bendCurve', 'Bend curve', 0.3, 12, 0.05, hint: (_) => 'exp'),
      const _Control('dispersion', 'Dispersion', 0, 3, 0.01),
      const _Control('magnify', 'Magnify', 0, 1, 0.01),
      _Control('zoom', 'Zoom', 1, 2, 0.01, hint: (_) => 'bezel'),
    ],
  ),
  (
    'Light',
    'Rim width is the thickness of the light along the edge; bevel widens the whole shaded rim.',
    [
      const _Control('lighting', 'Glass light', 0, 2, 0.05),
      _Control('rim', 'Rim light', 0, 3, 0.05, hint: _x),
      _Control('rimWidth', 'Rim width', 0.25, 4, 0.05, hint: _x),
      _Control('bevel', 'Bevel', 0.25, 3, 0.05, hint: _x),
      _Control('fresnel', 'Fresnel', 0, 5, 0.05, hint: _x),
      _Control('inner', 'Inner shade', 0, 3, 0.05, hint: _x),
      _Control('reflection', 'Top reflection', 0, 3, 0.05, hint: _x),
      _Control('caustic', 'Caustic', 0, 3, 0.05, hint: _x),
    ],
  ),
  (
    'Shadow',
    null,
    [
      _Control('shadow', 'Shadow', 0, 3, 0.05, hint: _x),
      _Control('shadowSoftness', 'Softness', 0.2, 3, 0.05, hint: _x),
      _Control('shadowOffset', 'Offset', 0, 3, 0.05, hint: _x),
    ],
  ),
];

typedef _Look = ({double tint, double blur, GlassOptics optics, List<ShadowLayer> shadows});

/// What a tuning draws on a page of this tone: the glass's tint, frost and optics, and [base]'s
/// shadow layers scaled by its shadow sliders.
_Look _look(_Tuning t, bool dark, List<ShadowLayer> base) {
  final v = t.values;
  final tone = t.tone(dark);
  final border = tone.border.withValues(alpha: tone.borderAlpha);
  final s = v['shadow']!, soft = v['shadowSoftness']!, off = v['shadowOffset']!;
  return (
    tint: tone.tintAlpha,
    blur: v['frostedRadius']! / 2,
    optics: GlassOptics(
      // On a dark page the colours are dark glass's own (a tintColor here would win over them).
      tintColor: dark ? null : tone.tint,
      borderColor: dark ? null : border,
      borderWidth: v['borderWidth'],
      frostMix: v['frostedOverlay'],
      frostEdge: v['frostEdge'],
      saturation: v['saturation'],
      clearBlur: v['clearBlur'],
      clearBlurEdge: v['clearBlurEdge'],
      refraction: v['refract'],
      bendMode: t.bendMode,
      bendDepth: v['bendDepth'],
      bendCurve: v['bendCurve'],
      dispersion: v['dispersion'],
      magnify: v['magnify'],
      zoom: v['zoom'],
      rimShine: tone.shine,
      light: v['lighting'],
      rim: v['rim'],
      rimWidth: v['rimWidth'],
      bevel: v['bevel'],
      fresnel: v['fresnel'],
      inner: v['inner'],
      reflection: v['reflection'],
      caustic: v['caustic'],
      cursorLight: t.cursorLight,
      dark: dark ? GlassDarkOptics(tint: tone.tintAlpha, tintColor: tone.tint, borderColor: border) : null,
    ),
    shadows: [for (final l in base) (y: l.y * off, blur: l.blur * soft, spread: l.spread, color: l.color.withValues(alpha: math.min(1.0, l.color.a * s)))],
  );
}

/// Glisse's lens as the kit draws it: a round clear glass whose bevel bends towards its middle,
/// tinted white at 0.03, not saturated, its rim shining at 0.8 (1 held), magnifying 0.16 more
/// as it is lifted.
GlassOptics _lensOptics(Map<String, double> lens, double lift, bool held) => GlassOptics(
      bendMode: GlassBendMode.bezel,
      bendDepth: lens['depth'],
      refraction: lens['bend'],
      dispersion: lens['dispersion'],
      zoom: lens['zoom']! + 0.16 * lift,
      rimShine: held ? 1 : 0.8,
      saturation: 1,
      tintColor: const Color(0xFFFFFFFF),
      // Glisse's 0.5 px edge line, under the light.
      borderColor: const Color(0x14000000),
      borderWidth: 0.5,
      light: 0,
      mirror: 0,
      cursorLight: false,
      shadow: 0,
    );

String _n(double v) {
  final s = v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  return s.contains('.') ? s : '$s.0';
}

String _hex(Color c) => '0x${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

/// A tuning's optics as Dart, [indent] in.
String _opticsCode(_Tuning t, String indent) {
  final v = t.values;
  final l = t.light, d = t.dark;
  final lines = <String>[
    // A tint colour also tints dark glass: white, the light glass's own, is left out.
    if (l.tint != const Color(0xFFFFFFFF)) 'tintColor: Color(${_hex(l.tint)}),',
    'borderColor: Color(${_hex(l.border.withValues(alpha: l.borderAlpha))}),',
    'borderWidth: ${_n(v['borderWidth']!)},',
    'frostMix: ${_n(v['frostedOverlay']!)},',
    'frostEdge: ${_n(v['frostEdge']!)},',
    'saturation: ${_n(v['saturation']!)},',
    'clearBlur: ${_n(v['clearBlur']!)},',
    'clearBlurEdge: ${_n(v['clearBlurEdge']!)},',
    'bendMode: GlassBendMode.${t.bendMode.name},',
    'refraction: ${_n(v['refract']!)},',
    'bendDepth: ${_n(v['bendDepth']!)},',
    'bendCurve: ${_n(v['bendCurve']!)},',
    'dispersion: ${_n(v['dispersion']!)},',
    'magnify: ${_n(v['magnify']!)},',
    'zoom: ${_n(v['zoom']!)},',
    'rimShine: ${_n(l.shine)},',
    'light: ${_n(v['lighting']!)},',
    'rim: ${_n(v['rim']!)},',
    'rimWidth: ${_n(v['rimWidth']!)},',
    'bevel: ${_n(v['bevel']!)},',
    'fresnel: ${_n(v['fresnel']!)},',
    'inner: ${_n(v['inner']!)},',
    'reflection: ${_n(v['reflection']!)},',
    'caustic: ${_n(v['caustic']!)},',
    'cursorLight: ${t.cursorLight},',
    'dark: GlassDarkOptics(tint: ${_n(d.tintAlpha)}, tintColor: Color(${_hex(d.tint)}), borderColor: Color(${_hex(d.border.withValues(alpha: d.borderAlpha))})),',
  ];
  return lines.map((x) => '$indent$x').join('\n');
}

String _shadowsCode(_Tuning t, List<ShadowLayer> base) {
  final v = t.values;
  if (v['shadow'] == 1 && v['shadowSoftness'] == 1 && v['shadowOffset'] == 1) return '';
  final b = StringBuffer('  shadows: [\n');
  for (final s in base) {
    b.writeln('    (y: ${_n(s.y * v['shadowOffset']!)}, blur: ${_n(s.blur * v['shadowSoftness']!)}, spread: ${_n(s.spread)}, '
        'color: Color(${_hex(s.color.withValues(alpha: math.min(1.0, s.color.a * v['shadow']!)))})),');
  }
  return '$b  ],\n';
}

/// The card's tuning as a GlassCard.
String _cardCode(_Tuning t) =>
    'GlassCard(\n  tint: ${_n(t.light.tintAlpha)},\n  blur: ${_n(t.values['frostedRadius']! / 2)},\n${_shadowsCode(t, GlassCard.shadow)}'
    '  optics: const GlassOptics(\n${_opticsCode(t, '    ')}\n  ),\n)';

/// The dialog's tuning as a GlassDialog, and the dim it opens with.
String _dialogCode(_Tuning t, double dim) =>
    '// showGlassDialog(context: context, dim: ${_n(dim)}, builder: (context) => …)\n'
    'GlassDialog(\n  tint: ${_n(t.light.tintAlpha)},\n  blur: ${_n(t.values['frostedRadius']! / 2)},\n${_shadowsCode(t, GlassDialog.shadow)}'
    '  optics: const GlassOptics(\n${_opticsCode(t, '    ')}\n  ),\n  children: [/* … */],\n)';

/// The lens as a GlassLayer.
String _lensCode(Map<String, double> lens) =>
    '// A ${_n(lens['size']!)} px circle.\n'
    'GlassLayer(\n  tint: 0.03,\n  blur: ${_n(lens['blur']!)},\n  swell: false,\n  optics: const GlassOptics(\n'
    '    bendMode: GlassBendMode.bezel,\n    bendDepth: ${_n(lens['depth']!)},\n    refraction: ${_n(lens['bend']!)},\n'
    '    dispersion: ${_n(lens['dispersion']!)},\n    zoom: ${_n(lens['zoom']!)},\n    rimShine: 0.8,\n    saturation: 1.0,\n'
    '    tintColor: Color(0xFFFFFFFF),\n    borderColor: Color(0x14000000),\n    borderWidth: 0.5,\n    light: 0.0,\n    mirror: 0.0,\n'
    '    cursorLight: false,\n    shadow: 0.0,\n  ),\n  child: SizedBox.square(dimension: ${_n(lens['size']!)}),\n)';

/// A thin slider with no marks (a step of 0.01 would draw hundreds).
final _sliderTheme = SliderThemeData(
  trackHeight: 2,
  tickMarkShape: SliderTickMarkShape.noTickMark,
  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
  activeTrackColor: const Color(0xFF3291FF),
  thumbColor: const Color(0xFF3291FF),
);

class TunerScene extends StatefulWidget {
  const TunerScene({super.key});

  @override
  State<TunerScene> createState() => _TunerSceneState();
}

class _TunerSceneState extends State<TunerScene> {
  _View _view = _View.values.firstWhere((v) => v.name == const String.fromEnvironment('TUNE_VIEW', defaultValue: 'lens'));
  bool? _darkSet;
  _Tuning _card = _cardPresets[const int.fromEnvironment('TUNE_PRESET')].$2();
  _Tuning _dialog = _pane();
  final _dimNow = ValueNotifier<double>(_dim);
  Map<String, double> _lens = _lensDefaults();
  bool _copied = false;

  /// The dialog's look, for the open pane (it lives on a route of its own).
  final _dialogLook = ValueNotifier<_Look?>(null);

  // Where the tuning is kept between launches (the site's keys).
  static const _store = 'glass-tuner', _dialogStore = 'glass-tuner-dialog', _lensStore = 'glass-tuner-lens', _viewStore = 'glass-tuner-view';

  /// A capture says what it shows: nothing kept is read then, nor written.
  static const _captured = bool.hasEnvironment('TUNE_VIEW') || bool.hasEnvironment('TUNE_PRESET') || bool.hasEnvironment('TUNE_DARK');
  Timer? _saving;

  @override
  void initState() {
    super.initState();
    if (!_captured) _load();
  }

  Future<void> _load() async {
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } on Object {
      return; // No store here: every launch starts from the defaults.
    }
    if (!mounted) return;
    Object? read(String key) {
      try {
        final raw = prefs.getString(key);
        return raw == null ? null : jsonDecode(raw);
      } on FormatException {
        return null;
      }
    }

    setState(() {
      _card = _Tuning.merged(_today(), read(_store));
      final dialog = read(_dialogStore);
      _dialog = _Tuning.merged(_pane(), dialog);
      if (dialog is Map && dialog['dim'] is num) _dimNow.value = (dialog['dim'] as num).toDouble().clamp(0.0, 1.0);
      final lens = read(_lensStore);
      if (lens is Map) {
        _lens = {
          for (final (key, _, min, max, _, home, _) in _lensSpecs) key: lens[key] is num ? (lens[key] as num).toDouble().clamp(min, max) : home,
        };
      }
      _view = _View.values.firstWhere((v) => v.name == prefs.getString(_viewStore), orElse: () => _view);
    });
  }

  /// Kept a moment after the last change, so a drag writes once.
  void _save() {
    if (_captured) return;
    _saving?.cancel();
    _saving = Timer(const Duration(milliseconds: 300), _write);
  }

  Future<void> _write() async {
    // Read now: this may run as the scene goes.
    final kept = {
      _store: jsonEncode(_card.toJson()),
      _dialogStore: jsonEncode({..._dialog.toJson(), 'dim': _dimNow.value}),
      _lensStore: jsonEncode(_lens),
      _viewStore: _view.name,
    };
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final MapEntry(:key, :value) in kept.entries) {
        await prefs.setString(key, value);
      }
    } on Object {
      // No store here.
    }
  }

  @override
  void dispose() {
    if (_saving?.isActive ?? false) {
      _saving!.cancel();
      _write();
    }
    _dimNow.dispose();
    _dialogLook.dispose();
    super.dispose();
  }

  bool get _dark => _darkSet ?? (const bool.fromEnvironment('TUNE_DARK') || const bool.fromEnvironment('DARK') || Theme.of(context).brightness == Brightness.dark);

  _Tuning get _tuning => _view == _View.dialog ? _dialog : _card;
  _Tuning get _base => _view == _View.dialog ? _pane() : _today();
  List<(String, _Tuning Function())> get _presets => _view == _View.dialog ? _dialogPresets : _cardPresets;

  void _set(VoidCallback change) {
    setState(() {
      change();
      _copied = false;
    });
    _save();
  }

  String get _code => switch (_view) {
        _View.lens => _lensCode(_lens),
        _View.card => _cardCode(_card),
        _View.dialog => _dialogCode(_dialog, _dimNow.value),
      };

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _code));
    if (!mounted) return;
    setState(() => _copied = true);
    Future<void>.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _reset() => _set(() {
        switch (_view) {
          case _View.lens:
            _lens = _lensDefaults();
          case _View.card:
            _card = _today();
          case _View.dialog:
            _dialog = _pane();
            _dimNow.value = _dim;
        }
      });

  @override
  Widget build(BuildContext context) {
    final dark = _dark;
    final page = dark ? const Color(0xFF08090A) : const Color(0xFFFBFBFC);
    final ink = dark ? const Color(0xFFF4F4F5) : const Color(0xFF0B0B0C);
    final muted = dark ? const Color(0xFF8E8F98) : const Color(0xFF66666E);
    final glass = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.clear;
    final dialogLook = _look(_dialog, dark, GlassDialog.shadow);
    // The open pane reads its look from here, after this frame.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) _dialogLook.value = dialogLook;
    });
    return Theme(
      data: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        useMaterial3: true,
        fontFamily: 'Geist',
        scaffoldBackgroundColor: page,
        extensions: [glass.copyWith(surface: page)],
      ),
      child: Builder(
        builder: (context) => Material(
          color: page,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: ink, fontFamily: 'Geist'),
            child: LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 900;
              final label = TextStyle(fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 0.9, color: muted);
              final stage = switch (_view) {
                _View.lens => _titled('AS A LENS', label, _LensStage(lens: _lens)),
                _View.dialog => _titled('DIALOG · OVER A PAGE OF TEXT', label, _DialogStage(look: _dialogLook, dim: _dimNow, dark: dark)),
                _View.card => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _titled('BEFORE · TODAY’S CARD', label, _CardStage(look: _look(_today(), dark, GlassCard.shadow), dark: dark)),
                      const SizedBox(height: 12),
                      _titled('AFTER · THE TUNING', label, _CardStage(look: _look(_card, dark, GlassCard.shadow), dark: dark)),
                    ],
                  ),
              };
              final panel = _panel(context, ink, muted, label, wide);
              if (wide) {
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 24, 12, 24), child: stage)),
                  SizedBox(width: 380, child: panel),
                ]);
              }
              return Column(children: [
                SizedBox(
                  height: box.maxHeight * 0.46,
                  child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 8), child: stage),
                ),
                Expanded(child: panel),
              ]);
            }),
          ),
        ),
      ),
    );
  }

  Widget _titled(String title, TextStyle label, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(title, style: label)), child],
      );

  Widget _panel(BuildContext context, Color ink, Color muted, TextStyle label, bool wide) {
    final t = _tuning, base = _base, dark = _dark;
    final tone = t.tone(dark), baseTone = base.tone(dark);
    void setTone(_Tone next) => _set(() => dark ? t.dark = next : t.light = next);
    Widget group(String title, String? note, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(top: 20),
          child: DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: muted.withValues(alpha: 0.2)))),
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
                Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
                if (note != null) Text(note, style: TextStyle(fontSize: 12, height: 1.4, color: muted)),
                const SizedBox(height: 4),
                ...children,
              ]),
            ),
          ),
        );
    Widget slider(_Control c) => _Slider(
          label: c.label,
          hint: c.hint?.call(t.values),
          value: t.values[c.key]!,
          home: base.values[c.key]!,
          min: c.min,
          max: c.max,
          step: c.step,
          digits: c.digits,
          ink: ink,
          muted: muted,
          onChanged: (v) => _set(() => t.values[c.key] = v),
        );
    Widget tabs<T>(String name, T value, List<(T, String)> options, ValueChanged<T> onChanged) => Row(children: [
          Expanded(child: Text(name, style: label, overflow: TextOverflow.ellipsis)),
          GlassTabs<T>(
            size: GlassTabsSize.sm,
            semanticLabel: name,
            value: value,
            onChanged: onChanged,
            options: [for (final (v, l) in options) GlassTabOption(value: v, label: l)],
          ),
        ]);

    return ListView(
      padding: EdgeInsets.fromLTRB(wide ? 12 : 16, wide ? 24 : 8, wide ? 24 : 16, 40),
      children: [
        Text('GlassCard tuner', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: ink)),
        const SizedBox(height: 4),
        Text(
          'Colours are kept per theme: switch the mode to tune the other one. Everything else is shared. When it looks right, copy the values.',
          style: TextStyle(fontSize: 13, height: 1.45, color: muted),
        ),
        const SizedBox(height: 16),
        tabs('VIEW', _view, const [(_View.lens, 'Lens'), (_View.card, 'Card'), (_View.dialog, 'Dialog')], (v) => _set(() => _view = v)),
        const SizedBox(height: 10),
        tabs('MODE', dark, const [(false, 'Light'), (true, 'Dark')], (v) => _set(() => _darkSet = v)),
        const SizedBox(height: 14),
        Row(spacing: 8, children: [
          GlassButton(
            onPressed: _reset,
            child: const Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [Icon(Icons.restart_alt, size: 14), Flexible(child: Text('Reset all'))]),
          ),
          Expanded(
            child: GlassButton(
              material: GlassMaterial.tinted,
              color: ink,
              onPressed: _copy,
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [Icon(_copied ? Icons.check : Icons.copy, size: 14), Flexible(child: Text(_copied ? 'Copied' : 'Copy values'))]),
            ),
          ),
        ]),
        if (_view == _View.lens)
          group(
            'As a lens',
            'Glisse’s lens: the same six settings, with its ranges and starting values, drawn by the kit’s engine with Glisse’s own bend. '
                'Drag the lens, or move it with the arrow keys; held, it grows and magnifies a little more.',
            [
              for (final (key, name, min, max, step, from, digits) in _lensSpecs)
                _Slider(
                  label: name,
                  value: _lens[key]!,
                  home: from,
                  min: min,
                  max: max,
                  step: step,
                  digits: digits,
                  ink: ink,
                  muted: muted,
                  onChanged: (v) => _set(() => _lens = {..._lens, key: v}),
                ),
            ],
          ),
        if (_view == _View.dialog)
          group(
            'Dialog',
            'The real GlassDialog, kept inside the frame, with a tuning of its own: the pane’s glass is the card’s under a heavier frost. '
                'Close it with its buttons or Escape and open it again with the button under it.',
            [
              ValueListenableBuilder(
                valueListenable: _dimNow,
                builder: (context, dim, _) => _Slider(
                  label: 'Dim',
                  value: dim,
                  home: _dim,
                  min: 0,
                  max: 1,
                  step: 0.01,
                  digits: 2,
                  ink: ink,
                  muted: muted,
                  onChanged: (v) {
                    _dimNow.value = v;
                    setState(() => _copied = false);
                    _save();
                  },
                ),
              ),
            ],
          ),
        if (_view != _View.lens) ...[
          group('Preset', 'Sets every slider below; colours for both themes.', [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (name, make) in _presets)
                ChoiceChip(
                  label: Text(name),
                  selected: make() == t,
                  showCheckmark: false,
                  onSelected: (_) => _set(() => _view == _View.dialog ? _dialog = make() : _card = make()),
                ),
            ]),
          ]),
          group('Colour', null, [
            _ColourAlpha(
              label: 'Tint color (RGB + alpha)',
              color: tone.tint,
              alpha: tone.tintAlpha,
              homeColor: baseTone.tint,
              homeAlpha: baseTone.tintAlpha,
              ink: ink,
              muted: muted,
              onChanged: (c, a) => setTone(tone.copyWith(tint: c, tintAlpha: a)),
            ),
            _ColourAlpha(
              label: 'Border color (RGB + alpha)',
              color: tone.border,
              alpha: tone.borderAlpha,
              homeColor: baseTone.border,
              homeAlpha: baseTone.borderAlpha,
              ink: ink,
              muted: muted,
              onChanged: (c, a) => setTone(tone.copyWith(border: c, borderAlpha: a)),
            ),
            slider(_Control('borderWidth', 'Border width', 0, 4, 0.1, digits: 1, hint: (_) => 'px')),
            _Slider(
              label: 'Rim shine (bezel)',
              value: tone.shine,
              home: baseTone.shine,
              min: 0,
              max: 1,
              step: 0.01,
              digits: 2,
              ink: ink,
              muted: muted,
              onChanged: (v) => setTone(tone.copyWith(shine: v)),
            ),
          ]),
          for (final (title, note, controls) in _sections)
            group(title, note, [
              if (title == 'Refraction')
                tabs('BEND MODE', t.bendMode, const [(GlassBendMode.radial, 'Radial'), (GlassBendMode.edge, 'Edge'), (GlassBendMode.bezel, 'Bezel')],
                    (v) => _set(() => t.bendMode = v)),
              ...controls.map(slider),
              if (title == 'Light')
                GlassCheckbox(
                  value: t.cursorLight,
                  size: GlassCheckboxSize.sm,
                  label: 'Rim light follows the cursor',
                  onChanged: (v) => _set(() => t.cursorLight = v),
                ),
            ]),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Code', style: TextStyle(fontSize: 12, color: muted)),
              children: [
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 288),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: muted.withValues(alpha: 0.25))),
                  padding: const EdgeInsets.all(12),
                  child: SingleChildScrollView(
                    child: SelectableText(_code, style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.5, color: muted)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A labelled slider (the site's Slider): its name and hint over it, its number and a way back
/// to its default once it has moved.
class _Slider extends StatelessWidget {
  const _Slider({
    required this.label,
    required this.value,
    required this.home,
    required this.min,
    required this.max,
    required this.step,
    required this.digits,
    required this.ink,
    required this.muted,
    required this.onChanged,
    this.hint,
  });

  final String label;
  final String? hint;
  final double value, home, min, max, step;
  final int digits;
  final Color ink, muted;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final moved = (value - home).abs() > 1e-9;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: label.toUpperCase(), style: const TextStyle(letterSpacing: 0.9)),
                if (hint != null) TextSpan(text: '  $hint', style: TextStyle(color: muted.withValues(alpha: 0.7))),
              ]),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (moved)
            SizedBox(
              width: 24,
              height: 20,
              child: IconButton(
                padding: EdgeInsets.zero,
                iconSize: 13,
                tooltip: 'Back to default: ${home.toStringAsFixed(digits)}',
                onPressed: () => onChanged(home),
                icon: Icon(Icons.undo, color: muted),
              ),
            ),
          Text(value.toStringAsFixed(digits), style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: ink, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
        SizedBox(
          height: 26,
          child: SliderTheme(
            data: _sliderTheme,
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: ((max - min) / step).round(),
              semanticFormatterCallback: (v) => '$label ${v.toStringAsFixed(digits)}',
              onChanged: (v) => onChanged(double.parse(v.toStringAsFixed(4))),
            ),
          ),
        ),
      ],
    );
  }
}

/// A colour and its alpha (the site's ColorAlpha): a swatch that opens a picker, and a slider.
class _ColourAlpha extends StatelessWidget {
  const _ColourAlpha({
    required this.label,
    required this.color,
    required this.alpha,
    required this.homeColor,
    required this.homeAlpha,
    required this.ink,
    required this.muted,
    required this.onChanged,
  });

  final String label;
  final Color color, homeColor, ink, muted;
  final double alpha, homeAlpha;
  final void Function(Color color, double alpha) onChanged;

  @override
  Widget build(BuildContext context) {
    final moved = color != homeColor || alpha != homeAlpha;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(label.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 0.9, color: muted))),
        if (moved)
          SizedBox(
            width: 24,
            height: 20,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 13,
              tooltip: 'Back to default',
              onPressed: () => onChanged(homeColor, homeAlpha),
              icon: Icon(Icons.undo, color: muted),
            ),
          ),
        Text(alpha.toStringAsFixed(2), style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: ink)),
      ]),
      const SizedBox(height: 4),
      Row(children: [
        Semantics(
          button: true,
          label: '$label: colour',
          child: GestureDetector(
            onTap: () async {
              final picked = await _pickColour(context, color);
              if (picked != null) onChanged(picked, alpha);
            },
            child: Container(
              width: 32,
              height: 32,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: muted.withValues(alpha: 0.3))),
              child: DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6))),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SliderTheme(
            data: _sliderTheme,
            child: Slider(
              value: alpha,
              divisions: 100,
              semanticFormatterCallback: (v) => '$label: alpha ${v.toStringAsFixed(2)}',
              onChanged: (v) => onChanged(color, double.parse(v.toStringAsFixed(2))),
            ),
          ),
        ),
      ]),
    ]);
  }
}

String _rgb(Color c) => c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase();

/// A colour picker in a glass dialog: hue, saturation and brightness, or a hex value.
Future<Color?> _pickColour(BuildContext context, Color from) async {
  final hsv = ValueNotifier(HSVColor.fromColor(from.withValues(alpha: 1)));
  final hex = TextEditingController(text: _rgb(from));
  final ok = await showGlassDialog<bool>(
    context: context,
    builder: (context) => GlassDialog(
      width: 340,
      children: [
        const GlassDialogTitle('Colour'),
        ValueListenableBuilder(
          valueListenable: hsv,
          builder: (context, c, _) {
            Widget channel(String name, double value, double max, HSVColor Function(double) at) => Row(children: [
                  SizedBox(width: 82, child: Text(name, style: const TextStyle(fontSize: 13))),
                  Expanded(
                    child: SliderTheme(
                      data: _sliderTheme,
                      child: Slider(
                        value: value,
                        max: max,
                        onChanged: (v) {
                          hsv.value = at(v);
                          hex.text = _rgb(hsv.value.toColor());
                        },
                      ),
                    ),
                  ),
                ]);
            return Column(spacing: 4, children: [
              Container(height: 44, decoration: BoxDecoration(color: c.toColor(), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x22000000)))),
              channel('Hue', c.hue, 360, (v) => c.withHue(v)),
              channel('Saturation', c.saturation, 1, (v) => c.withSaturation(v)),
              channel('Brightness', c.value, 1, (v) => c.withValue(v)),
            ]);
          },
        ),
        GlassDialogField(controller: hex, semanticLabel: 'Hex', hintText: 'RRGGBB', onSubmitted: (_) => Navigator.of(context).pop(true)),
        const GlassDialogFooter(children: [
          GlassDialogClose<bool>(value: false, child: Text('Cancel')),
          GlassDialogClose<bool>(value: true, variant: GlassDialogCloseVariant.solid, child: Text('Choose')),
        ]),
      ],
    ),
  );
  final typed = hex.text.replaceAll('#', '').trim();
  final value = int.tryParse(typed, radix: 16);
  final chosen = value != null && typed.length == 6 ? Color(0xFF000000 | value) : hsv.value.toColor();
  hsv.dispose();
  hex.dispose();
  return ok == true ? chosen : null;
}

/// A stage of the Card view: the Card demo's two rows of colour sliding behind the weather and
/// calendar cards, in the tuning's glass.
class _CardStage extends StatefulWidget {
  const _CardStage({required this.look, required this.dark});
  final _Look look;
  final bool dark;

  @override
  State<_CardStage> createState() => _CardStageState();
}

class _CardStageState extends State<_CardStage> with SingleTickerProviderStateMixin {
  late final _ticker = createTicker((now) => _t.value = now.inMicroseconds / 1e6);
  final _t = ValueNotifier<double>(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _ticker.stop();
      _t.value = 0;
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  static const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  @override
  Widget build(BuildContext context) {
    final stage = widget.dark ? const Color(0xFF121315) : const Color(0xFFECECEE);
    final today = DateTime.now();
    final l = widget.look;
    Widget card(double w, double pad, Widget face) => GlassCard(
          tint: l.tint,
          blur: l.blur,
          optics: l.optics,
          shadows: l.shadows,
          width: w,
          height: 176,
          padding: EdgeInsets.all(pad),
          child: face,
        );
    return GlassScope(
      surface: stage,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: ColoredBox(
          color: stage,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 272),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (r) => const LinearGradient(
                      colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
                      stops: [0, 0.12, 0.88, 1],
                    ).createShader(r),
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        maxWidth: double.infinity,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 12,
                          children: [ColourRow(t: _t, shift: 0, seconds: 40), ColourRow(t: _t, shift: 3, seconds: 48, reverse: true)],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 12),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 20,
                    runSpacing: 20,
                    children: [
                      card(176, 16, const WeatherFace()),
                      card(256, 20, CalendarFace(day: _days[today.weekday - 1], date: '${today.day}')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The Lens view's picture and Glisse's lens over it, to drag (or move with the arrow keys).
class _LensStage extends StatefulWidget {
  const _LensStage({required this.lens});
  final Map<String, double> lens;

  @override
  State<_LensStage> createState() => _LensStageState();
}

class _LensStageState extends State<_LensStage> with SingleTickerProviderStateMixin {
  Offset _at = Offset.zero;
  bool _held = false;

  /// How far the lens is lifted, 0 at rest to 1 held, eased frame by frame (Glisse's own easing:
  /// 0.18 of the way each 60th of a second).
  double _lift = 0;
  late final _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  Size _room = Size.zero;

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 1 / 60 : (now - _last).inMicroseconds / 1e6;
    _last = now;
    final to = _held ? 1.0 : 0.0;
    setState(() => _lift = (to - _lift).abs() < 0.01 ? to : _lift + (to - _lift) * (1 - math.pow(1 - 0.18, dt * 60)));
    if (_lift == to) {
      _ticker.stop();
      _last = Duration.zero;
    }
  }

  void _hold(bool held) {
    setState(() => _held = held);
    if (!_ticker.isActive) _ticker.start();
  }

  double get _size => widget.lens['size']! * (1 + 0.06 * _lift);

  /// No further than the picture's edge: past it, there is nothing of it to bend.
  Offset _kept(Offset to) {
    final spare = 2 + 0.04 * _size;
    final hx = math.max(0.0, _room.width / 2 - _size / 2 - spare), hy = math.max(0.0, _room.height / 2 - _size / 2 - spare);
    return Offset(to.dx.clamp(-hx, hx), to.dy.clamp(-hy, hy));
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = _size;
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: SizedBox(
        height: 420,
        child: LayoutBuilder(builder: (context, box) {
          _room = box.biggest;
          final w = box.maxWidth, h = box.maxHeight;
          return GlassScope(
            surface: const Color(0xFF1D6FD8),
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                // The picture: sky, a sun, clouds, hills, fine lines and type to bend.
                const Positioned.fill(child: ColoredBox(color: Color(0xFF1D6FD8))),
                Positioned(left: 0, right: 0, top: 0, height: h / 2, child: const ColoredBox(color: Color(0xFF0B3F9C))),
                Positioned(left: 0, right: 0, top: h / 4, height: h / 4, child: const ColoredBox(color: Color(0xFF1557BF))),
                Positioned(
                  left: 0.38 * w,
                  top: 0.12 * h,
                  child: Container(width: 96, height: 96, decoration: const BoxDecoration(color: Color(0xFFFFD60A), shape: BoxShape.circle)),
                ),
                for (final (x, y, cw) in const [(0.08, 0.16, 120.0), (0.58, 0.10, 168.0), (0.74, 0.34, 96.0)])
                  Positioned(
                    left: x * w,
                    top: y * h,
                    child: Container(width: cw, height: 36, decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(18))),
                  ),
                for (final (c, x, hw, b) in const [(Color(0xFF1F7A4D), -0.12, 0.62, -0.46), (Color(0xFF2F9E5B), 0.30, 0.70, -0.52), (Color(0xFF7CCF6A), 0.64, 0.58, -0.58)])
                  Positioned(
                    left: x * w,
                    bottom: b * h,
                    child: Container(width: hw * w, height: hw * w, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                  ),
                for (var i = 0; i < 13; i++)
                  Positioned(left: (i + 1) * 0.0714 * w, top: 0, bottom: 0, child: const SizedBox(width: 1, child: ColoredBox(color: Color(0x40FFFFFF)))),
                for (var i = 0; i < 7; i++)
                  Positioned(top: (i + 1) * 0.125 * h, left: 0, right: 0, child: const SizedBox(height: 1, child: ColoredBox(color: Color(0x40FFFFFF)))),
                Positioned(
                  left: 0.07 * w,
                  top: 0.44 * h,
                  child: const Text('Liquid Glass', style: TextStyle(color: Colors.white, fontSize: 64, height: 1, fontWeight: FontWeight.w600, letterSpacing: -2.56)),
                ),
                Positioned(
                  left: 0.07 * w,
                  top: 0.62 * h,
                  width: math.min(w * 0.86, 460),
                  child: const Text(
                    'Light bends at the rim of the glass, most at the very edge, and each colour a little further than the last.',
                    style: TextStyle(color: Color(0xD9FFFFFF), fontSize: 15, height: 1.375, fontWeight: FontWeight.w500),
                  ),
                ),
                // The lens.
                Positioned(
                  left: w / 2 - size / 2 + _at.dx,
                  top: h / 2 - size / 2 + _at.dy,
                  child: Focus(
                    onKeyEvent: (node, e) {
                      if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
                      final step = HardwareKeyboard.instance.isShiftPressed ? 40.0 : 10.0;
                      final move = switch (e.logicalKey) {
                        LogicalKeyboardKey.arrowLeft => Offset(-step, 0),
                        LogicalKeyboardKey.arrowRight => Offset(step, 0),
                        LogicalKeyboardKey.arrowUp => Offset(0, -step),
                        LogicalKeyboardKey.arrowDown => Offset(0, step),
                        _ => null,
                      };
                      if (move == null) return KeyEventResult.ignored;
                      setState(() => _at = _kept(_at + move));
                      return KeyEventResult.handled;
                    },
                    child: Semantics(
                      label: 'Lens. Move it with the arrow keys.',
                      image: true,
                      child: MouseRegion(
                        cursor: _held ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
                        child: GestureDetector(
                          onPanDown: (_) => _hold(true),
                          onPanUpdate: (d) => setState(() => _at = _kept(_at + d.delta)),
                          onPanEnd: (_) => _hold(false),
                          onPanCancel: () => _hold(false),
                          child: GlassLayer(
                            tint: 0.03,
                            blur: widget.lens['blur']!,
                            swell: false,
                            pull: false,
                            optics: _lensOptics(widget.lens, _lift, _held),
                            child: SizedBox.square(dimension: size),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

const _paragraphs = [
  'A dialog asks the page to wait. The page does not go away: it dims, it stops answering, and it stays where it was, so that when the dialog is gone you are exactly where you left off. What you see through the pane is the measure of how well that works.',
  'Too clear, and the words behind compete with the words on top. Every line of the article shows through the question you are being asked, and neither can be read. Too frosted, and the pane is a grey box that could be anywhere: nothing ties it to the page it interrupted.',
  'Between the two there is a narrow range where the text behind is still text, soft enough to sit back, sharp enough to tell you what it is. The tint decides how much of it survives, the frost how soft it is, and the bend at the rim whether the edge of the pane reads as glass or as a line.',
  'Colour behaves differently from type. A heading in the brand colour, a highlighted phrase, a red warning: each comes through a tinted pane as a stain of its own hue, larger than the thing that made it. More saturation makes that livelier, and harder to ignore.',
  'So the numbers are tuned against a real page, not a flat one. Open the dialog over the densest paragraph you have, in both themes, and read the question on it out loud. If you stumble, the glass is too clear.',
];
const _highlight = 'the text behind is still text';

/// The Dialog view: an article in the page's own colours, and the kit's dialog open over it,
/// kept inside the frame (on a navigator of the frame's own) from the start.
class _DialogStage extends StatefulWidget {
  const _DialogStage({required this.look, required this.dim, required this.dark});
  final ValueListenable<_Look?> look;
  final ValueListenable<double> dim;
  final bool dark;

  @override
  State<_DialogStage> createState() => _DialogStageState();
}

class _DialogStageState extends State<_DialogStage> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  void _open() {
    final context = _navigator.currentContext;
    if (context == null) return;
    showGlassDialog<void>(
      context: context,
      useRootNavigator: false,
      // As the site's: nothing takes the focus as it opens (initialFocus="none"), and a press outside does not close it, only its buttons or Escape.
      alert: true,
      focusFirst: false,
      dimListenable: widget.dim,
      builder: (context) => ValueListenableBuilder(
        valueListenable: widget.look,
        builder: (context, look, _) => GlassDialog(
          tint: look?.tint,
          blur: look?.blur,
          optics: look?.optics,
          shadows: look?.shadows ?? GlassDialog.shadow,
          children: const [
            GlassDialogTitle('Publish this article?'),
            GlassDialogDescription('It goes out to 1,240 subscribers at once. You can still edit it afterwards, but the email cannot be taken back.'),
            GlassDialogFooter(children: [
              GlassDialogClose<void>(child: Text('Not yet')),
              GlassDialogClose<void>(variant: GlassDialogCloseVariant.solid, child: Text('Publish')),
            ]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final page = dark ? const Color(0xFF08090A) : const Color(0xFFFBFBFC);
    final ink = dark ? const Color(0xFFF4F4F5) : const Color(0xFF0B0B0C);
    final muted = dark ? const Color(0xFF8E8F98) : const Color(0xFF66666E);
    TextSpan marked(String text) {
      final at = text.indexOf(_highlight);
      if (at < 0) return TextSpan(text: text);
      return TextSpan(children: [
        TextSpan(text: text.substring(0, at)),
        TextSpan(text: _highlight, style: const TextStyle(backgroundColor: Color(0xFFFFD60A), color: Color(0xFF171717))),
        TextSpan(text: text.substring(at + _highlight.length)),
      ]);
    }

    return Container(
      height: 560,
      decoration: BoxDecoration(
        color: page,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: dark ? const Color(0x13FFFFFF) : const Color(0x14000000)),
      ),
      clipBehavior: Clip.antiAlias,
      child: GlassScope(
        surface: page,
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          removeBottom: true,
          removeLeft: true,
          removeRight: true,
          child: Navigator(
            key: _navigator,
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              pageBuilder: (context, _, _) => Stack(
                children: [
                  // The article behind: plain type, a heading, a phrase in the brand colour and
                  // a marked one.
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          maxHeight: double.infinity,
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 14,
                              children: [
                                Text('FIELD NOTES · 12 MIN READ', style: TextStyle(fontFamily: 'monospace', fontSize: 11, letterSpacing: 0.9, color: muted)),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 440),
                                  child: Text('What a pane of glass does to the page behind it', style: TextStyle(fontSize: 30, height: 1.08, letterSpacing: -0.6, color: ink)),
                                ),
                                for (final (i, p) in _paragraphs.indexed)
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 620),
                                    child: Text.rich(
                                      marked(p),
                                      style: TextStyle(
                                        fontSize: 15,
                                        height: 1.6,
                                        color: i == 3 ? const Color(0xFF3291FF) : ink,
                                        fontWeight: i == 3 ? FontWeight.w500 : FontWeight.w400,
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
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 24,
                    child: Center(child: GlassButton(size: GlassButtonSize.lg, onPressed: _open, child: const Text('Open the dialog'))),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
