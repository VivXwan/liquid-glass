import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// Glass across routes (HERO=): Upanishads on glass tiles over a page of colour; a tile opens
/// into a panel of its verse on the next screen, the glass morphing from one into the other.
/// HERO_OPEN=n opens the n-th by itself, HERO_AT ms in (captures).
class HeroScene extends StatelessWidget {
  const HeroScene({super.key});

  @override
  Widget build(BuildContext context) {
    // HERO_SLOW=n (captures): everything n times slower, so a series catches the flight.
    const slow = int.fromEnvironment('HERO_SLOW', defaultValue: 1);
    if (slow > 1) timeDilation = slow.toDouble();
    final dark = const bool.fromEnvironment('DARK') || Theme.of(context).brightness == Brightness.dark;
    final page = dark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final glass = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.clear;
    return Theme(
      data: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        useMaterial3: true,
        fontFamily: 'Geist',
        scaffoldBackgroundColor: page,
        extensions: [glass.copyWith(surface: page)],
      ),
      child: HeroControllerScope(
        controller: MaterialApp.createMaterialHeroController(),
        child: Navigator(onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const _Shelf())),
      ),
    );
  }
}

const _texts = [
  ('Isha', 'Ishavasyam idam sarvam', 'All this, whatever moves in this moving world, is pervaded by the Lord. Enjoy it by giving it up; do not covet what is another’s.', 'Isha Upanishad 1'),
  ('Kena', 'Kena ishitam patati', 'By whom willed and sent forth does the mind light on its objects? It is the ear of the ear, the mind of the mind, the speech of speech.', 'Kena Upanishad 1.1–2'),
  ('Katha', 'Uttishthata jagrata', 'Arise, awake; go to the great ones and learn. Sharp as a razor’s edge, the wise say, hard to cross is that path.', 'Katha Upanishad 1.3.14'),
  ('Mandukya', 'Om ity etad aksharam', 'Om: this syllable is all this. What was, what is and what shall be, all is Om; and what lies beyond the three times, that too is Om.', 'Mandukya Upanishad 1'),
];

/// The page of colour the glass bends.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: GlassScope.surfaceOf(context)),
        for (final (x, y, r, c) in const [
          (-0.8, -0.7, 220.0, Color(0xFFFF8A3D)),
          (0.9, -0.2, 260.0, Color(0xFF8E5CF0)),
          (-0.6, 0.5, 240.0, Color(0xFF1DB57A)),
          (0.7, 0.9, 200.0, Color(0xFFE2405A)),
        ])
          Align(
            alignment: Alignment(x, y),
            child: Container(
              width: r,
              height: r,
              decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: dark ? 0.75 : 0.9)),
            ),
          ),
        child,
      ],
    );
  }
}

class _Shelf extends StatefulWidget {
  const _Shelf();

  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> {
  @override
  void initState() {
    super.initState();
    const open = int.fromEnvironment('HERO_OPEN', defaultValue: -1);
    // HERO_AT=ms: when (captures time a series from it).
    if (open >= 0) {
      Future<void>.delayed(const Duration(milliseconds: int.fromEnvironment('HERO_AT')), () {
        if (mounted) _open(open);
      });
    }
  }

  void _open(int i) => Navigator.of(context).push(GlassHeroRoute<void>(builder: (_) => _Verse(i)));

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF171717);
    return Scaffold(
      body: _Backdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('Upanishads', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: ink)),
              const SizedBox(height: 16),
              for (final (i, (name, opening, _, _)) in _texts.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GestureDetector(
                    onTap: () => _open(i),
                    child: GlassHero(
                      tag: name,
                      borderRadius: BorderRadius.circular(22),
                      blur: 6,
                      child: SizedBox(
                        height: 76,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(name, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: ink)),
                                    Text(opening, style: TextStyle(fontSize: 13, color: ink.withValues(alpha: 0.65))),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right, color: ink.withValues(alpha: 0.5)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Verse extends StatelessWidget {
  const _Verse(this.i);
  final int i;

  @override
  Widget build(BuildContext context) {
    final (name, opening, verse, source) = _texts[i];
    final ink = Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF171717);
    return Scaffold(
      body: _Backdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(onPressed: () => Navigator.of(context).pop(), icon: Icon(Icons.arrow_back, color: ink), tooltip: 'Back'),
                const SizedBox(height: 12),
                GlassHero(
                  tag: name,
                  borderRadius: BorderRadius.circular(32),
                  blur: 6,
                  child: SizedBox(
                    width: double.infinity,
                    height: 360,
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: ink)),
                          const SizedBox(height: 6),
                          Text(opening, style: TextStyle(fontSize: 16, fontStyle: FontStyle.italic, color: ink.withValues(alpha: 0.7))),
                          const SizedBox(height: 20),
                          Text(verse, style: TextStyle(fontSize: 17, height: 1.5, color: ink)),
                          const Spacer(),
                          Text(source, style: TextStyle(fontSize: 13, color: ink.withValues(alpha: 0.55))),
                        ],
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
}
