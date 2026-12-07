import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// The original's Action Button demo (src/docs/demos/glass-action-button-basic.tsx): Deploy to
/// production, tinted blue, and Start over under it. 480 × 200 at the top-left, the button 50 px
/// from the top, as tool/compare/action.mjs crops the site. Its sweep is in sweep.dart.
class ActionScene extends StatefulWidget {
  const ActionScene({super.key});

  @override
  State<ActionScene> createState() => _ActionSceneState();
}

class _ActionSceneState extends State<ActionScene> {
  int _run = 0;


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
          child: SizedBox(
            width: 480,
            height: 200,
            child: Padding(
              padding: const EdgeInsets.only(top: 50),
              child: DefaultTextStyle.merge(
                style: const TextStyle(fontFamily: 'Geist'),
                child: Column(
                  spacing: 24,
                  children: [
                    GlassActionButton(
                      resetKey: _run,
                      size: GlassActionButtonSize.lg,
                      material: GlassMaterial.tinted,
                      color: const Color(0xFF0A6CFF),
                      foregroundColor: Colors.white,
                      pendingLabel: const Text('Deploying'),
                      successLabel: const Text('Deployed'),
                      onAction: () => Future<void>.delayed(const Duration(milliseconds: 1400)),
                      child: const Text('Deploy to production'),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => _run++),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          Icon(Icons.refresh, size: 14, color: Color(0xFF525252)),
                          Text('Start over', style: TextStyle(fontSize: 14, height: 20 / 14, color: Color(0xFF525252))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
