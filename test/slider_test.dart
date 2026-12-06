import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// A slider that keeps its own value, and the values it reported.
class _Host extends StatefulWidget {
  const _Host({required this.seen, this.enabled = true});
  final List<double> seen;
  final bool enabled;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  double value = 40;
  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: GlassScope(
            surface: const Color(0xFFECECEE),
            child: Center(
              child: SizedBox(
                width: 384,
                child: GlassSlider(
                  label: 'Brightness',
                  value: value,
                  onChanged: widget.enabled
                      ? (v) {
                          widget.seen.add(v);
                          setState(() => value = v);
                        }
                      : null,
                ),
              ),
            ),
          ),
        ),
      );
}

Rect _track(WidgetTester tester) => tester.getRect(find.descendant(of: find.byType(GlassSlider), matching: find.byType(Listener)).first);

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('the label and the value sit above the track', (tester) async {
    await tester.pumpWidget(_Host(seen: []));
    expect(find.text('Brightness'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
  });

  testWidgets('dragged, the value follows the finger; pressed on the track, it jumps there', (tester) async {
    final seen = <double>[];
    await tester.pumpWidget(_Host(seen: seen));
    final t = _track(tester);
    final g = await tester.startGesture(Offset(t.left + 0.4 * t.width, t.center.dy));
    await g.moveBy(Offset(t.width * 0.2, 0));
    await tester.pump(const Duration(milliseconds: 16));
    expect(seen.last, 60);
    await g.up();
    await tester.pumpAndSettle();
    await tester.tapAt(Offset(t.left + 0.9 * t.width, t.center.dy));
    await tester.pumpAndSettle();
    expect(seen.last, 90);
    expect(find.text('90'), findsOneWidget);
  });

  testWidgets('keys: arrows step it, Page Up a tenth, End the end', (tester) async {
    final seen = <double>[];
    await tester.pumpWidget(_Host(seen: seen));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(seen, [41, 51, 100]);
  });

  testWidgets('disabled, it is faded and nothing moves it', (tester) async {
    final seen = <double>[];
    await tester.pumpWidget(_Host(seen: seen, enabled: false));
    final t = _track(tester);
    await tester.tapAt(Offset(t.left + 0.9 * t.width, t.center.dy));
    await tester.pumpAndSettle();
    expect(seen, isEmpty);
    expect(tester.widget<Opacity>(find.descendant(of: find.byType(GlassSlider), matching: find.byType(Opacity)).first).opacity, 0.4);
  });

  testWidgets('a screen reader hears a slider named by its label, with its value', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_Host(seen: []));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Brightness')),
      matchesSemantics(
        label: 'Brightness',
        value: '40',
        increasedValue: '50',
        decreasedValue: '30',
        isSlider: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasIncreaseAction: true,
        hasDecreaseAction: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();
  });
}
