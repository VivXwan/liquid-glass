import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// A glass app bar ([GlassSliverAppBar]) over the principal Upanishads: the large title folds
/// into the bar as the list scrolls (SCROLL=px for captures), and the bar's scroll edge comes in
/// as the list passes under it. A text opens a page of its own, with a back button of glass.
class AppBarScene extends StatelessWidget {
  const AppBarScene({super.key, this.controller});
  final ScrollController? controller;

  static const texts = [
    ('Isha', 'Shukla Yajurveda', 'All this is pervaded by the Lord.', Color(0xFFF97316)),
    ('Kena', 'Samaveda', 'By whom is the mind sent forth?', Color(0xFF3B82F6)),
    ('Katha', 'Krishna Yajurveda', 'Nachiketa questions Yama.', Color(0xFF14B8A6)),
    ('Prashna', 'Atharvaveda', 'Six seekers, six questions.', Color(0xFF8B5CF6)),
    ('Mundaka', 'Atharvaveda', 'Truth alone triumphs.', Color(0xFFEC4899)),
    ('Mandukya', 'Atharvaveda', 'Om and the four states.', Color(0xFFF59E0B)),
    ('Taittiriya', 'Krishna Yajurveda', 'The five sheaths of the self.', Color(0xFF10B981)),
    ('Aitareya', 'Rigveda', 'Consciousness is Brahman.', Color(0xFF6366F1)),
    ('Chandogya', 'Samaveda', 'Tat tvam asi.', Color(0xFFEF4444)),
    ('Brihadaranyaka', 'Shukla Yajurveda', 'Lead me from the unreal to the real.', Color(0xFF0EA5E9)),
  ];

  @override
  Widget build(BuildContext context) {
    final page = scenePage(context);
    return GlassScope(
      surface: page,
      child: Material(
        color: page,
        child: CustomScrollView(
          controller: controller,
          slivers: [
            GlassSliverAppBar(
              title: 'Upanishads',
              actions: [
                GlassButton(width: 44, height: 44, padding: 0, semanticLabel: 'Search', onPressed: () {}, child: const Icon(Icons.search, size: 20)),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              sliver: SliverList.separated(
                itemCount: texts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, i) => _Tile(text: texts[i]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.text});
  final (String, String, String, Color) text;

  @override
  Widget build(BuildContext context) {
    final (name, veda, line, color) = text;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _Text(text: text))),
      child: Container(
        height: 104,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.white, 0.35)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
            Text('$veda · $line', style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 14)),
          ],
        ),
      ),
    );
  }
}

/// One Upanishad's page: the small title alone in the bar, and a back button.
class _Text extends StatelessWidget {
  const _Text({required this.text});
  final (String, String, String, Color) text;

  @override
  Widget build(BuildContext context) {
    final (name, veda, line, color) = text;
    final page = scenePage(context);
    final ink = sceneInk(context);
    return GlassScope(
      surface: page,
      child: Material(
        color: page,
        child: CustomScrollView(
          slivers: [
            GlassSliverAppBar(title: '$name Upanishad', largeTitle: false),
            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverList.list(children: [
                Container(height: 180, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(24))),
                const SizedBox(height: 16),
                Text(line, style: TextStyle(color: ink, fontSize: 22, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Text('Of the $veda.', style: TextStyle(color: ink.withValues(alpha: 0.6), fontSize: 16)),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
