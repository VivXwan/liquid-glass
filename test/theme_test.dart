import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/src/engine/glass_lens.dart';
import 'package:liquid_glass_ui/src/engine/uniform_layout.g.dart';

Widget _app(Widget child, {GlassTheme? glass, Brightness brightness = Brightness.light}) => MaterialApp(
      theme: ThemeData(brightness: brightness, extensions: [?glass]),
      themeAnimationDuration: Duration.zero,
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  test('presets, copyWith and lerp', () {
    expect(GlassTheme.clear, const GlassTheme());
    expect(GlassTheme.frosted.blur, 8);
    expect(GlassTheme.ios.optics.bendMode, GlassBendMode.bezel);
    final tinted = GlassTheme.tinted(const Color(0xFF3366FF));
    expect(tinted.optics.tintColor, const Color(0xFF3366FF));
    expect(tinted.optics.dark?.tintColor, isNotNull);
    final dark = GlassTheme.frosted.copyWith(surface: const Color(0xFF0A0A0A), haptics: false);
    expect(dark.blur, 8);
    expect(dark.haptics, isFalse);
    expect(dark, isNot(GlassTheme.frosted));
    final half = GlassTheme.clear.lerp(GlassTheme.frosted, 0.5);
    expect(half.blur, 4);
    expect(half.optics, GlassTheme.frosted.optics);
    expect(GlassTheme.clear.lerp(GlassTheme.frosted, 0.25).optics, GlassTheme.clear.optics);
  });

  test('quality: full unless asked, kept by copyWith, changed half-way by lerp', () {
    expect(GlassTheme.clear.quality, GlassQuality.full);
    final low = GlassTheme.frosted.copyWith(quality: GlassQuality.low);
    expect(low.quality, GlassQuality.low);
    expect(low.blur, 8);
    expect(low, isNot(GlassTheme.frosted));
    expect(low.copyWith(blur: 2).quality, GlassQuality.low);
    expect(GlassTheme.frosted.lerp(low, 0.4).quality, GlassQuality.full);
    expect(GlassTheme.frosted.lerp(low, 0.6).quality, GlassQuality.low);

    // What the shader is told: 1 at full quality, 0 at low.
    final lens = GlassLens(
      width: 100,
      height: 40,
      unit: 1,
      cx: 50,
      cy: 20,
      hx: 50,
      hy: 20,
      radius: 20,
      bevel: 10,
      shadow: 0,
      shadowSoftness: 0,
      shadowOffset: 0,
      color: (r: 1.0, g: 1.0, b: 1.0),
      surface: (r: 0.9, g: 0.9, b: 0.9),
    );
    expect(lens.uniforms(origin: Offset.zero, dpr: 2)[UniformLayout.uQuality], 1);
    expect(lens.uniforms(origin: Offset.zero, dpr: 2, low: true)[UniformLayout.uQuality], 0);
  });

  testWidgets('of: the theme in ThemeData, or clear', (tester) async {
    late BuildContext at;
    Widget probe() => Builder(builder: (context) {
          at = context;
          return const SizedBox();
        });
    await tester.pumpWidget(_app(probe()));
    expect(GlassTheme.of(at), GlassTheme.clear);
    await tester.pumpWidget(_app(probe(), glass: GlassTheme.ios));
    expect(GlassTheme.of(at), GlassTheme.ios);
  });

  testWidgets('the surface and the plain mode come from the theme where no scope says', (tester) async {
    late BuildContext at, inPanel;
    await tester.pumpWidget(_app(
      glass: const GlassTheme(surface: Color(0xFF101014), reduceTransparency: true),
      Column(children: [
        Builder(builder: (context) {
          at = context;
          return const SizedBox();
        }),
        GlassScope(
          surface: const Color(0xFFFFFFFF),
          reduceTransparency: false,
          child: Builder(builder: (context) {
            inPanel = context;
            return const SizedBox();
          }),
        ),
      ]),
    ));
    expect(GlassScope.surfaceOf(at), const Color(0xFF101014));
    expect(GlassScope.plainOf(at), isTrue);
    expect(GlassScope.surfaceOf(inPanel), const Color(0xFFFFFFFF));
    expect(GlassScope.plainOf(inPanel), isFalse);
    // A top scope with no surface of its own takes the theme's.
    await tester.pumpWidget(_app(
      glass: const GlassTheme(surface: Color(0xFF101014)),
      GlassScope(child: Builder(builder: (context) {
        at = context;
        return const SizedBox();
      })),
    ));
    expect(GlassScope.surfaceOf(at), const Color(0xFF101014));
    // No theme: the scaffold's.
    await tester.pumpWidget(_app(Builder(builder: (context) {
      at = context;
      return const SizedBox();
    })));
    expect(GlassScope.surfaceOf(at), ThemeData().scaffoldBackgroundColor);
  });

  testWidgets('every glass takes the theme\'s optics under its own, and at least its frost', (tester) async {
    final inside = GlobalKey();
    Widget glass({GlassOptics optics = const GlassOptics(), double blur = 0, GlassMaterial material = GlassMaterial.clear}) => SizedBox(
          width: 200,
          height: 80,
          child: GlassLayer(material: material, optics: optics, blur: blur, child: SizedBox.expand(key: inside)),
        );
    await tester.pumpWidget(_app(glass(), glass: GlassTheme.frosted));
    var look = GlassLayer.debugLookOf(inside.currentContext!)!;
    expect(look.blur, 8);
    expect(look.optics.saturation, 1.4);
    expect(look.optics.frostMix, 0.9);

    // The glass's own optics win, and a deeper frost of its own stays.
    await tester.pumpWidget(_app(glass(optics: const GlassOptics(saturation: 2), blur: 12), glass: GlassTheme.frosted));
    look = GlassLayer.debugLookOf(inside.currentContext!)!;
    expect(look.blur, 12);
    expect(look.optics.saturation, 2);
    expect(look.optics.frostEdge, 1.15);

    // Tinted material is not frosted by the theme.
    await tester.pumpWidget(_app(glass(material: GlassMaterial.tinted), glass: GlassTheme.frosted));
    expect(GlassLayer.debugLookOf(inside.currentContext!)!.blur, 0);

    // The iOS-like bezel reaches every glass that keeps the default bend.
    await tester.pumpWidget(_app(glass(), glass: GlassTheme.ios));
    look = GlassLayer.debugLookOf(inside.currentContext!)!;
    expect(look.optics.bendMode, GlassBendMode.bezel);
    expect(look.optics.rimShine, 0.6);

    // No theme: the glass's own, untouched.
    await tester.pumpWidget(_app(glass(optics: const GlassOptics(refraction: 1.5))));
    look = GlassLayer.debugLookOf(inside.currentContext!)!;
    expect(look.optics, const GlassOptics(refraction: 1.5));
    expect(look.blur, 0);
  });

  testWidgets('a button and a card on a frosted, tinted theme draw without trouble', (tester) async {
    await tester.pumpWidget(_app(
      glass: GlassTheme.tinted(const Color(0xFFFFB347)).copyWith(blur: 6),
      brightness: Brightness.dark,
      Column(mainAxisSize: MainAxisSize.min, children: [
        GlassButton(onPressed: () {}, child: const Text('Om')),
        const GlassCard(child: Text('Tat tvam asi')),
      ]),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.text('Tat tvam asi'), findsOneWidget);
  });
}
