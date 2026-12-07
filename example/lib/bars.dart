import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// The bars of an app (BARS=): a [GlassTabBar] under the title over three shelves of texts, and
/// a [GlassNavigationBar] at the bottom with a search beside it, the page running under both.
/// Scrolled on, the bar folds into the shown place's pill ([GlassScrollMinimize]).
class BarsScene extends StatefulWidget {
  const BarsScene({super.key, this.controller});

  /// Drives the first shelf's list (a capture scrolls it).
  final ScrollController? controller;

  @override
  State<BarsScene> createState() => _BarsSceneState();
}

class _BarsSceneState extends State<BarsScene> {
  int _place = const int.fromEnvironment('BAR_PLACE');
  int _searches = 0;

  static const _shelves = ['Vedas', 'Upanishads', 'Gita'];
  static const _texts = {
    'Vedas': [('Rig Veda', 'Hymns of praise, the oldest of the four'), ('Sama Veda', 'The hymns set to melody'), ('Yajur Veda', 'Formulas for the rite'), ('Atharva Veda', 'Charms, healing and daily life')],
    'Upanishads': [('Isha', 'All this is pervaded by the Lord'), ('Kena', 'By whom is the mind sent forth?'), ('Katha', 'Nachiketa questions Yama'), ('Mandukya', 'Om and the four states'), ('Chandogya', 'Tat tvam asi'), ('Brihadaranyaka', 'Lead me from the unreal to the real')],
    'Gita': [('Arjuna Vishada', 'The despondency of Arjuna'), ('Sankhya', 'The deathless self'), ('Karma', 'Action without attachment'), ('Jnana', 'Knowledge and renunciation'), ('Bhakti', 'The way of devotion'), ('Moksha Sannyasa', 'Freedom through surrender')],
  };
  static const _colors = [Color(0xFFFF8A3D), Color(0xFFE2405A), Color(0xFF8E5CF0), Color(0xFF2F80ED), Color(0xFF1DB57A), Color(0xFFF2B630)];

  @override
  Widget build(BuildContext context) {
    final dark = const bool.fromEnvironment('DARK') || Theme.of(context).brightness == Brightness.dark;
    final page = dark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final ink = dark ? Colors.white : const Color(0xFF171717);
    final glass = Theme.of(context).extension<GlassTheme>() ?? GlassTheme.clear;
    return Theme(
      data: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        useMaterial3: true,
        fontFamily: 'Geist',
        scaffoldBackgroundColor: page,
        extensions: [glass.copyWith(surface: page)],
      ),
      child: DefaultTabController(
        length: _shelves.length,
        initialIndex: const int.fromEnvironment('BAR_SHELF'),
        child: GlassScrollMinimize(
          child: Scaffold(
          extendBody: true,
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            title: Text(const ['Shastras', 'Mantras', 'Saved', 'Self'][_place], style: TextStyle(fontWeight: FontWeight.w600, color: ink)),
            bottom: GlassTabBar(semanticLabel: 'Shelf', tabs: [for (final s in _shelves) GlassTab(label: s)]),
          ),
          body: TabBarView(
            children: [
              for (final shelf in _shelves)
                Builder(
                  builder: (context) => ListView(
                    controller: shelf == _shelves.first ? widget.controller : null,
                    padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, MediaQuery.paddingOf(context).bottom + 16),
                    children: [
                      for (final (i, (name, line)) in _texts[shelf]!.indexed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _Tile(name: name, line: line, color: _colors[(i + shelf.length) % _colors.length]),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          bottomNavigationBar: GlassNavigationBar(
            selectedIndex: _place,
            onDestinationSelected: (i) => setState(() => _place = i),
            destinations: const [
              GlassNavigationDestination(icon: Icon(Icons.auto_stories_outlined), selectedIcon: Icon(Icons.auto_stories), label: 'Shastras'),
              GlassNavigationDestination(icon: Icon(Icons.graphic_eq), label: 'Mantras'),
              GlassNavigationDestination(icon: Icon(Icons.bookmark_border), selectedIcon: Icon(Icons.bookmark), label: 'Saved'),
              GlassNavigationDestination(icon: Icon(Icons.self_improvement), label: 'Self'),
            ],
            actions: [
              GlassButtonGroupItem(semanticLabel: 'Search', onPressed: () => setState(() => _searches++), child: const Icon(Icons.search)),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

/// A text on its shelf: a band of colour, for the glass to bend as it passes over.
class _Tile extends StatelessWidget {
  const _Tile({required this.name, required this.line, required this.color});
  final String name, line;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        height: 112,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.white, 0.35)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
            Text(line, style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 14)),
          ],
        ),
      );
}
