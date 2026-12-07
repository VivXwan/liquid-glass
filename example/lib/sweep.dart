import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'popups.dart';

/// The Sweep demos (glass-sweep-basic/options.tsx), on the page they turn.
///
/// * `offer` (the default): an offering of daana. The button's own action is the work the page
///   waits on; on its success a green ring opens from under it over the whole screen, and the
///   page behind it says it is offered.
/// * `options` (SWEEP=options): where the wave comes from and its colours, then Play: the
///   page turns from one line of the Brihadaranyaka Upanishad (1.3.28) to the next.
/// * `route` (SWEEP=route): the same, as a route pushed with `sweepTo`.
/// * `slide` (SWEEP=slide): the site's landing page: the page leans in as the slide is pulled
///   (`GlassSweepPull`), and a ring in the kit's palette opens from where it ended.
class SweepScene extends StatelessWidget {
  const SweepScene({super.key, this.kind = const String.fromEnvironment('SWEEP')});
  final String kind;

  @override
  Widget build(BuildContext context) {
    return Stage(
      child: GlassSweep(
        child: switch (kind) {
          'options' => const _Options(),
          'route' => Navigator(onGenerateRoute: (_) => GlassSweepRoute(builder: (_) => const _Verse(0))),
          'slide' => const _Slide(),
          _ => const _Offer(),
        },
      ),
    );
  }
}

/// The page fills the window, the demo in its middle over the fine grid.
class _Page extends StatelessWidget {
  const _Page({required this.child, this.rows = 7});
  final Widget child;
  final int rows;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: GlassScope.surfaceOf(context),
        child: LayoutBuilder(
          builder: (context, box) => SizedBox(
            width: box.maxWidth,
            height: box.maxHeight,
            child: DemoGrid(
              centre: Offset(box.maxWidth / 2, box.maxHeight / 2),
              rows: rows,
              child: Center(child: child),
            ),
          ),
        ),
      );
}

/// Whether the page under [context] is dark, and its ink and quieter ink (neutral-900 and -600,
/// or white and neutral-400).
bool _dark(BuildContext context) => ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
Color _ink(BuildContext context) => _dark(context) ? Colors.white : const Color(0xFF171717);
Color _quiet(BuildContext context) => _dark(context) ? const Color(0xFFA3A3A3) : const Color(0xFF525252);

// The wave's four colours, from the back of it to its front: deep, vivid, light, pale.
const _green = [Color(0xFF009646), Color(0xFF35BA00), Color(0xFF8CEB5A), Color(0xFFC4FF78)];

class _Offer extends StatefulWidget {
  const _Offer();

  @override
  State<_Offer> createState() => _OfferState();
}

class _OfferState extends State<_Offer> {
  bool _offered = false;
  int _again = 0;

  @override
  Widget build(BuildContext context) {
    final ink = _ink(context), quiet = _quiet(context), dark = _dark(context);
    return _Page(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 24,
        children: [
          SizedBox(
            height: 40,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Text(_offered ? 'Offered' : '₹501', style: TextStyle(fontSize: 36, height: 40 / 36, fontWeight: FontWeight.w600, letterSpacing: -0.9, color: ink)),
            ),
          ),
          GlassActionButton(
            resetKey: _again,
            size: GlassActionButtonSize.lg,
            material: GlassMaterial.tinted,
            // Dark ink on the light page, white on the dark one; green once it is offered.
            color: _offered ? const Color(0xFF30D158) : ink,
            foregroundColor: _offered || dark ? const Color(0xFF0A0A0A) : Colors.white,
            pendingLabel: const Text('Offering'),
            successLabel: const Text('Offered'),
            icon: const Icon(Icons.arrow_upward_rounded),
            onAction: () => Future<void>.delayed(const Duration(milliseconds: 600)),
            sweep: GlassActionSweep(from: GlassSweepFrom.center, colors: _green, change: () => setState(() => _offered = true)),
            child: const Text('Offer daana'),
          ),
          SizedBox(
            height: 40,
            child: _offered
                ? GestureDetector(
                    onTap: () => setState(() {
                      _offered = false;
                      _again++;
                    }),
                    child: Text('Back to the offering', style: TextStyle(fontSize: 14, color: quiet, decoration: TextDecoration.underline, decorationColor: quiet)),
                  )
                : Text('Annadanam at the temple, Sunday at 08:00', style: TextStyle(fontSize: 14, color: quiet)),
          ),
        ],
      ),
    );
  }
}

/// The landing page's turn (site/landing-turn.ts): a ring from where the slide ended, in the
/// kit's palette, the blow a beat after the next page is there.
class _Slide extends StatefulWidget {
  const _Slide();

  @override
  State<_Slide> createState() => _SlideState();
}

class _SlideState extends State<_Slide> {
  final _pull = GlobalKey();
  bool _in = false;
  int _again = 0;

  Future<void> _open() {
    final work = Future<void>.delayed(const Duration(milliseconds: 400));
    void change() => setState(() => _in = true);
    final played = GlassSweep.turn(
      context,
      control: _pull.currentContext,
      from: GlassSweepFrom.center,
      // Glass the page shows through: kept clear, it would be a hole in the wave.
      keepClear: false,
      tune: const GlassSweepTune(beat: 380),
      work: work,
      change: change,
    );
    if (!played) work.then((_) => Future<void>.delayed(const Duration(milliseconds: 520), change));
    // The slide shows its spinner until then.
    return work;
  }

