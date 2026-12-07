import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

void main() {
  testWidgets('glass in a GlassBackdropGroup shares one backdrop; two groups, two; none outside', (tester) async {
    final a = GlobalKey(), b = GlobalKey(), c = GlobalKey(), d = GlobalKey();
    await tester.pumpWidget(Column(
      children: [
        GlassBackdropGroup(child: Column(children: [SizedBox(key: a), SizedBox(key: b)])),
        GlassBackdropGroup(child: SizedBox(key: c)),
        SizedBox(key: d),
      ],
    ));
    final ia = GlassBackdropGroup.idOf(a.currentContext!), ib = GlassBackdropGroup.idOf(b.currentContext!);
    final ic = GlassBackdropGroup.idOf(c.currentContext!);
    expect(ia, isNotNull);
    expect(ia, ib);
    expect(ic, isNot(ia));
    expect(GlassBackdropGroup.idOf(d.currentContext!), isNull);
    // Kept across rebuilds.
    await tester.pumpWidget(Column(
      children: [
        GlassBackdropGroup(child: Column(children: [SizedBox(key: a), SizedBox(key: b)])),
        GlassBackdropGroup(child: SizedBox(key: c)),
        SizedBox(key: d),
      ],
    ));
    expect(GlassBackdropGroup.idOf(a.currentContext!), ia);
  });
}
