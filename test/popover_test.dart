import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

class _Remind extends StatefulWidget {
  const _Remind({required this.seen, this.over = GlassPopupOver.center, this.focusNode});
  final List<String> seen;
  final GlassPopupOver over;
  final FocusNode? focusNode;
  @override
  State<_Remind> createState() => _RemindState();
}

class _RemindState extends State<_Remind> {
  String label = 'Remind me';
  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: GlassScope(
            surface: const Color(0xFFECECEE),
            child: Stack(
              children: [
                Positioned(
                  left: 300,
                  top: 260,
                  child: GlassPopover(
                    label: label,
                    over: widget.over,
                    focusNode: widget.focusNode,
                    icon: const Icon(Icons.alarm),
                    children: [
                      const GlassPopoverTitle('Remind me'),
                      const GlassPopoverDescription('We will send one notification, then leave you alone.'),
                      for (final t in ['In an hour', 'Tonight at 8'])
                        GlassPopoverClose(
                          onPressed: () {
                            widget.seen.add(t);
                            setState(() => label = t);
                          },
                          child: Text(t),
                        ),
                      const GlassPopoverClose(variant: GlassPopoverCloseVariant.solid, child: Text('Done')),
                    ],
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

  testWidgets('the button unfolds into a 288 px popover centred on it, its parts 12 px apart', (tester) async {
    await tester.pumpWidget(_Remind(seen: []));
    final t = _trigger(tester);
    expect(t.height, 48);
    await tester.tapAt(t.center);
    await tester.pumpAndSettle();
    final s = _motion(tester).surface!;
    expect(s.width, 288);
    expect(s.center.dx, moreOrLessEquals(t.center.dx, epsilon: 0.5));
    expect(s.center.dy, moreOrLessEquals(t.center.dy, epsilon: 0.5));
    // 16 px in; the description 4 px under the title; the first close 12 px under it.
    final title = tester.getRect(find.text('Remind me').last);
    expect(title.left - s.left, 16 + 4);
    final desc = tester.getRect(find.byType(GlassPopoverDescription));
    expect(desc.top - title.bottom, moreOrLessEquals(4, epsilon: 0.5));
    final first = tester.getRect(find.widgetWithText(GlassPopoverClose, 'In an hour'));
    expect(first.top - desc.bottom, moreOrLessEquals(12, epsilon: 0.5));
    expect(first.height, 40);
  });

  testWidgets('with over: edge it grows away from the button, down from its top edge', (tester) async {
    await tester.pumpWidget(_Remind(seen: [], over: GlassPopupOver.edge));
    final t = _trigger(tester);
    await tester.tapAt(t.center);
    await tester.pumpAndSettle();
    final s = _motion(tester).surface!;
    expect(s.top, moreOrLessEquals(t.top, epsilon: 0.5));
    expect(s.bottom, greaterThan(t.bottom + 100));
  });

  testWidgets('a close runs its action, shuts the popover, and the label changes', (tester) async {
    final seen = <String>[];
    await tester.pumpWidget(_Remind(seen: seen));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tonight at 8'));
    await tester.pumpAndSettle();
    expect(seen, ['Tonight at 8']);
    expect(_motion(tester).showing, isFalse);
    expect(find.text('Tonight at 8'), findsOneWidget);
  });

  testWidgets('a pointer opens it on the surface: no close lights until the pointer moves onto one', (tester) async {
    await tester.pumpWidget(_Remind(seen: []));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: _trigger(tester).center);
    await mouse.down(_trigger(tester).center);
    await mouse.up();
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<GlassPopoverClose>(), isNull);
    final quiet = tester.widget<AnimatedContainer>(find.descendant(of: find.widgetWithText(GlassPopoverClose, 'In an hour'), matching: find.byType(AnimatedContainer)));
    final before = (quiet.decoration as ShapeDecoration).color!.a;
    await mouse.moveTo(tester.getCenter(find.text('In an hour')) + const Offset(1, 0));
    await tester.pumpAndSettle();
    final lit = tester.widget<AnimatedContainer>(find.descendant(of: find.widgetWithText(GlassPopoverClose, 'In an hour'), matching: find.byType(AnimatedContainer)));
    expect((lit.decoration as ShapeDecoration).color!.a, greaterThan(before));
    await mouse.removePointer();
  });

  testWidgets('from the keyboard: the first close takes the focus, Tab moves on, Escape shuts and gives it back', (tester) async {
    final seen = <String>[];
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_Remind(seen: seen, focusNode: focus));
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    String? focused() {
      final c = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<GlassPopoverClose>()?.child;
      return c is Text ? c.data : null;
    }

    expect(focused(), 'In an hour');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focused(), 'Tonight at 8');
    expect(_motion(tester).showing, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isFalse);
    expect(focus.hasPrimaryFocus, isTrue);
    expect(seen, isEmpty);
    // Enter on a close picks it.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(seen, ['In an hour']);
    expect(_motion(tester).showing, isFalse);
  });

  testWidgets('a solid close is dark on light glass; the title is a heading', (tester) async {
    await tester.pumpWidget(_Remind(seen: []));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    final solid = tester.widget<AnimatedContainer>(find.descendant(of: find.widgetWithText(GlassPopoverClose, 'Done'), matching: find.byType(AnimatedContainer)));
    expect((solid.decoration as ShapeDecoration).color, const Color(0xFF171717));
    expect(find.bySemanticsLabel('Remind me'), findsWidgets);
  });
}
