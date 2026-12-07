import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// The original's Switch demo (src/docs/demos/switch.tsx): Notifications, on, at (48, 48) as
/// tool/compare/switch.mjs crops the site.
class SwitchScene extends StatefulWidget {
  const SwitchScene({super.key});

  @override
  State<SwitchScene> createState() => _SwitchSceneState();
}

class _SwitchSceneState extends State<SwitchScene> {
  bool _on = true;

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
              child: GlassSwitch(
                label: 'Notifications',
                description: 'Banners and sounds',
                value: _on,
                onChanged: (v) => setState(() => _on = v),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
