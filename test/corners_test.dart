import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/src/engine/glass_lens.dart';
import 'package:liquid_glass_ui/src/engine/uniform_layout.g.dart';

void main() {
  test('cornerSmoothing merges, compares and reaches the shader', () {
    const a = GlassOptics(cornerSmoothing: 0.6);
    expect(const GlassOptics().merge(a).cornerSmoothing, 0.6);
    expect(a.merge(const GlassOptics(rim: 2)).cornerSmoothing, 0.6);
    expect(a, isNot(const GlassOptics()));
    expect(a, const GlassOptics(cornerSmoothing: 0.6));
    expect(a.hashCode, const GlassOptics(cornerSmoothing: 0.6).hashCode);
    expect(GlassTheme.ios.optics.cornerSmoothing, 1);

    GlassLens lens(double s) => GlassLens(
          width: 100, height: 40, unit: 1, cx: 50, cy: 20, hx: 50, hy: 20, radius: 20, bevel: 10,
          shadow: 0, shadowSoftness: 0, shadowOffset: 0,
          color: (r: 1.0, g: 1.0, b: 1.0), surface: (r: 0.9, g: 0.9, b: 0.9),
          tune: GlassTune(cornerSmoothing: s),
        );
    expect(lens(0).uniforms(origin: Offset.zero, dpr: 2)[UniformLayout.uSmooth], 0);
    expect(lens(0.5).uniforms(origin: Offset.zero, dpr: 2)[UniformLayout.uSmooth], 0.5);
    expect(lens(3).uniforms(origin: Offset.zero, dpr: 2)[UniformLayout.uSmooth], 1);
  });

  testWidgets('where glass is not drawn, the plain look is clipped and filled as a squircle', (tester) async {
    Widget app(GlassOptics optics) => MaterialApp(
          theme: ThemeData(extensions: [GlassTheme(optics: optics)]),
          home: Scaffold(
            body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const GlassCard(width: 200, height: 120),
                GlassButton(onPressed: () {}, child: const Text('Om')),
              ]),
            ),
          ),
        );
    await tester.pumpWidget(app(const GlassOptics()));
    expect(find.byType(ClipRSuperellipse), findsNothing);
    expect(find.byType(ClipRRect), findsWidgets);
    await tester.pumpWidget(app(const GlassOptics(cornerSmoothing: 1)));
    await tester.pump(const Duration(milliseconds: 400)); // the theme's change-over
    expect(find.byType(ClipRSuperellipse), findsNWidgets(2));
    // Drawn plainly by choice, the flat fills take the outline too.
    await tester.pumpWidget(GlassScope(reduceTransparency: true, child: app(const GlassOptics(cornerSmoothing: 1))));
    await tester.pump(const Duration(milliseconds: 400));
    final fills = tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)).map((d) => d.decoration).whereType<ShapeDecoration>();
    expect(fills.where((d) => d.shape is RoundedSuperellipseBorder), isNotEmpty);
  });
}
