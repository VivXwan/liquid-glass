import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// The original's Checkbox demo (src/docs/demos/checkbox.tsx): Remember this device, checked,
/// and an unchecked circle under it, at (48, 48) as tool/compare/checkbox.mjs crops the site.
class CheckboxScene extends StatefulWidget {
  const CheckboxScene({super.key});

  @override
  State<CheckboxScene> createState() => _CheckboxSceneState();
}

class _CheckboxSceneState extends State<CheckboxScene> {
  bool _remember = true;
  bool _circle = false;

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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 16,
                children: [
                  GlassCheckbox(label: 'Remember this device', value: _remember, onChanged: (v) => setState(() => _remember = v)),
                  GlassCheckbox(label: 'Circle', shape: GlassCheckboxShape.circle, value: _circle, onChanged: (v) => setState(() => _circle = v)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
