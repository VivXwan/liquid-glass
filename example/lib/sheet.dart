import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// A sheet of glass ([showGlassSheet]): the chapters of the Gita, out of the button that opens
/// them (half the screen, then all of it), and a short one rising from the bottom at three
/// heights. Over colour, for the glass to bend.
class SheetScene extends StatelessWidget {
  const SheetScene({super.key});

  static const chapters = [
    'Arjuna’s despair', 'Sankhya yoga', 'Karma yoga', 'Jnana karma sannyasa yoga', 'Karma sannyasa yoga',
    'Dhyana yoga', 'Jnana vijnana yoga', 'Akshara brahma yoga', 'Raja vidya raja guhya yoga', 'Vibhuti yoga',
    'Vishvarupa darshana yoga', 'Bhakti yoga', 'Kshetra kshetrajna vibhaga yoga', 'Gunatraya vibhaga yoga',
    'Purushottama yoga', 'Daivasura sampad vibhaga yoga', 'Shraddhatraya vibhaga yoga', 'Moksha sannyasa yoga',
  ];

  @override
  Widget build(BuildContext context) {
    final page = scenePage(context), ink = sceneInk(context);
    return GlassScope(
      surface: page,
      child: Material(
        color: page,
        child: Stack(
          children: [
            // Colour under the sheet.
            for (final (i, c) in [const Color(0xFFF97316), const Color(0xFF3B82F6), const Color(0xFF14B8A6), const Color(0xFFEC4899)].indexed)
              Positioned(
                left: 24.0 + (i % 2) * 180,
                top: 140.0 + (i ~/ 2) * 180,
                child: Container(width: 160, height: 160, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(32))),
              ),
            Positioned(
              left: 24,
              top: 40,
              child: Row(
                spacing: 12,
                children: [
                  Builder(
                    builder: (context) => GlassButton(
                      size: GlassButtonSize.lg,
                      onPressed: () => showGlassSheet<void>(
                        context: context,
                        from: context,
                        semanticLabel: 'Chapters',
                        builder: (context, scroll) => ListView.builder(
                          controller: scroll,
                          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                          itemCount: chapters.length + 1,
                          itemBuilder: (context, i) => i == 0
                              ? const Padding(
                                  padding: EdgeInsets.only(bottom: 8),
                                  child: Text('Bhagavad Gita', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                                )
                              : ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: Text('$i', style: const TextStyle(fontSize: 15, fontFeatures: [FontFeature.tabularFigures()])),
                                  title: Text(chapters[i - 1]),
                                  onTap: () => Navigator.of(context).pop(),
                                ),
                        ),
                      ),
                      child: const Text('Chapters'),
                    ),
                  ),
                  GlassButton(
                    size: GlassButtonSize.lg,
                    onPressed: () => showGlassSheet<void>(
                      context: context,
                      detents: const [0.3, 0.6, 1],
                      builder: (context, scroll) => SingleChildScrollView(
                        controller: scroll,
                        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 12,
                          children: [
                            Text('Today’s verse', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: ink)),
                            const Text('yoga-sthaḥ kuru karmāṇi saṅgaṁ tyaktvā dhanañjaya', style: TextStyle(fontSize: 17, fontStyle: FontStyle.italic)),
                            const Text(
                              'Steadfast in yoga, do your work, Arjuna, letting go of attachment, the same in success and failure. '
                              'Evenness of mind is called yoga. (Gita 2.48)',
                              style: TextStyle(fontSize: 15, height: 1.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                    child: const Text('Today’s verse'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
