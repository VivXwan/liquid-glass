import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// Glass text fields ([GlassTextField]) over a band of colour: one focused, one with an error,
/// one of many lines.
class FieldScene extends StatelessWidget {
  const FieldScene({super.key});

  @override
  Widget build(BuildContext context) {
    final page = scenePage(context);
    return GlassScope(
      surface: page,
      child: Material(
        color: page,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 150,
              height: 120,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0xFFF97316), Color(0xFFEC4899), Color(0xFF6366F1), Color(0xFF14B8A6)]),
                ),
              ),
            ),
            ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const GlassTextField(label: 'Seeker', hint: 'Your name', prefix: Icon(Icons.person_outline), autofocus: true),
                const SizedBox(height: 20),
                GlassTextField(
                  label: 'Mantra',
                  controller: TextEditingController(text: 'Gayatri'),
                  errorText: 'A mantra here begins with Om',
                  suffix: const Icon(Icons.graphic_eq),
                ),
                const SizedBox(height: 20),
                const GlassTextField(label: 'Reflection', hint: 'What stayed with you from the Gita today?', maxLines: null, minLines: 3),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
