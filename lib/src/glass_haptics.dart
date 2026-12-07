import 'dart:async' show unawaited;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'glass_theme.dart';

/// What the glass lets the hand feel, where [GlassTheme.haptics] is on (the default). The kit's
/// parts play these themselves; an app's own glass can too: `GlassHaptic.snap.play(context)`.
enum GlassHaptic {
  /// A press that does something: a button, an item of a button group (a light tap).
  press,

  /// A switch or a checkbox turned (a light tap).
  toggle,

  /// A tab or a slider's step settling into place (the faint click of a picker wheel).
  snap,

  /// A slide confirmed: the thumb reached the end (a firmer tap).
  confirm;

  /// Plays this at [context], unless the theme there has haptics off.
  void play(BuildContext context) {
    if (!GlassTheme.of(context).haptics) return;
    unawaited(switch (this) {
      press || toggle => HapticFeedback.lightImpact(),
      snap => HapticFeedback.selectionClick(),
      confirm => HapticFeedback.mediumImpact(),
    });
  }
}
