import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

final _layers = [
  const GlassSearchLayer(
    value: 'apps',
    label: 'Apps',
    icon: Icon(Icons.apps),
    items: [
      GlassSearchItem(value: 'notes', label: 'Notes'),
      GlassSearchItem(value: 'maps', label: 'Maps'),
      GlassSearchItem(value: 'gita', label: 'Gita', keywords: ['scripture']),
    ],
  ),
  GlassSearchLayer(
    value: 'files',
    label: 'Files',
    icon: const Icon(Icons.folder),
    search: (q) => Future.delayed(const Duration(milliseconds: 500), () => [
          if ('nasadiya.pdf'.contains(q.toLowerCase())) const GlassSearchItem(value: 'nasadiya', label: 'Nasadiya.pdf', description: 'Documents'),
        ]),
  ),
  const GlassSearchLayer(value: 'people', label: 'People', icon: Icon(Icons.people), items: [GlassSearchItem(value: 'vyasa', label: 'Vyasa')]),
];

Widget _app(List<String> seen, {FocusNode? focus}) => MaterialApp(
      home: Scaffold(
        body: GlassScope(
          surface: const Color(0xFFECECEE),
          child: Column(
            children: [
              const SizedBox(height: 40),
              GlassSearch(label: 'Search', placeholder: 'Search', width: 448, layers: _layers, focusNode: focus, onAction: (item, layer) => seen.add('${layer.value}:${item.value}')),
              // Something after the field: the open field lies over it.
              Container(height: 300, color: const Color(0xFFFF0000)),
            ],
          ),
        ),
      ),
    );

