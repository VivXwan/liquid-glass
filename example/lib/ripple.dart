import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'popups.dart';

/// The page ripple (glass-gather.ts) on a page with something to move: a grid, words and colour.
/// A press anywhere gathers the page towards it, lets go, and a ripple runs out.
class RippleScene extends StatelessWidget {
  const RippleScene({super.key});

  static const _colours = [Color(0xFFFF9F0A), Color(0xFF30D158), Color(0xFF0A84FF), Color(0xFFBF5AF2), Color(0xFFFF375F)];

  /// The page the ripple runs over, for the gallery too.
  static Widget page({double width = 720, double height = 560}) => Builder(
        builder: (context) => Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => GlassPageRipple.gather(context, e.position),
          child: SizedBox(
            width: width,
            height: height,
            child: DemoGrid(
              centre: Offset(width / 2, height / 2),
              cols: 17,
              rows: 13,
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 20,
                  children: [
                    const Text('Karmanye vadhikaraste', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w600, letterSpacing: -0.8)),
                    const Text(
                      'You have a right to your actions, never to their fruits. Let not the fruits of action be your motive, nor let your attachment be to inaction. (Bhagavad Gita 2.47)',
                      style: TextStyle(fontSize: 16, height: 1.6),
                    ),
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: [
                        for (final c in _colours) Container(width: 96, height: 96, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(20))),
                      ],
                    ),
                    const Text('Press anywhere: the page leans in towards it, lets go, and a ripple runs out.', style: TextStyle(fontSize: 14, color: Color(0xFF6E6E73))),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Stage(child: GlassPageRipple(child: page()));
}
