import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

class _Host extends StatefulWidget {
  const _Host({super.key, required this.seen, this.enabled = true});
  final List<bool> seen;
  final bool enabled;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool on = true;
  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: GlassScope(
            surface: const Color(0xFFECECEE),
            child: Center(
              child: GlassCheckbox(
                label: 'Remember this device',
                description: 'For 30 days',
                value: on,
                onChanged: widget.enabled
                    ? (v) {
                        widget.seen.add(v);
                        setState(() => on = v);
                      }
                    : null,
              ),
            ),
          ),
        ),
      );
}

Rect _box(WidgetTester tester) => tester.getRect(find.byType(GlassCap));

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('a tap toggles it, on the box or on its label; a press dragged off does not', (tester) async {
    final seen = <bool>[];
    await tester.pumpWidget(_Host(seen: seen));
    expect(_box(tester).size, const Size(22, 22));
    await tester.tapAt(_box(tester).center);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remember this device'));
    await tester.pumpAndSettle();
    expect(seen, [false, true]);
    final g = await tester.startGesture(_box(tester).center);
    await tester.pump(const Duration(milliseconds: 200));
    await g.moveTo(_box(tester).center + const Offset(0, 80));
    await g.up();
    await tester.pumpAndSettle();
    expect(seen, [false, true]);
  });

  testWidgets('pressed, the cap swells and lights; let go, it settles', (tester) async {
    await tester.pumpWidget(_Host(seen: []));
    GlassCap cap() => tester.widget<GlassCap>(find.byType(GlassCap));
    final g = await tester.startGesture(_box(tester).center + const Offset(4, 0));
    await tester.pump();
    expect(cap().pressed, isTrue);
    expect(cap().light, const Offset(4, 0));
    await g.up();
    await tester.pumpAndSettle();
    expect(cap().pressed, isFalse);
    expect(cap().light, isNull);
  });

  testWidgets('Space toggles it, Enter does not; disabled, it is faded and nothing toggles it', (tester) async {
    final seen = <bool>[];
    await tester.pumpWidget(_Host(seen: seen));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(seen, [false]);

    final none = <bool>[];
    await tester.pumpWidget(_Host(key: UniqueKey(), seen: none, enabled: false));
    await tester.tapAt(_box(tester).center);
    await tester.pumpAndSettle();
    expect(none, isEmpty);
    expect(tester.widget<Opacity>(find.descendant(of: find.byType(GlassCheckbox), matching: find.byType(Opacity)).first).opacity, 0.4);
  });

  testWidgets('a screen reader hears a checkbox named by its label', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_Host(seen: []));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Remember this device')),
      matchesSemantics(label: 'Remember this device', hint: 'For 30 days', hasCheckedState: true, isChecked: true, hasEnabledState: true, isEnabled: true, hasTapAction: true, isFocusable: true, hasFocusAction: true),
    );
    semantics.dispose();
  });
}
