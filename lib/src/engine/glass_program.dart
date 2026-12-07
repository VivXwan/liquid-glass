import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// Loads liquid_glass.frag once for the whole app.
abstract final class GlassProgram {
  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram?>? _loading;
  static Object? error;

  /// Whether glass can be drawn here at all: backdrop shaders need Impeller. (Built with
  /// --dart-define=GLASS_NO_SHADER=true, never: to see the look where it cannot be.)
  static bool get supported => !const bool.fromEnvironment('GLASS_NO_SHADER') && ui.ImageFilter.isShaderFilterSupported;

  /// The loaded program, or null until [load] completes (or when it cannot load).
  static ui.FragmentProgram? get program => _program;

  static Future<ui.FragmentProgram?> load() {
    if (!supported) return SynchronousFuture(null);
    return _loading ??= ui.FragmentProgram.fromAsset('packages/liquid_glass_ui/shaders/liquid_glass.frag').then(
      (p) => _program = p,
      onError: (Object e) {
        error = e;
        debugPrint('[liquid_glass_ui] shader failed to load: $e');
        return null;
      },
    );
  }
}

/// Tests have no shader: glass moves as if it were drawn while this is set (through
/// [GlassLayer.debugAssumeDrawn]). Inside the package only.
bool glassAssumeDrawn = false;
