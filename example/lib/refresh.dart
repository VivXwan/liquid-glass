import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// Pull to refresh with a drop of glass ([GlassRefreshIndicator]): a list of the Upanishads'
/// great sayings, one more each refresh. CLAMP=true for a clamping list (Android's); a mouse
/// drags it too, for captures (PRESS_AT=x,y DRAG=0,dy).
class RefreshScene extends StatefulWidget {
  const RefreshScene({super.key});

  @override
  State<RefreshScene> createState() => _RefreshSceneState();
}

const _sayings = [
  ('prajñānam brahma', 'Consciousness is Brahman', 'Aitareya', Color(0xFFF97316)),
  ('aham brahmāsmi', 'I am Brahman', 'Brihadaranyaka', Color(0xFF3B82F6)),
  ('tat tvam asi', 'That thou art', 'Chandogya', Color(0xFF14B8A6)),
  ('ayam ātmā brahma', 'This Self is Brahman', 'Mandukya', Color(0xFF8B5CF6)),
  ('sarvam khalv idam brahma', 'All this is Brahman', 'Chandogya', Color(0xFFEC4899)),
  ('satyam jñānam anantam brahma', 'Brahman is truth, knowledge, the infinite', 'Taittiriya', Color(0xFFF59E0B)),
  ('neti neti', 'Not this, not this', 'Brihadaranyaka', Color(0xFF10B981)),
  ('īśāvāsyam idam sarvam', 'All this is pervaded by the Lord', 'Isha', Color(0xFF6366F1)),
];

class _RefreshSceneState extends State<RefreshScene> {
  var _shown = 5;

  Future<void> _refresh() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _shown = _shown % _sayings.length + 1);
  }

  @override
  Widget build(BuildContext context) {
    final page = scenePage(context);
    const clamp = bool.fromEnvironment('CLAMP');
    return GlassScope(
      surface: page,
      child: Material(
        color: page,
        child: ScrollConfiguration(
          behavior: const MaterialScrollBehavior().copyWith(
            dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus},
          ),
          child: GlassRefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(parent: clamp ? ClampingScrollPhysics() : BouncingScrollPhysics()),
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
              itemCount: _shown,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final (sa, en, up, c) = _sayings[_sayings.length - 1 - (i + _sayings.length - _shown) % _sayings.length];
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: LinearGradient(colors: [c, Color.lerp(c, Colors.black, 0.35)!]),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(sa, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white)),
                      Text(en, style: const TextStyle(fontSize: 14, color: Colors.white)),
                      Text('$up Upanishad', style: TextStyle(fontSize: 12, color: Colors.white70)),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
