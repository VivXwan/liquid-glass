import 'package:flutter/material.dart';

/// Whether a scene is drawn on a dark page: the app's light or dark mode (it follows the
/// system's until the gallery's switch says otherwise), or DARK=true for a capture.
bool sceneDark(BuildContext context) => const bool.fromEnvironment('DARK') || Theme.of(context).brightness == Brightness.dark;

/// The page under a scene's glass: the site's light page (neutral-100 and a touch of blue), or
/// its dark one.
Color scenePage(BuildContext context, {Color light = const Color(0xFFECECEE), Color dark = const Color(0xFF121315)}) =>
    sceneDark(context) ? dark : light;

/// Text on that page: neutral-900, or white.
Color sceneInk(BuildContext context) => sceneDark(context) ? Colors.white : const Color(0xFF171717);
