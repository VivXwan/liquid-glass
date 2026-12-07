import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

// The tuner (the site's glass-tuner.tsx, its Card view): a GlassCard over a picture and a page of
// text, under sliders for every value of its look, live; the settings copied out as Dart. Its
// sections, ranges, steps and presets are the site's. Colours are kept per theme; everything else
// is shared. TUNE_DARK / TUNE_PRESET for captures.

class _Tone {
  const _Tone(this.tint, this.tintAlpha, this.border, this.borderAlpha, this.shine);
  final Color tint, border;
  final double tintAlpha, borderAlpha, shine;
  _Tone copyWith({Color? tint, double? tintAlpha, Color? border, double? borderAlpha, double? shine}) =>
      _Tone(tint ?? this.tint, tintAlpha ?? this.tintAlpha, border ?? this.border, borderAlpha ?? this.borderAlpha, shine ?? this.shine);
}

/// Every number of the look, by the site's names.
typedef _Values = Map<String, double>;

class _Tuning {
  _Tuning(this.light, this.dark, this.values, this.bendMode, this.cursorLight);
  _Tone light, dark;
  final _Values values;
  GlassBendMode bendMode;
  bool cursorLight;
  _Tuning copy() => _Tuning(light, dark, Map.of(values), bendMode, cursorLight);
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

final _presets = <(String, _Tuning Function())>[
  ('Today', _today),
  ('Before 2.2.1', _previous),
  ('Glisse · Regular', () => _glisse(32)),
  ('Glisse · Default', () => _glisse(6)),
];

class _Control {
  const _Control(this.key, this.label, this.min, this.max, this.step, {this.digits = 2, this.hint});
  final String key, label;
  final double min, max, step;
  final int digits;
  final String Function(_Values v)? hint;
}

String _x(_Values _) => '×';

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
    'Radial (the card’s own): the rim pulls what is behind towards the centre. Edge (a button’s): along the rim. Bezel (Glisse’s): straight in from the rim; depth is the bevel’s width as a share of half the shorter side, and zoom and rim shine are its own. Curve and magnify do nothing there.',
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

const _swatches = [Color(0xFFFFFFFF), Color(0xFFFFF4E0), Color(0xFFFFE4EC), Color(0xFFE3F0FF), Color(0xFFE2F7EC), Color(0xFF282828), Color(0xFF000000)];

/// What a tuning draws: the card's tint, frost, optics and shadow on a page of this tone.
({double tint, double blur, GlassOptics optics, List<({double y, double blur, double spread, Color color})> shadows}) _look(_Tuning t, bool dark) {
  final v = t.values;
  final tone = dark ? t.dark : t.light;
  final border = tone.border.withValues(alpha: tone.borderAlpha);
  final optics = GlassOptics(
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
  );
  final s = v['shadow']!, soft = v['shadowSoftness']!, off = v['shadowOffset']!;
  return (
    tint: tone.tintAlpha,
    blur: v['frostedRadius']! / 2,
    optics: optics,
    shadows: [
      for (final l in GlassCard.shadow)
        (y: l.y * off, blur: l.blur * soft, spread: l.spread, color: l.color.withValues(alpha: math.min(1.0, l.color.a * s))),
    ],
  );
}

String _n(double v) {
  final s = v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  return s.contains('.') ? s : '$s.0';
}

String _hex(Color c) => '0x${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

/// The tuning as Dart, ready for a GlassCard.
String _code(_Tuning t) {
  final v = t.values;
  final l = t.light, d = t.dark;
  final b = StringBuffer()
    ..writeln('GlassCard(')
    ..writeln('  tint: ${_n(l.tintAlpha)},')
    ..writeln('  blur: ${_n(v['frostedRadius']! / 2)},');
  if (v['shadow'] != 1 || v['shadowSoftness'] != 1 || v['shadowOffset'] != 1) {
    b.writeln('  shadows: [');
    for (final s in GlassCard.shadow) {
      b.writeln('    (y: ${_n(s.y * v['shadowOffset']!)}, blur: ${_n(s.blur * v['shadowSoftness']!)}, spread: ${_n(s.spread)}, '
          'color: Color(${_hex(s.color.withValues(alpha: math.min(1.0, s.color.a * v['shadow']!)))})),');
    }
    b.writeln('  ],');
  }
  b.writeln('  optics: const GlassOptics(');
  // White is the card's own light tint; another colour would also tint dark glass.
  if (l.tint != const Color(0xFFFFFFFF)) b.writeln('    tintColor: Color(${_hex(l.tint)}),');
  b
    ..writeln('    borderColor: Color(${_hex(l.border.withValues(alpha: l.borderAlpha))}),')
    ..writeln('    borderWidth: ${_n(v['borderWidth']!)},')
    ..writeln('    frostMix: ${_n(v['frostedOverlay']!)},')
    ..writeln('    frostEdge: ${_n(v['frostEdge']!)},')
    ..writeln('    saturation: ${_n(v['saturation']!)},')
    ..writeln('    clearBlur: ${_n(v['clearBlur']!)},')
    ..writeln('    clearBlurEdge: ${_n(v['clearBlurEdge']!)},')
    ..writeln('    bendMode: GlassBendMode.${t.bendMode.name},')
    ..writeln('    refraction: ${_n(v['refract']!)},')
    ..writeln('    bendDepth: ${_n(v['bendDepth']!)},')
    ..writeln('    bendCurve: ${_n(v['bendCurve']!)},')
    ..writeln('    dispersion: ${_n(v['dispersion']!)},')
    ..writeln('    magnify: ${_n(v['magnify']!)},')
    ..writeln('    zoom: ${_n(v['zoom']!)},')
    ..writeln('    rimShine: ${_n(l.shine)},')
    ..writeln('    light: ${_n(v['lighting']!)},')
    ..writeln('    rim: ${_n(v['rim']!)},')
    ..writeln('    rimWidth: ${_n(v['rimWidth']!)},')
    ..writeln('    bevel: ${_n(v['bevel']!)},')
    ..writeln('    fresnel: ${_n(v['fresnel']!)},')
    ..writeln('    inner: ${_n(v['inner']!)},')
    ..writeln('    reflection: ${_n(v['reflection']!)},')
    ..writeln('    caustic: ${_n(v['caustic']!)},')
    ..writeln('    cursorLight: ${t.cursorLight},')
    ..writeln('    dark: GlassDarkOptics(tint: ${_n(d.tintAlpha)}, tintColor: Color(${_hex(d.tint)}), '
        'borderColor: Color(${_hex(d.border.withValues(alpha: d.borderAlpha))})),')
    ..writeln('  ),')
    ..write(')');
  return b.toString();
}

/// A thin slider with no marks (a step of 0.01 would draw hundreds).
final _sliderTheme = SliderThemeData(
  trackHeight: 2,
  tickMarkShape: SliderTickMarkShape.noTickMark,
  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
);

class TunerScene extends StatefulWidget {
  const TunerScene({super.key});

