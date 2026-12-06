import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// Droplets (BUD, glass-layer.tsx `droplet`): an Action Button's arrow droplet, tinted and clear,
/// and a row of three droplets budding off a clear field (Search). Everything starts merged and
/// splits apart when [go] fires (the capture harness fires it, then waits CAPTURE_AT ms).
class DropletScene extends StatelessWidget {
  const DropletScene({super.key});

  static const surface = Color(0xFFECECEE);

  /// Flips every droplet apart.
  static final go = ValueNotifier(false);

  @override
  Widget build(BuildContext context) {
    return GlassScope(
      surface: surface,
      child: Material(
        color: surface,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: ValueListenableBuilder(
              valueListenable: go,
              builder: (context, apart, _) {
                final mode = apart ? GlassDroplet.apart : GlassDroplet.merged;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 40,
                  children: [
                    _action(mode, GlassMaterial.tinted, const Color(0xFF0A6CFF), Colors.white),
                    _action(mode, GlassMaterial.clear, null, const Color(0xFF171717)),
                    Stack(
                      children: [
                        Positioned.fill(child: _Stripes()),
                        Padding(padding: const EdgeInsets.all(24), child: _search(mode)),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// An Action Button's glass at size lg: the label, room for the droplet's gap while it is
  /// apart (78 − 42 px), and a 48 px cap at the end where the arrow sits.
  Widget _action(GlassDroplet mode, GlassMaterial material, Color? color, Color fg) {
    return GlassLayer(
      material: material,
      color: color,
      droplet: mode,
      child: SizedBox(
        height: 48,
        child: Stack(
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 24),
                Text('Deploy to production', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: fg)),
                AnimatedContainer(duration: const Duration(milliseconds: 300), width: mode == GlassDroplet.apart ? 36 : 0),
                const SizedBox(width: 48),
              ],
            ),
            Positioned(
              right: 0,
              top: 0,
              width: 48,
              height: 48,
              child: GlassDrop(child: Icon(Icons.arrow_forward, size: 18, color: fg)),
            ),
          ],
        ),
      ),
    );
  }

  /// A field whose three layers bud off its end as droplets (GlassSearch's look, roughly).
  Widget _search(GlassDroplet mode) {
    const icons = [Icons.description_outlined, Icons.person_outline, Icons.settings_outlined];
    return GlassLayer(
      droplet: mode,
      tint: 0.4,
      child: SizedBox(
        width: 420,
        height: 48,
        child: Row(
          children: [
            const SizedBox(width: 20),
            const Icon(Icons.search, size: 18, color: Color(0xFF404040)),
            const SizedBox(width: 8),
            const Expanded(child: Text('Search', style: TextStyle(fontSize: 15, color: Color(0xFF737373)))),
            for (final icon in icons) ...[
              GlassDrop(
                builder: (context, ride, child) => Opacity(
                  opacity: ride.out,
                  child: Transform.translate(offset: Offset(ride.dx, 0), child: Transform.scale(scale: ride.size, child: child)),
                ),
                child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 18, color: const Color(0xFF404040))),
              ),
              const SizedBox(width: 6),
            ],
          ],
        ),
      ),
    );
  }
}

/// Coloured stripes behind the clear field, so its bend shows.
class _Stripes extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < 8; i++)
            Expanded(child: ColoredBox(color: i.isEven ? const Color(0xFFFF6B35) : const Color(0xFF009966))),
        ],
      );
}
