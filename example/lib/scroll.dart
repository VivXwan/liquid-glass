import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// Glass that moves without repainting: a ListView gives every item its own repaint boundary,
/// so scrolling moves each item's cached layer and does not paint it again.
/// For measuring: the same list with plain boxes instead of glass (--dart-define=NO_GLASS=true).
/// PAIRS=true: two buttons 3 px apart in every row, melted into one body (COHESION).
const _noGlass = bool.fromEnvironment('NO_GLASS');
const _pairs = bool.fromEnvironment('PAIRS');

class ScrollScene extends StatelessWidget {
  const ScrollScene({super.key, required this.controller});

  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    return GlassScope(
      child: Material(
        child: ListView.builder(
          controller: controller,
          itemCount: 40,
          itemExtent: 120,
          itemBuilder: (context, i) => _Item(index: i),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final hue = (index * 47) % 360;
    final color = HSVColor.fromAHSV(1, hue.toDouble(), 0.75, 0.9).toColor();
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(child: ColoredBox(color: color)),
        // Horizontal lines: a glass that reads the wrong place shows them broken at its rim.
        for (var y = 8.0; y < 120; y += 16)
          Positioned(
            left: 0,
            right: 0,
            top: y,
            height: 4,
            child: ColoredBox(color: Colors.white.withValues(alpha: 0.5)),
          ),
        Positioned(
          left: 24,
          child: Text(
            'Row $index',
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
        if (_noGlass)
          Container(
            width: 260,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white54,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Text('Glass $index'),
          )
        else if (_pairs)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              GlassButton(size: GlassButtonSize.xl, tint: 0, width: 160, onPressed: () {}, child: Text('Glass $index')),
              GlassButton(
                size: GlassButtonSize.xl,
                material: GlassMaterial.tinted,
                color: color.withValues(alpha: 0.9),
                width: 120,
                onPressed: () {},
                child: const Text('Go'),
              ),
            ],
          )
        else
          GlassButton(
            size: GlassButtonSize.xl,
            tint: 0,
            width: 260,
            onPressed: () {},
            child: Text('Glass $index'),
          ),
      ],
    );
  }
}
