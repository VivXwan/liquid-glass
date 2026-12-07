import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// The original's Button docs demo (src/docs/demos/glass-button-props.tsx), laid out so a
/// capture lines up with the site's region from (440, 1930), 520 × 480.
class CompareScene extends StatelessWidget {
  const CompareScene({super.key});


  @override
  Widget build(BuildContext context) {
    final surface = scenePage(context), ink = sceneInk(context);
    const lg = GlassButtonSize.lg;
    Widget tinted(
      String text,
      Color color, {
      GlassButtonSize size = lg,
      Color fg = Colors.white,
      Color? border,
    }) => GlassButton(
      size: size,
      material: GlassMaterial.tinted,
      color: color,
      foregroundColor: fg,
      borderColor: border,
      onPressed: () {},
      child: Text(text),
    );
    return GlassScope(
      surface: surface,
      // PLAIN=true: the original's look where it cannot draw glass (crop.mjs NOGL=1).
      reduceTransparency: const bool.fromEnvironment('PLAIN') ? true : null,
      child: Material(
        type: MaterialType.transparency,
        child: ColoredBox(
          color: surface,
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 58, top: 33),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 40,
                children: [
                  _row(first: true, [
                    GlassButton(
                      size: lg,
                      foregroundColor: ink,
                      onPressed: () {},
                      child: const Text('Clear'),
                    ),
                    tinted('Save', const Color(0xFF155DFC)),
                    tinted('Delete', const Color(0xFFEC003F)),
                    tinted(
                      'Share',
                      Colors.white,
                      fg: const Color(0xFF171717),
                      border: Colors.black.withValues(alpha: 0.15),
                    ),
                  ]),
                  _row([
                    for (final t in [0.0, 0.25, 0.5, 0.75, 1.0])
                      Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 8,
                            top: -8,
                            width: 64,
                            height: 64,
                            child: Container(
                              decoration: const BoxDecoration(
                                color: Color(0xFFFF6B35),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          GlassButton(
                            size: lg,
                            tint: t,
                            width: 80,
                            padding: 0,
                            foregroundColor: ink,
                            onPressed: () {},
                            child: Text(
                              t == 0 || t == 1 ? '${t.toInt()}' : '$t',
                            ),
                          ),
                        ],
                      ),
                  ]),
                  _row([
                    for (final s in GlassButtonSize.values)
                      tinted(s.name, const Color(0xFF009966), size: s),
                  ]),
                  _row([
                    GlassButton(
                      size: lg,
                      foregroundColor: ink,
                      icon: const Icon(Icons.arrow_back),
                      iconPosition: GlassIconPosition.start,
                      onPressed: () {},
                      child: const Text('Back'),
                    ),
                    GlassButton(
                      size: lg,
                      material: GlassMaterial.tinted,
                      color: const Color(0xFF7F22FE),
                      foregroundColor: Colors.white,
                      icon: const Icon(Icons.arrow_forward),
                      onPressed: () {},
                      child: const Text('Next'),
                    ),
                    GlassButton(
                      size: lg,
                      material: GlassMaterial.tinted,
                      color: const Color(0xFFFE9A00),
                      foregroundColor: const Color(0xFF0A0A0A),
                      width: 48,
                      padding: 0,
                      onPressed: () {},
                      child: const Icon(Icons.add, size: 20),
                    ),
                  ]),
                  _row([
                    // Ink-coloured, its label the other way round.
                    tinted('Hold and drag', ink, fg: sceneDark(context) ? const Color(0xFF171717) : Colors.white),
                    GlassButton(
                      size: lg,
                      foregroundColor: ink,
                      pull: false,
                      onPressed: () {},
                      child: const Text('Stays put'),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The first row's gap: ROW_GAP=3 brings its buttons within melting reach (COHESION).
  static final _firstGap = double.parse(
    const String.fromEnvironment('ROW_GAP', defaultValue: '10'),
  );

  Widget _row(List<Widget> children, {bool first = false}) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.center,
    spacing: first ? _firstGap : 10,
    children: children,
  );
}
