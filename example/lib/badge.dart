import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// The original's Badge demo (src/docs/demos/glass-badge-basic.tsx): a plain card with an orange
/// badge on its corner, at (30, 30) as in tool/compare's crop of the site. Below it, the tint
/// demo's badge (glass-badge-tint.tsx): clearer glass over bands of colour, mirroring them.
class BadgeScene extends StatelessWidget {
  const BadgeScene({super.key});


  @override
  Widget build(BuildContext context) {
    final surface = scenePage(context), dark = sceneDark(context);
    return GlassScope(
      surface: surface,
      child: Material(
        color: surface,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 60,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 320,
                      height: 135.5,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: dark ? const Color(0x26FFFFFF) : const Color(0x260A0A0A)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Aralık', style: TextStyle(fontSize: 24, height: 1.33, fontWeight: FontWeight.w600, color: dark ? Colors.white : const Color(0xFF0A0A0A))),
                          const SizedBox(height: 8),
                          Text(
                            'Sliders, switches and checkboxes, now in liquid glass.',
                            style: TextStyle(fontSize: 14, height: 1.625, color: dark ? const Color(0xFFA3A3A3) : const Color(0xFF525252)),
                          ),
                        ],
                      ),
                    ),
                    const Positioned(top: -9, left: 265, child: GlassBadge('New', color: Color(0xFFF54A00))),
                  ],
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: SizedBox(
                    width: 384,
                    child: Stack(
                      children: [
                        const Positioned.fill(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: ColoredBox(color: Color(0xFF0A84FF))),
                              Expanded(child: ColoredBox(color: Color(0xFFFF375F))),
                              Expanded(child: ColoredBox(color: Color(0xFFFFD60A))),
                              Expanded(child: ColoredBox(color: Color(0xFF30D158))),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(28, 144, 28, 28),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Colour Fields',
                                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: Colors.white, letterSpacing: -0.6),
                              ),
                              const SizedBox(height: 4),
                              Text('Tonight, 21:00 · Hall B', style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.8))),
                            ],
                          ),
                        ),
                        const Positioned(
                          top: 20,
                          left: 20,
                          child: GlassBadge(
                            'Sold out',
                            width: 96,
                            color: Colors.black,
                            tint: 0.35,
                            speed: 0.25,
                            dotColor: Color(0xFFFFD60A),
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
    );
  }
}
