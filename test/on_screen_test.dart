import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/src/engine/render_glass.dart';

void main() {
  testWidgets('a box moved under a parent not yet laid out has no place on screen until it is', (tester) async {
    final box = GlobalKey();
    var wrapped = false;
    final seen = <Offset?>[];
    final aims = <double>[];
    late StateSetter rebuild;
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: StatefulBuilder(builder: (context, setState) {
        rebuild = setState;
        final child = SizedBox(key: box, width: 10, height: 10);
        return Column(children: [
          if (wrapped) FractionalTranslation(translation: Offset.zero, child: child) else child,
          // Asks while the frame builds, as the glass does for its light.
          Builder(builder: (_) {
            seen.add(glassOnScreen(box.currentContext?.findRenderObject()));
            aims.add(glassLightAim(Offset.zero, box.currentContext?.findRenderObject()));
            return const SizedBox();
          }),
        ]);
      }),
    ));
    expect(seen.last, isNull); // the first build: nothing laid out yet

    await tester.pump();
    rebuild(() {});
    await tester.pump();
    expect(seen.last, isNotNull); // laid out: it has a place

    rebuild(() => wrapped = true); // the laid-out box moves under a new parent
    await tester.pump();
    expect(seen.last, isNull);
    expect(tester.takeException(), isNull);
    expect(aims.last, -math.pi / 2); // the light, asked then, comes from straight up

    rebuild(() {});
    await tester.pump();
    expect(seen.last, const Offset(400, 5));
  });
}