  @override
  State<TunerScene> createState() => _TunerSceneState();
}

class _TunerSceneState extends State<TunerScene> {
  late bool _dark;
  String _preset = _presets[const int.fromEnvironment('TUNE_PRESET')].$1;
  late _Tuning _t = _presets.firstWhere((p) => p.$1 == _preset).$2();
  final _today0 = _today();
  bool _copied = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dark = const bool.fromEnvironment('TUNE_DARK') || const bool.fromEnvironment('DARK') || Theme.of(context).brightness == Brightness.dark;
  }

  void _set(VoidCallback change) => setState(() {
        change();
        _copied = false;
      });

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _code(_t)));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final page = _dark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final ink = _dark ? Colors.white : const Color(0xFF171717);
    final muted = _dark ? const Color(0xFFA3A3A3) : const Color(0xFF737373);
    final glass = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.clear;
    return Theme(
      data: ThemeData(
        brightness: _dark ? Brightness.dark : Brightness.light,
        useMaterial3: true,
        fontFamily: 'Geist',
        scaffoldBackgroundColor: page,
        extensions: [glass.copyWith(surface: page)],
      ),
      child: Builder(
        builder: (context) => Material(
          color: page,
          child: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth >= 900;
            final stage = _Stage(look: _look(_t, _dark), ink: ink);
            final panel = _panel(context, ink, muted);
            if (wide) {
              return Row(children: [
                Expanded(child: stage),
                SizedBox(width: 380, child: panel),
              ]);
            }
            return Column(children: [
              SizedBox(height: math.min(320, box.maxHeight * 0.42), child: stage),
              Expanded(child: panel),
            ]);
          }),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, Color ink, Color muted) {
    final label = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.9, color: muted);
    final tone = _dark ? _t.dark : _t.light;
    void setTone(_Tone next) => _set(() => _dark ? _t.dark = next : _t.light = next);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Text('GlassCard tuner', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink)),
        const SizedBox(height: 4),
        Text('Colours are kept per theme: switch the mode to tune the other one. Everything else is shared. Copy the values when it looks right.',
            style: TextStyle(fontSize: 13, height: 1.4, color: muted)),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          GlassButton(
            size: GlassButtonSize.sm,
            onPressed: _copy,
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [Icon(_copied ? Icons.check : Icons.copy, size: 14), Text(_copied ? 'Copied' : 'Copy values')]),
          ),
          GlassButton(
            size: GlassButtonSize.sm,
            onPressed: () => _set(() => _t = _presets.firstWhere((p) => p.$1 == _preset).$2()),
            child: const Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [Icon(Icons.restart_alt, size: 14), Text('Reset all')]),
          ),
          GlassTabs<bool>(
            size: GlassTabsSize.sm,
            semanticLabel: 'Mode',
            value: _dark,
            onChanged: (v) => _set(() => _dark = v),
            options: const [GlassTabOption(value: false, label: 'Light'), GlassTabOption(value: true, label: 'Dark')],
          ),
        ]),
        const SizedBox(height: 20),
        Text('PRESET', style: label),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (name, make) in _presets)
            ChoiceChip(
              label: Text(name),
              selected: _preset == name,
              onSelected: (_) => _set(() {
                _preset = name;
                _t = make();
              }),
            ),
        ]),
        const SizedBox(height: 20),
        Text('COLOUR · ${_dark ? 'DARK' : 'LIGHT'}', style: label),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final c in _swatches)
            GestureDetector(
              onTap: () => setTone(tone.copyWith(tint: c)),
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(color: tone.tint == c ? const Color(0xFF3291FF) : muted.withValues(alpha: 0.4), width: tone.tint == c ? 2.5 : 1),
                ),
              ),
            ),
        ]),
        _row('Tint', tone.tintAlpha, 0, 1, 0.01, 2, ink, muted, (v) => setTone(tone.copyWith(tintAlpha: v)), (_dark ? _today0.dark : _today0.light).tintAlpha),
        _row('Line', tone.borderAlpha, 0, 1, 0.01, 2, ink, muted, (v) => setTone(tone.copyWith(borderAlpha: v)), (_dark ? _today0.dark : _today0.light).borderAlpha),
        Row(children: [
          Text('Line colour', style: TextStyle(fontSize: 13, color: ink)),
          const Spacer(),
          for (final c in const [Color(0xFF000000), Color(0xFFFFFFFF)])
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: GestureDetector(
                onTap: () => setTone(tone.copyWith(border: c)),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: c,
                    shape: BoxShape.circle,
                    border: Border.all(color: tone.border == c ? const Color(0xFF3291FF) : muted.withValues(alpha: 0.4), width: tone.border == c ? 2.5 : 1),
                  ),
                ),
              ),
            ),
        ]),
        _row('Line width', _t.values['borderWidth']!, 0, 3, 0.05, 2, ink, muted, (v) => _set(() => _t.values['borderWidth'] = v), _today0.values['borderWidth']!),
        _row('Rim shine (bezel)', tone.shine, 0, 1, 0.01, 2, ink, muted, (v) => setTone(tone.copyWith(shine: v)), 0),
        const SizedBox(height: 12),
        Text('BEND', style: label),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: GlassTabs<GlassBendMode>(
          size: GlassTabsSize.sm,
          semanticLabel: 'Bend',
          value: _t.bendMode,
          onChanged: (v) => _set(() => _t.bendMode = v),
          options: const [
            GlassTabOption(value: GlassBendMode.radial, label: 'Radial'),
            GlassTabOption(value: GlassBendMode.edge, label: 'Edge'),
            GlassTabOption(value: GlassBendMode.bezel, label: 'Bezel'),
          ],
        ),
        ),
        for (final (title, note, controls) in _sections) ...[
          const SizedBox(height: 20),
          Text(title.toUpperCase(), style: label),
          if (note != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(note, style: TextStyle(fontSize: 12, height: 1.4, color: muted))),
          const SizedBox(height: 4),
          for (final c in controls)
            _row(c.label, _t.values[c.key]!, c.min, c.max, c.step, c.digits, ink, muted, (v) => _set(() => _t.values[c.key] = v), _today0.values[c.key]!,
                hint: c.hint?.call(_t.values)),
          if (title == 'Light')
            Row(children: [
              Expanded(child: Text('Rim light follows the cursor', style: TextStyle(fontSize: 13, color: ink))),
              GlassSwitch(value: _t.cursorLight, onChanged: (v) => _set(() => _t.cursorLight = v)),
            ]),
        ],
      ],
    );
  }

  Widget _row(String name, double value, double min, double max, double step, int digits, Color ink, Color muted, ValueChanged<double> onChanged, double home, {String? hint}) {
    final moved = (value - home).abs() > 1e-9;
    return SizedBox(
      height: 40,
      child: Row(children: [
        SizedBox(width: 132, child: Text(name, style: TextStyle(fontSize: 13, color: ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
        Expanded(
          child: SliderTheme(
            data: _sliderTheme,
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: ((max - min) / step).round(),
              semanticFormatterCallback: (v) => '$name ${v.toStringAsFixed(digits)}',
              onChanged: (v) => onChanged(double.parse(v.toStringAsFixed(4))),
            ),
          ),
        ),
        SizedBox(
          width: 64,
          child: Text(
            '${value.toStringAsFixed(digits)}${hint == null ? '' : '\n$hint'}',
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: hint == null ? 13 : 11, height: 1.15, color: ink, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
        SizedBox(
          width: 28,
          child: moved
              ? IconButton(
                  padding: EdgeInsets.zero,
                  iconSize: 14,
                  tooltip: 'Back to default',
                  onPressed: () => onChanged(home),
                  icon: Icon(Icons.undo, color: muted),
                )
              : null,
        ),
      ]),
    );
  }
}

/// The card over a picture and a page of text, as the site's stage: stripes of colour and lines
/// of type, for the frost, the bend and the colour split to show on.
class _Stage extends StatelessWidget {
  const _Stage({required this.look, required this.ink});
  final ({double tint, double blur, GlassOptics optics, List<({double y, double blur, double spread, Color color})> shadows}) look;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CustomPaint(painter: _Stripes()),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Asato ma sad gamaya, tamaso ma jyotir gamaya, mrityor ma amritam gamaya. '
              'Lead me from the unreal to the real, from darkness to light, from death to the deathless. ' * 3,
              style: TextStyle(fontSize: 22, height: 1.35, fontWeight: FontWeight.w700, color: ink.withValues(alpha: 0.85)),
              overflow: TextOverflow.clip,
            ),
          ),
          Center(
            child: GlassCard(
              tint: look.tint,
              blur: look.blur,
              optics: look.optics,
              shadows: look.shadows,
              width: 300,
              height: 176,
              padding: const EdgeInsets.all(22),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Brihadaranyaka 1.3.28', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
                  Spacer(),
                  Text('Asato ma sad gamaya', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  Text('From the unreal, lead me to the real', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stripes extends CustomPainter {
  const _Stripes();

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [Color(0xFFFF3B5C), Color(0xFFFFB020), Color(0xFF22C55E), Color(0xFF2F80ED), Color(0xFF8E5CF0), Color(0xFFF5F5F5)];
    const w = 34.0;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-math.pi / 5);
    final reach = size.longestSide;
    var i = 0;
    for (var x = -reach; x < reach; x += w, i++) {
      canvas.drawRect(Rect.fromLTWH(x, -reach, w, 2 * reach), Paint()..color = colors[i % colors.length].withValues(alpha: 0.55));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Stripes old) => false;
}
