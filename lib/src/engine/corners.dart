import 'package:flutter/widgets.dart';

/// Clips to glass's outline: its rounded box, or (with corner smoothing) Apple's continuous
/// corners, as Flutter's rounded superellipse draws them.
Widget clipGlass({required BorderRadius radius, required double smoothing, required Widget child}) =>
    smoothing > 0 ? ClipRSuperellipse(borderRadius: radius, child: child) : ClipRRect(borderRadius: radius, child: child);

/// A fill (and a hairline) in glass's outline, as [clipGlass] clips.
Decoration glassFill({Color? color, required BorderRadius radius, Color? line, required double smoothing}) => smoothing > 0
    ? ShapeDecoration(
        color: color,
        shape: RoundedSuperellipseBorder(borderRadius: radius, side: line == null ? BorderSide.none : BorderSide(color: line)),
      )
    : BoxDecoration(color: color, borderRadius: radius, border: line == null ? null : Border.all(color: line));
