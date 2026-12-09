import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/testing.dart';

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

  testWidgets('what sits on a glass is a group of its own: it lies over that glass and must see it', (tester) async {
    final beside = GlobalKey(), on = GlobalKey(), alongside = GlobalKey(), deeper = GlobalKey();
    await tester.pumpWidget(glassTestApp(GlassBackdropGroup(
      child: Column(
        children: [
          SizedBox(key: beside),
          GlassCard(child: Column(children: [SizedBox(key: on), SizedBox(key: alongside), GlassCard(child: SizedBox(key: deeper))])),
        ],
      ),
    )));
    final page = GlassBackdropGroup.idOf(beside.currentContext!);
    final card = GlassBackdropGroup.idOf(on.currentContext!);
    final inner = GlassBackdropGroup.idOf(deeper.currentContext!);
    expect(page, isNotNull);
    expect(card, isNotNull);
    expect(card, isNot(page));
    expect(GlassBackdropGroup.idOf(alongside.currentContext!), card); // a card's controls share
    expect(inner, isNotNull);
    expect(inner, isNot(card));
  });
}
