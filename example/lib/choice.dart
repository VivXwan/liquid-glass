import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// A choice lighting its surface (GLOW `select`): the second card of the original's Card demo
/// (src/docs/demos/glass-card-basic.tsx) in dark mode, its moving rows hidden, with its first
/// row a choice. The card lies at (40, 40), as in tool/compare's crop of the site; the site's
/// press lands at (91, 137.875) (`PRESS_AT`).
class ChoiceScene extends StatelessWidget {
  const ChoiceScene({super.key, this.dark});

  /// Left out: the app's light or dark mode (the site's demo is the dark one).
  final bool? dark;


  /// glass-card.tsx CARD_OPTICS, with its dark glass (DARK).
  static const optics = GlassOptics(
    bendMode: GlassBendMode.radial,
    borderColor: Color(0x00000000),
    borderWidth: 0.95,
    outlineColor: Color(0x00000000),
    outlineWidth: 0.1,
    frostMix: 1,
    frostEdge: 1,
    saturation: 1.5,
    refraction: 1,
    bendDepth: 0.7,
    bendCurve: 12,
    dispersion: 0,
    magnify: 0,
    light: 0,
    cursorLight: false,
    shadow: 0,
    dark: GlassDarkOptics(
      tint: 0.62,
      tintColor: Color(0xFF282828),
      borderColor: Color(0x73FFFFFF),
      outlineColor: Color(0x2B000000),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final dark = this.dark ?? sceneDark(context);
    final page = dark ? const Color(0xFF121315) : const Color(0xFFECECEE);
    // The card's ink: white on dark glass, neutral-950 on light.
    final white = dark ? Colors.white : const Color(0xFF0A0A0A);
    Widget row(String title, String note, Color colour) => GlassChoice(
      child: SizedBox(
        height: 32.75,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title, style: TextStyle(color: white, fontSize: 13, height: 1.25, fontWeight: FontWeight.w600)),
                Text(
                  note,
                  style: TextStyle(color: white.withValues(alpha: 0.6), fontSize: 11, height: 1.4, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return GlassScope(
      surface: page,
      child: Material(
        color: page,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 40, top: 40),
            child: GlassLayer(
              swell: false,
              tint: 0.85,
              blur: 3,
              borderRadius: BorderRadius.circular(28),
              optics: optics,
              child: SizedBox(
                width: 256,
                height: 176,
                child: Padding(
                  padding: const EdgeInsets.all(21),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Sunday', style: TextStyle(color: white, fontSize: 14, fontWeight: FontWeight.w600)),
                          Text('6', style: TextStyle(color: white, fontSize: 34, height: 1, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      Column(
                        spacing: 8,
                        children: [
                          row('Visit my GitHub', 'github.com/bilalgursen', const Color(0xFF0A84FF)),
                          row('Star liquid-glass', 'Leave a star on the repo', const Color(0xFFFF6B3D)),
                        ],
                      ),
                    ],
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
