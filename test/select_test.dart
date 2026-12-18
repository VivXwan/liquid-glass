import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

const _speeds = [
  GlassSelectOption(value: 'standard', label: 'Standard'),
  GlassSelectOption(value: 'express', label: 'Express'),
  GlassSelectOption(value: 'same-day', label: 'Same day'),
  GlassSelectOption(value: 'pickup', label: 'Pickup (closed today)', enabled: false),
];

class _Select extends StatefulWidget {
  const _Select({required this.seen, this.top = 100, this.enabled = true});
  final List<String> seen;
  final double top;
  final bool enabled;
  @override
  State<_Select> createState() => _SelectState();
}

class _SelectState extends State<_Select> {
  String? value;
  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: GlassScope(
            surface: const Color(0xFFECECEE),
            child: Stack(
              children: [
                Positioned(
                  left: 100,
                  top: widget.top,
                  child: GlassSelect<String>(
                    label: 'Delivery',
                    placeholder: 'Choose a speed',
                    value: value,
                    enabled: widget.enabled,
                    options: _speeds,
                    onChanged: (v) {
                      widget.seen.add(v);
                      setState(() => value = v);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

typedef _Motion = ({double open, double bridge, bool joined, bool parted, double out, bool showing, Rect? surface});
_Motion _motion(WidgetTester tester) => GlassPopup.debugMotionOf(tester.element(find.byType(GlassPopup)));
Rect _trigger(WidgetTester tester) => tester.getRect(find.byType(GlassPopup));

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);
  testWidgets('it opens when the press is let go on it, not when it lands; a press dragged off opens nothing', (tester) async {
    await tester.pumpWidget(_Select(seen: []));
    final g = await tester.startGesture(_trigger(tester).center);
    await tester.pump(const Duration(milliseconds: 100));
    expect(_motion(tester).showing, isFalse);
    await g.moveTo(_trigger(tester).center + const Offset(0, 200));
    await g.up();
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isFalse);
    await tester.tapAt(_trigger(tester).center);
    await tester.pump();
    expect(_motion(tester).showing, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Express'), findsOneWidget);
  });

  testWidgets('the list swells out on a neck that snaps, below the button and as wide as it', (tester) async {
    await tester.pumpWidget(_Select(seen: []));
    await tester.tapAt(_trigger(tester).center);
    var joined = false, partedLater = false;
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final m = _motion(tester);
      if (m.joined) joined = true;
      if (joined && m.parted) partedLater = true;
    }
    expect(joined, isTrue, reason: 'the surface and its control are one body at first');
    expect(partedLater, isTrue, reason: 'then the neck snaps');
    await tester.pumpAndSettle();
    final m = _motion(tester);
    final t = _trigger(tester);
    expect(m.open, 1);
    expect(m.out, 1);
    expect(m.surface!.top, closeTo(t.bottom + 12, 0.5));
    expect(m.surface!.width, closeTo(t.width, 0.5));
    expect(m.surface!.left, closeTo(t.left, 0.5));
  });

  testWidgets('the options come in one after another', (tester) async {
    await tester.pumpWidget(_Select(seen: []));
    await tester.tapAt(_trigger(tester).center);
    double opacityOf(String text) {
      final o = tester.widgetList<Opacity>(find.ancestor(of: find.text(text), matching: find.byType(Opacity)));
      return o.fold(1.0, (v, e) => v * e.opacity);
    }

    var seenStaggered = false;
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final first = opacityOf('Standard'), third = opacityOf('Same day');
      if (first > 0.3 && third < first - 0.2) seenStaggered = true;
    }
    expect(seenStaggered, isTrue);
    await tester.pumpAndSettle();
    expect(opacityOf('Standard'), 1);
    expect(opacityOf('Pickup (closed today)'), closeTo(0.4, 1e-6), reason: 'a disabled option stays faded');
  });

  testWidgets('a tap on an option chooses it and closes by the same motion backwards; a disabled one does nothing', (tester) async {
    final seen = <String>[];
    await tester.pumpWidget(_Select(seen: seen));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pickup (closed today)'));
    await tester.pumpAndSettle();
    expect(seen, isEmpty);
    expect(_motion(tester).showing, isTrue);
    await tester.tap(find.text('Express'));
    await tester.pump();
    expect(seen, ['express']);
    // Played backwards: the glass goes back in, then the popup leaves.
    var was = _motion(tester).open;
    var shrank = false;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = _motion(tester).open;
      if (now < was - 0.01) shrank = true;
      was = now;
    }
    expect(shrank, isTrue);
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isFalse);
    expect(find.text('Express'), findsOneWidget, reason: 'the button shows the choice');
  });

  testWidgets('a press outside closes it without a choice', (tester) async {
    final seen = <String>[];
    await tester.pumpWidget(_Select(seen: seen));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(700, 560));
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isFalse);
    expect(seen, isEmpty);
  });

  testWidgets('a second press on the button shuts it, and the button opens again on the next press', (tester) async {
    await tester.pumpWidget(_Select(seen: []));
    for (var round = 0; round < 3; round++) {
      await tester.tapAt(_trigger(tester).center);
      await tester.pumpAndSettle();
      expect(_motion(tester).showing, isTrue, reason: 'round $round: opens');
      // The press that shuts it lands on the barrier over the button.
      await tester.tapAt(_trigger(tester).center);
      await tester.pumpAndSettle();
      expect(_motion(tester).showing, isFalse, reason: 'round $round: shuts and stays shut');
    }
  });

  testWidgets('from the keyboard it opens and shuts at once: arrows move, Enter chooses, Escape shuts', (tester) async {
    final seen = <String>[];
    await tester.pumpWidget(_Select(seen: seen));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_motion(tester).open, 1, reason: 'no motion for a key');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(seen, ['express']);
    expect(_motion(tester).open, 0);
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isFalse);
    // Focus is back on the button: Space opens it again, Escape shuts it.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isFalse);
    expect(seen, ['express']);
  });

  testWidgets('with no room below it opens above; disabled, it does not open', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_Select(seen: [], top: 480));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    final m = _motion(tester);
    expect(m.surface!.bottom, closeTo(_trigger(tester).top - 12, 0.5));
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_Select(seen: [], enabled: false));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isFalse);
  });
}
