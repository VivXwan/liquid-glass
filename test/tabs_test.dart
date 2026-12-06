import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

const _options = [
  GlassTabOption(value: 'day', label: 'Day'),
  GlassTabOption(value: 'week', label: 'Week'),
  GlassTabOption(value: 'month', label: 'Month'),
  GlassTabOption(value: 'year', label: 'Year'),
];

/// A control that keeps its own choice, and the choices it reported.
class _Host extends StatefulWidget {
  const _Host({super.key, required this.chosen, this.still = false, this.rtl = false});
  final List<String> chosen;
  final bool still, rtl;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  String value = 'week';
  @override
  Widget build(BuildContext context) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: widget.still),
          child: Directionality(
            textDirection: widget.rtl ? TextDirection.rtl : TextDirection.ltr,
            child: Scaffold(
              body: GlassScope(
                surface: const Color(0xFFECECEE),
                child: Center(
                  child: GlassTabs<String>(
                    semanticLabel: 'Range',
                    size: GlassTabsSize.lg,
                    value: value,
                    onChanged: (v) {
                      widget.chosen.add(v);
                      setState(() => value = v);
                    },
                    options: _options,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// The flat highlight's opacity under [label]'s option (0: none there).
double _highlight(WidgetTester tester, String label) {
  final option = find.ancestor(of: find.text(label).first, matching: find.byType(Stack)).first;
  final hl = find.descendant(of: option, matching: find.byType(Opacity));
  if (hl.evaluate().isEmpty) return 0;
  return tester.widget<Opacity>(hl.first).opacity;
}

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('a tap chooses; the lens leaves the highlight, travels and settles into it again', (tester) async {
    final chosen = <String>[];
    await tester.pumpWidget(_Host(chosen: chosen));
    await tester.pump();
    expect(_highlight(tester, 'Week'), 1);
    await tester.tap(find.text('Year'));
    await tester.pump();
    expect(chosen, ['year']);
    // On its way: neither option shows the flat highlight; the lens is the selection.
    await _run(tester, 100);
    expect(_highlight(tester, 'Week'), 0);
    expect(_highlight(tester, 'Year'), 0);
    // Landed, and its light gone: the flat highlight is back, under the new choice.
    await _run(tester, 2500);
    expect(_highlight(tester, 'Year'), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('under reduced motion the highlight simply jumps', (tester) async {
    final chosen = <String>[];
    await tester.pumpWidget(_Host(chosen: chosen, still: true));
    await tester.pump();
    await tester.tap(find.text('Month'));
    await tester.pump();
    expect(_highlight(tester, 'Month'), 1);
    expect(_highlight(tester, 'Week'), 0);
  });

  testWidgets('held on another option, glass appears there; let go, it is chosen', (tester) async {
    final chosen = <String>[];
    await tester.pumpWidget(_Host(chosen: chosen));
    await tester.pump();
    final g = await tester.startGesture(tester.getCenter(find.text('Month')));
    await _run(tester, 300);
    // The highlight fades while the glass is apart from it; nothing is chosen yet.
    expect(_highlight(tester, 'Week'), lessThan(0.05));
    expect(chosen, isEmpty);
    await g.up();
    await tester.pump();
    expect(chosen, ['month']);
    await _run(tester, 2500);
    expect(_highlight(tester, 'Month'), 1);
  });

  testWidgets('a held press that is cancelled chooses nothing, and the highlight returns', (tester) async {
    final chosen = <String>[];
    await tester.pumpWidget(_Host(chosen: chosen));
    await tester.pump();
    final g = await tester.startGesture(tester.getCenter(find.text('Day')));
    await _run(tester, 300);
    await g.cancel();
    await _run(tester, 1500);
    expect(chosen, isEmpty);
    expect(_highlight(tester, 'Week'), 1);
  });

  testWidgets('dragged and let go, the option nearest the glass is chosen', (tester) async {
    final chosen = <String>[];
    await tester.pumpWidget(_Host(chosen: chosen));
    await tester.pump();
    final from = tester.getCenter(find.text('Week'));
    final to = tester.getCenter(find.text('Month'));
    final g = await tester.startGesture(from);
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(Offset.lerp(from, to, i / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pump();
    expect(chosen, ['month']);
    await _run(tester, 2500);
  });

  testWidgets('arrow keys move the choice, round the ends, the other way right to left', (tester) async {
    final chosen = <String>[];
    await tester.pumpWidget(_Host(chosen: chosen));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
    }
    expect(chosen, ['month', 'year', 'day']);
    // By key the lens is there at once: the highlight is already under the choice.
    expect(_highlight(tester, 'Day'), 1);

    final rtl = <String>[];
    await tester.pumpWidget(_Host(key: UniqueKey(), chosen: rtl, rtl: true));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(rtl, ['day']);
  });

  testWidgets('a screen reader hears a group of options, the chosen one checked', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_Host(chosen: []));
    await tester.pump();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Week')),
      matchesSemantics(label: 'Week', isButton: true, hasCheckedState: true, isChecked: true, isInMutuallyExclusiveGroup: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Day')),
      matchesSemantics(label: 'Day', isButton: true, hasCheckedState: true, isInMutuallyExclusiveGroup: true, hasTapAction: true),
    );
    semantics.dispose();
  });
}
