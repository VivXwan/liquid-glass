import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// Droplets (BUD, glass-layer.tsx `droplet`): an Action Button's arrow droplet, tinted and clear,
/// and a row of three droplets budding off a clear field (Search). Everything starts merged and
/// splits apart when [go] fires (the capture harness fires it, then waits CAPTURE_AT ms).
class DropletScene extends StatelessWidget {
  const DropletScene({super.key});


  /// Flips every droplet apart.
  static final go = ValueNotifier(false);

  @override
  Widget build(BuildContext context) {
    final surface = scenePage(context);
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
                    _action(
                      mode,
                      GlassMaterial.tinted,
                      const Color(0xFF0A6CFF),
                      Colors.white,
                    ),
                    _action(
                      mode,
                      GlassMaterial.clear,
                      null,
                      const Color(0xFF171717),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: _search(mode),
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
  Widget _action(
    GlassDroplet mode,
    GlassMaterial material,
    Color? color,
    Color fg,
  ) {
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
                // The site's label is 144 px wide in its font (Geist): the glass is laid out to match.
                SizedBox(
                  width: 144,
                  child: Text(
                    'Deploy to production',
                    maxLines: 1,
                    overflow: TextOverflow.visible,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: mode == GlassDroplet.apart ? 36 : 0,
                ),
                const SizedBox(width: 48),
              ],
            ),
            Positioned(
              right: 0,
              top: 0,
              width: 48,
              height: 48,
              child: GlassDrop(
                child: Icon(Icons.arrow_forward, size: 18, color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// GlassSearch's geometry: a 448 × 48 field whose four layers bud off its end as droplets,
  /// 48 px each, to where the site lays them out (x = 231, 287, 343, 399; measured).
  Widget _search(GlassDroplet mode) {
    const icons = [
      Icons.description_outlined,
      Icons.person_outline,
      Icons.settings_outlined,
      Icons.photo_outlined,
    ];
    const places = [231.0, 287.0, 343.0, 399.0];
    return GlassLayer(
      droplet: mode,
      // GlassSearch's own defaults (glass-search.tsx): tint 0.74, blur 3.5, no swell, and OPTICS.
      tint: 0.74,
      blur: 3.5,
      swell: false,
      optics: const GlassOptics(
        outlineColor: Color(0x21000000),
        outlineWidth: 0.85,
        inner: 0.25,
        reflection: 0.25,
        caustic: 0.25,
        rim: 0.75,
        mirror: 0.25,
        saturation: 2,
        shadow: 1.74,
        shadowSoftness: 4.17,
        shadowOffset: 1.82,
        shadowFlush: true,
      ),
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        width: 448,
        height: 48,
        child: Stack(
          children: [
            const Positioned(
              left: 20,
              top: 0,
              bottom: 0,
              child: Row(
                spacing: 8,
                children: [
                  Icon(Icons.search, size: 18, color: Color(0xFF404040)),
                  Text(
                    'Search',
                    style: TextStyle(fontSize: 16, color: Color(0xFF737373)),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < 4; i++)
              Positioned(
                left: places[i],
                top: 0,
                width: 48,
                height: 48,
                child: GlassDrop(
                  builder: (context, ride, child) => Opacity(
                    opacity: ride.out,
                    child: Transform.translate(
                      offset: Offset(ride.dx, 0),
                      child: Transform.scale(scale: ride.size, child: child),
                    ),
                  ),
                  child: Icon(
                    icons[i],
                    size: 18,
                    color: const Color(0xFF404040),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
