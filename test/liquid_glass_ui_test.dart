import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/src/engine/constants.dart';
import 'package:liquid_glass_ui/src/engine/spring.dart';

void main() {
  test('a spring settles on its target', () {
    final s = Spring();
    var moving = true;
    for (var i = 0; i < 600 && moving; i++) {
      moving = s.step(1, Springs.press, 1 / 60);
    }
    expect(moving, isFalse);
    expect(s.x, 1);
  });

  test('an underdamped spring overshoots', () {
    final s = Spring();
    var peak = 0.0;
    for (var i = 0; i < 120; i++) {
      s.step(1, Springs.hoverY, 1 / 60);
      if (s.x > peak) peak = s.x;
    }
    expect(peak, greaterThan(1));
  });
}
