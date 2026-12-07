import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// Text that reads on any backdrop ([GlassVibrantText]): the same words over a band that runs
/// from light to dark, over colours, and on glass over them, each letter inked from what is
/// behind it; plain text beside it for comparison. The bands drift (SHOTS for frames).
class VibrantScene extends StatefulWidget {
  const VibrantScene({super.key});

  @override
  State<VibrantScene> createState() => _VibrantSceneState();
}

class _VibrantSceneState extends State<VibrantScene> with SingleTickerProviderStateMixin {
  late final _drift = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat(reverse: true);

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = scenePage(context);
    const big = TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.5);
    return GlassScope(
      surface: page,
      child: Material(
        color: page,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _Band(
              drift: _drift,
              colors: const [Color(0xFFFFFFFF), Color(0xFFFDE68A), Color(0xFFF97316), Color(0xFF7C2D12), Color(0xFF000000)],
              tag: 'GlassVibrantText',
              child: const GlassVibrantText('Tat tvam asi · That thou art', style: big),
            ),
            const SizedBox(height: 16),
            _Band(
              drift: _drift,
              colors: const [Color(0xFFFFFFFF), Color(0xFFFDE68A), Color(0xFFF97316), Color(0xFF7C2D12), Color(0xFF000000)],
              tag: 'Plain Text, for comparison (it is lost on the dark end)',
              child: const Text('Tat tvam asi · That thou art', style: big),
            ),
            const SizedBox(height: 24),
            _Band(
              drift: _drift,
              colors: const [Color(0xFFEC4899), Color(0xFFFFFFFF), Color(0xFF6366F1), Color(0xFF0F172A), Color(0xFFFACC15)],
              tag: 'GlassVibrantText on a GlassCard',
              child: const GlassCard(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: GlassVibrantText('Aham brahmāsmi', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A band of colours that drifts sideways, the text centred over it.
class _Band extends StatelessWidget {
  const _Band({required this.drift, required this.colors, required this.tag, required this.child});
  final Animation<double> drift;
  final String tag;
  final List<Color> colors;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: 150,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: drift,
                  builder: (context, _) => DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: colors,
                        begin: Alignment(-1.6 + drift.value * 0.6, -0.3),
                        end: Alignment(1 + drift.value * 0.6, 0.3),
                      ),
                    ),
                  ),
                ),
              ),
              child,
              // What this band shows, on a chip that reads on any part of it.
              Positioned(
                left: 12,
                top: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(8)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    child: Text(tag, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
