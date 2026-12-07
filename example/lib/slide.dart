import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// The original's compact Slide to Confirm demo (src/docs/demos/glass-slide-to-confirm-compact.tsx):
/// the xl track, 256 px wide, with a one-word label. At (48, 48), as tool/compare/slide.mjs crops
/// the site with 48 px around it.
class SlideScene extends StatelessWidget {
  const SlideScene({super.key});


  @override
  Widget build(BuildContext context) {
    final page = scenePage(context);
    return GlassScope(
      surface: page,
      reduceTransparency: const bool.fromEnvironment('PLAIN') ? true : null,
      child: Material(
        color: page,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(48),
            child: DefaultTextStyle.merge(
              style: const TextStyle(fontFamily: 'Geist'),
              child: SizedBox(
                width: 256,
                child: GlassSlideToConfirm(
                  label: 'Send',
                  size: GlassSlideSize.xl,
                  pendingLabel: 'Sending',
                  successLabel: 'Sent',
                  resetAfter: const Duration(milliseconds: 2600),
                  hint: false,
                  onConfirm: () => Future<void>.delayed(const Duration(milliseconds: 1400)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
