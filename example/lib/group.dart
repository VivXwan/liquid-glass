import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// The original's Button Group demo (src/docs/demos/glass-button-group-basic.tsx): a message's
/// actions over a fine grid, the stage (576 × 288) at the top-left as tool/compare crops the
/// site. Back is a dark group whose word comes in under the pointer; Archive and Report keep
/// their words (the site's row is wide enough); Snooze stands apart in clear glass; More is the
/// three dots (its menu comes with step 20).
class GroupScene extends StatelessWidget {
  const GroupScene({super.key});

  static const _cols = 13, _rows = 7;

  /// 1 around the middle of the grid, falling to 0 at its edge.
  static double _fade(int col, int row) {
    final d = math.sqrt(math.pow((col - (_cols - 1) / 2) / (_cols / 2), 2) + math.pow((row - (_rows - 1) / 2) / (_rows / 2), 2));
    return ((1 - d) / 0.45).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final page = scenePage(context);
    final line = sceneDark(context) ? const Color(0x1AFFFFFF) : const Color(0x1A000000);
    return GlassScope(
      surface: page,
      reduceTransparency: const bool.fromEnvironment('PLAIN') ? true : null,
      child: Material(
        color: page,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 576,
            height: 288,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: _cols * 40,
                  height: _rows * 40,
                  child: Column(
                    children: [
                      for (var r = 0; r < _rows; r++)
                        Row(
                          children: [
                            for (var c = 0; c < _cols; c++)
                              Opacity(
                                opacity: _fade(c, r),
                                child: SizedBox(
                                  width: 40,
                                  height: 40,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      border: Border(top: BorderSide(color: line, width: 1), left: BorderSide(color: line, width: 1)),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                DefaultTextStyle.merge(
                  style: const TextStyle(fontFamily: 'Geist'),
                  child: GlassButtonGroup(
                    semanticLabel: 'Message',
                    children: [
                      GlassButtonGroup(
                        color: const Color(0xFF171717),
                        foregroundColor: Colors.white,
                        children: [GlassButtonGroupItem(reveal: 'Back', onPressed: () {}, child: const Icon(Icons.arrow_back))],
                      ),
                      GlassButtonGroup(
                        children: [
                          GlassButtonGroupItem(reveal: 'Archive', revealed: true, onPressed: () {}, child: const Icon(Icons.archive_outlined)),
                          GlassButtonGroupItem(reveal: 'Report', revealed: true, onPressed: () {}, child: const Icon(Icons.outlined_flag)),
                        ],
                      ),
                      GlassButtonGroup(
                        material: GlassMaterial.clear,
                        children: [GlassButtonGroupItem(reveal: 'Snooze', onPressed: () {}, child: const Icon(Icons.schedule))],
                      ),
                      GlassButtonGroup(
                        children: [GlassButtonGroupItem(semanticLabel: 'More', onPressed: () {}, child: const Icon(Icons.more_horiz))],
                      ),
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