  @override
  Widget build(BuildContext context) {
    final ink = _ink(context), quiet = _quiet(context);
    return _Page(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Text(_in ? 'Welcome' : 'Uttishthata jagrata', style: TextStyle(fontSize: 36, height: 40 / 36, fontWeight: FontWeight.w600, letterSpacing: -0.9, color: ink)),
          Text(
            _in ? 'The reading room is open.' : 'Arise, awake; go to the great ones and learn.',
            style: TextStyle(fontSize: 15, color: quiet),
          ),
          if (_in)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: GestureDetector(
                onTap: () => setState(() {
                  _in = false;
                  _again++;
                }),
                child: Text('Back to the door', style: TextStyle(fontSize: 14, color: quiet, decoration: TextDecoration.underline, decorationColor: quiet)),
              ),
            )
          else
            // Room for the thumb's shadow: the page leans in around this box.
            GlassSweepPull(
              key: _pull,
              from: GlassSweepFrom.center,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 12, 32, 64),
                child: SizedBox(width: 300, child: GlassSlideToConfirm(key: ValueKey(_again), label: 'Slide to enter', onConfirm: _open)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Sets of four to start from, each read from the back of the wave to its front. `null` is the
/// kit's own palette.
const _sets = <(String, List<Color>?)>[
  ('Kit', null),
  ('Green', [Color(0xFF0D4D1E), Color(0xFF3FAE2A), Color(0xFF86D44A), Color(0xFFE4F5DC)]),
  ('Ocean', [Color(0xFF18C8FF), Color(0xFF2F6BFF), Color(0xFF5B3DFF), Color(0xFF19E0C4)]),
  ('Sunset', [Color(0xFFFFC233), Color(0xFFFF7A2F), Color(0xFFFF3D6E), Color(0xFFB45CFF)]),
  ('Candy', [Color(0xFFFF5AC8), Color(0xFFFFC233), Color(0xFF30D5FF), Color(0xFF8A5CFF)]),
  ('Mono', [Color(0xFFF0F0F5), Color(0xFFB9BCC8), Color(0xFFF0F0F5), Color(0xFF8F93A3)]),
];

/// What the swatches show while the kit's palette is on: its own colours, near enough.
const _kit = [Color(0xFF35D6F2), Color(0xFF2F7DFF), Color(0xFF5A4BFF), Color(0xFF9A4DFF)];

/// Brihadaranyaka Upanishad 1.3.28, a line at a time.
const _verses = [
  ('Asato mā sadgamaya', 'From the unreal lead me to the real.'),
  ('Tamaso mā jyotirgamaya', 'From darkness lead me to the light.'),
  ('Mṛtyormā amṛtaṃ gamaya', 'From death lead me to immortality.'),
];

class _Options extends StatefulWidget {
  const _Options();

  @override
  State<_Options> createState() => _OptionsState();
}

class _OptionsState extends State<_Options> {
  GlassSweepFrom _from = GlassSweepFrom.values.byName(const String.fromEnvironment('SWEEP_FROM', defaultValue: 'top'));
  List<Color>? _colors = _sets[2].$2;
  bool _turned = false;

  void _play(BuildContext button) {
    final played = GlassSweep.turn(
      context,
      control: button,
      from: _from,
      colors: _colors,
      useColors: true,
      work: Future<void>.delayed(const Duration(milliseconds: 300)),
      change: () => setState(() => _turned = !_turned),
    );
    if (!played) setState(() => _turned = !_turned);
  }

  @override
  Widget build(BuildContext context) {
    final ink = _ink(context), quiet = _quiet(context), dark = _dark(context);
    final verse = _verses[_turned ? 1 : 0];
    return _Page(
      rows: 9,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 24,
        children: [
          GlassTabs<GlassSweepFrom>(
            size: GlassTabsSize.sm,
            semanticLabel: 'Where the wave comes from',
            value: _from,
            onChanged: (v) => setState(() => _from = v),
            options: const [
              GlassTabOption(value: GlassSweepFrom.top, label: 'Top'),
              GlassTabOption(value: GlassSweepFrom.bottom, label: 'Bottom'),
              GlassTabOption(value: GlassSweepFrom.left, label: 'Left'),
              GlassTabOption(value: GlassSweepFrom.right, label: 'Right'),
              GlassTabOption(value: GlassSweepFrom.center, label: 'Button'),
            ],
          ),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              for (final (name, colors) in _sets)
                GestureDetector(
                  onTap: () => setState(() => _colors = colors),
                  child: Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: identical(colors, _colors) ? ink : (dark ? const Color(0x14FFFFFF) : const Color(0x0D000000)),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: identical(colors, _colors) ? (dark ? const Color(0xFF171717) : Colors.white) : quiet)),
                  ),
                ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              for (final c in _colors ?? _kit) Container(width: 36, height: 36, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
            ],
          ),
          Builder(
            builder: (button) => GlassButton(
              size: GlassButtonSize.lg,
              onPressed: () => _play(button),
              child: Text(_turned ? 'Play it back' : 'Play'),
            ),
          ),
          Column(
            spacing: 6,
            children: [
              Text(verse.$1, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: ink)),
              Text(verse.$2, style: TextStyle(fontSize: 14, color: quiet)),
            ],
          ),
        ],
      ),
    );
  }
}

/// A route a verse at a time: Next pushes the next behind a wave from the top.
class _Verse extends StatelessWidget {
  const _Verse(this.at);
  final int at;

  @override
  Widget build(BuildContext context) {
    final verse = _verses[at % _verses.length];
    return _Page(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          Text(verse.$1, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: _ink(context))),
          Text(verse.$2, style: TextStyle(fontSize: 16, color: _quiet(context))),
          const SizedBox(height: 8),
          Builder(
            builder: (button) => GlassButton(
              size: GlassButtonSize.lg,
              onPressed: () => sweepTo(context, GlassSweepRoute(builder: (_) => _Verse(at + 1)), control: button),
              child: Text(at + 1 < _verses.length ? 'Next verse' : 'From the beginning'),
            ),
          ),
        ],
      ),
    );
  }
}
