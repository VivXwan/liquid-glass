import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/src/engine/render_glass.dart' show glassPassOrigin;

/// [layers] nested root first; returns the innermost.
Layer _chain(List<ContainerLayer> layers) {
  for (var i = 1; i < layers.length; i++) {
    layers[i - 1].append(layers[i]);
  }
  return layers.last;
}

void main() {
  const screen = Size(1000, 800);

  test('no clip above the glass: the pass is the screen', () {
    final leaf = _chain([OffsetLayer(), OffsetLayer(offset: const Offset(40, 60)), OpacityLayer(alpha: 100)]);
    expect(glassPassOrigin(leaf, screen), Offset.zero);
  });

  test('a clip moves the pass to its top-left, through the offsets above it, floored', () {
    final leaf = _chain([
      OffsetLayer(),
      OffsetLayer(offset: const Offset(5, 7)),
      ClipRectLayer(clipRect: const Rect.fromLTWH(10.5, 20.5, 100, 100)),
      OpacityLayer(alpha: 100),
    ]);
    expect(glassPassOrigin(leaf, screen), const Offset(15, 27));
  });

  test('nested clips intersect', () {
    final leaf = _chain([
      OffsetLayer(),
      ClipRRectLayer(clipRRect: RRect.fromLTRBR(-50, 30, 400, 400, const Radius.circular(8))),
      ClipRectLayer(clipRect: const Rect.fromLTWH(12, 0, 300, 300)),
      OpacityLayer(alpha: 100),
    ]);
    expect(glassPassOrigin(leaf, screen), const Offset(12, 30));
  });

  test('a scale above a clip scales its place', () {
    final leaf = _chain([
      TransformLayer(transform: Matrix4.diagonal3Values(2, 2, 1)),
      ClipRectLayer(clipRect: const Rect.fromLTWH(10, 15, 50, 50)),
      OpacityLayer(alpha: 100),
    ]);
    expect(glassPassOrigin(leaf, screen), const Offset(20, 30));
  });
}