double _height(WidgetTester tester) => tester.getSize(find.byType(GlassLayer)).height;

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('typing ranks the results, completes the text, and the field grows over what follows', (tester) async {
    final seen = <String>[];
    await tester.pumpWidget(_app(seen));
    expect(_height(tester), 48);
    await tester.enterText(find.byType(TextField), 'n');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Notes starts with it; the slow layer has not answered yet.
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Nasadiya.pdf'), findsNothing);
    expect(find.text('otes'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Nasadiya.pdf'), findsOneWidget);
    expect(_height(tester), greaterThan(150));
    // The results are over the red box and answer a press.
    await tester.tap(find.text('Nasadiya.pdf'));
    await tester.pumpAndSettle();
    expect(seen, ['files:nasadiya']);
    // Done, the field empties and shuts.
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
    expect(_height(tester), 48);
  });

  testWidgets('arrows move through the results, Enter runs one, Tab takes the completion, Escape empties', (tester) async {
    final seen = <String>[];
    await tester.pumpWidget(_app(seen));
    await tester.enterText(find.byType(TextField), 'ma');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Maps');
    await tester.enterText(find.byType(TextField), 'scripture');
    await tester.pumpAndSettle();
    expect(find.text('Gita'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(seen, ['apps:gita']);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('No results'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
  });

  testWidgets('waited on empty, the layers bud off as droplets; one looks in its layer alone, Backspace lets it go', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_app([], focus: focus));
    focus.requestFocus();
    await tester.pump();
    final apps = find.bySemanticsLabel('Apps');
    expect(tester.widget<GlassLayer>(find.byType(GlassLayer)).droplet, GlassDroplet.merged);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tester.widget<GlassLayer>(find.byType(GlassLayer)).droplet, GlassDroplet.apart);
    await tester.tap(apps.first);
    await tester.pumpAndSettle();
    // The chosen layer lists what it has, and shows in the field.
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Vyasa'), findsNothing);
    expect(tester.widget<GlassLayer>(find.byType(GlassLayer)).droplet, GlassDroplet.merged);
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pumpAndSettle();
    expect(find.text('Notes'), findsNothing);
  });

  testWidgets('the arrow down moves the highlight, Enter runs the highlighted result', (tester) async {
    final seen = <String>[];
    await tester.pumpWidget(_app(seen));
    await tester.enterText(find.byType(TextField), 'a');
    await tester.pump(const Duration(milliseconds: 100));
    // All three contain it: the layers' order holds (Maps, Gita, then Vyasa).
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(seen, ['apps:gita']);
  });

  Widget arriving({bool still = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(
            body: GlassScope(
              surface: const Color(0xFFECECEE),
              child: Center(child: GlassSearch(label: 'Search', placeholder: 'Search', width: 448, layers: _layers, arrive: true)),
            ),
          ),
        ),
      );

  Rect fieldRect(WidgetTester tester) => tester.getRect(find.byType(GlassLayer).first);
  double opacityOf(WidgetTester tester) =>
      tester.widgetList<Opacity>(find.ancestor(of: find.byType(GlassLayer).first, matching: find.byType(Opacity))).fold(1.0, (o, w) => o * w.opacity);

  testWidgets('arrive: the field comes in out of a blur, a little large, in 149 ms', (tester) async {
    await tester.pumpWidget(arriving());
    // As it is built: unseen, 10% larger and blurred.
    expect(opacityOf(tester), 0);
    expect(fieldRect(tester).width, closeTo(448 * 1.1, 0.5));
    expect(find.ancestor(of: find.byType(GlassLayer).first, matching: find.byType(ImageFiltered)), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));
    final mid = fieldRect(tester).width;
    expect(mid, lessThan(448 * 1.1));
    expect(opacityOf(tester), greaterThan(0.5));
    // The curve overshoots: a moment it is a touch smaller than itself, then settles.
    var under = false;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 8));
      if (fieldRect(tester).width < 447.5) under = true;
    }
    expect(under, isTrue);
    await tester.pump(const Duration(milliseconds: 100));
    expect(fieldRect(tester).width, 448);
    expect(find.ancestor(of: find.byType(GlassLayer).first, matching: find.byType(ImageFiltered)), findsNothing);
    expect(opacityOf(tester), 1);
    expect(GlassSearchMotion.arrive, const Duration(milliseconds: 149));
  });

  testWidgets('arrive under reduced motion: only a fade', (tester) async {
    await tester.pumpWidget(arriving(still: true));
    expect(fieldRect(tester).width, 448);
    await tester.pump(const Duration(milliseconds: 75));
    expect(opacityOf(tester), inExclusiveRange(0.3, 1));
    expect(fieldRect(tester).width, 448);
    expect(find.ancestor(of: find.byType(GlassLayer).first, matching: find.byType(ImageFiltered)), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(opacityOf(tester), 1);
  });

  group('a placeholder too long for the field', () {
    const long = 'Search the Upanishads, the Gita, the Yoga Sutras and the teachers who wrote on them';
    Widget field(String placeholder, {bool still = false}) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: Scaffold(
              body: GlassScope(
                surface: const Color(0xFFECECEE),
                child: Center(child: GlassSearch(label: 'Search', placeholder: placeholder, width: 320, layers: _layers)),
              ),
            ),
          ),
        );
    final flow = find.descendant(of: find.byType(ShaderMask), matching: find.byType(Transform));
    double at(WidgetTester tester) => tester.widget<Transform>(flow.first).transform.getTranslation().x;

    testWidgets('flows through it without end, two copies 40 px apart, at 44 px a second, faded at its ends', (tester) async {
      await tester.pumpWidget(field(long));
      await tester.pump();
      expect(find.text(long), findsNWidgets(2));
      await tester.pump(const Duration(milliseconds: 500));
      final a = at(tester);
      await tester.pump(const Duration(milliseconds: 500));
      expect(a - at(tester), closeTo(22, 0.5));
      // Each copy is the text and its gap: one period on, the flow is back where it was.
      final w = tester.getSize(find.text(long).first).width;
      final period = (w + 40) / 44;
      await tester.pump(Duration(microseconds: (period * 1e6).round()));
      expect(at(tester), closeTo(a - 22, 0.5));
      // Typing takes it away, and its clock with it.
      await tester.enterText(find.byType(TextField), 'g');
      await tester.pump();
      expect(find.text(long), findsNothing);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('still under reduced motion, still faded; a short one is only itself', (tester) async {
      await tester.pumpWidget(field(long, still: true));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(at(tester), 0);
      expect(find.byType(ShaderMask), findsOneWidget);
      await tester.pumpWidget(field('Search'));
      await tester.pump();
      expect(find.text('Search'), findsOneWidget);
      expect(flow, findsNothing);
    });
  });
}
