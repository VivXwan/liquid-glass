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
              child: GlassSwitch(
                label: 'Notifications',
                description: 'Banners and sounds',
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

Rect _track(WidgetTester tester) => tester.getRect(find.descendant(of: find.byType(GlassSwitch), matching: find.byType(Listener)).first);

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('a tap toggles it, on the switch or on its label', (tester) async {
    final seen = <bool>[];
    await tester.pumpWidget(_Host(seen: seen));
    expect(_track(tester).width, closeTo(137 * 28 / 60, 0.01));
    expect(_track(tester).height, 28);
    await tester.tapAt(_track(tester).center);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(seen, [false, true]);
  });

  testWidgets('dragged past half way and let go, it goes there; a short drag back stays', (tester) async {
    final seen = <bool>[];
    await tester.pumpWidget(_Host(seen: seen));
    final t = _track(tester);
    var g = await tester.startGesture(Offset(t.right - 14, t.center.dy));
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(const Offset(-3, 0));
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await g.up();
    await tester.pumpAndSettle();
    expect(seen, [false]);
    g = await tester.startGesture(Offset(t.left + 14, t.center.dy));
    await g.moveBy(const Offset(4, 0));
    await tester.pump(const Duration(milliseconds: 300));
    await g.up();
    await tester.pumpAndSettle();
    // Still off: nothing to report.
    expect(seen, [false]);
  });

  testWidgets('Space toggles it; disabled, it is faded and nothing toggles it', (tester) async {
    final seen = <bool>[];
    await tester.pumpWidget(_Host(seen: seen));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(seen, [false]);

    final none = <bool>[];
    await tester.pumpWidget(_Host(key: UniqueKey(), seen: none, enabled: false));
    await tester.tapAt(_track(tester).center);
    await tester.pumpAndSettle();
    expect(none, isEmpty);
    expect(tester.widget<Opacity>(find.descendant(of: find.byType(GlassSwitch), matching: find.byType(Opacity)).first).opacity, 0.4);
  });

  testWidgets('a screen reader hears a toggle named by its label', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_Host(seen: []));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Notifications')),
      matchesSemantics(label: 'Notifications', hint: 'Banners and sounds', hasToggledState: true, isToggled: true, hasEnabledState: true, isEnabled: true, hasTapAction: true, isFocusable: true, hasFocusAction: true),
    );
    semantics.dispose();
  });

  testWidgets('a label longer than its row wraps instead of overflowing', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 160,
            child: GlassSwitch(label: 'Start the recitation again at the end', description: 'Each time the chapter ends', value: false, onChanged: (_) {}),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(GlassSwitch)).width, lessThanOrEqualTo(160));
    expect(tester.getSize(find.text('Start the recitation again at the end')).height, greaterThan(30));
  });
}
