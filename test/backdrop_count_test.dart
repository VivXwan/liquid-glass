import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

void main() {
  test('backdropsUnder counts the backdrop filters at any depth, by kind', () {
    final root = ContainerLayer();
    final nested = ContainerLayer();
    root.append(BackdropFilterLayer(filter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2)));
    root.append(nested);
    nested.append(BackdropFilterLayer(filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4)));
    nested.append(OpacityLayer(alpha: 128));
    expect(GlassStats.backdropsUnder(root), {'blur': 2});
    expect(GlassStats.backdropsUnder(ContainerLayer()), isEmpty);
  });
}
