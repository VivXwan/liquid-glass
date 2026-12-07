import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

Widget _app(Widget child) => MaterialApp(
      home: Scaffold(
        body: GlassScope(
          surface: const Color(0xFFECECEE),
          child: Stack(children: [Positioned(left: 200, top: 150, child: child)]),
        ),
      ),
    );

GlassDropdownMenu _menu(List<String> seen, {GlassPopupOver? over}) => GlassDropdownMenu(
      label: over == null ? 'Actions' : 'Options',
      over: over,
      height: 48,
      paddingX: 24,
      fontSize: 15,
      trailingIcon: const GlassChevron(),
      items: [
        GlassDropdownMenuItem(icon: const Icon(Icons.edit), label: const Text('Rename'), onSelected: () => seen.add('rename')),
        GlassDropdownMenuItem(icon: const Icon(Icons.copy), label: const Text('Duplicate'), onSelected: () => seen.add('duplicate')),
        GlassDropdownMenuItem(label: const Text('Share'), enabled: false, onSelected: () => seen.add('share')),
        const GlassDropdownMenuSeparator(),
        GlassDropdownMenuItem(icon: const Icon(Icons.delete), label: const Text('Delete'), destructive: true, onSelected: () => seen.add('delete')),
      ],
    );

typedef _Motion = ({double open, double bridge, bool joined, bool parted, double out, bool showing, Rect? surface});
_Motion _motion(WidgetTester tester) => GlassPopup.debugMotionOf(tester.element(find.byType(GlassPopup)));
Rect _trigger(WidgetTester tester) => tester.getRect(find.byType(GlassPopup));

/// The label of the item that holds the focus, if one does.
String? _focusedItem() {
  final item = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<GlassDropdownMenuItem>();
  final label = item?.label;
  return label is Text ? label.data : null;
}

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('without over the list swells out 12 px below the control, at least 176 wide, centred on it', (tester) async {
    await tester.pumpWidget(_app(_menu([])));
    final t = _trigger(tester);
    await tester.tapAt(t.center);
    await tester.pumpAndSettle();
    final s = _motion(tester).surface!;
    expect(s.top - t.bottom, moreOrLessEquals(12, epsilon: 0.5));
    expect(s.width, greaterThanOrEqualTo(176));
    expect(s.center.dx, moreOrLessEquals(t.center.dx, epsilon: 0.5));
    expect(_motion(tester).parted, isTrue);
  });

  testWidgets('with over: center the control unfolds into the menu around it', (tester) async {
    await tester.pumpWidget(_app(_menu([], over: GlassPopupOver.center)));
    final t = _trigger(tester);
    await tester.tapAt(t.center);
    await tester.pumpAndSettle();
    final s = _motion(tester).surface!;
    expect(s.center.dx, moreOrLessEquals(t.center.dx, epsilon: 0.5));
    expect(s.center.dy, moreOrLessEquals(t.center.dy, epsilon: 0.5));
    expect(s.contains(t.topLeft) && s.contains(t.bottomRight - const Offset(1, 1)), isTrue);
  });

  testWidgets('an item runs its action and shuts the menu; a disabled one does nothing', (tester) async {
    final seen = <String>[];
    await tester.pumpWidget(_app(_menu(seen)));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(seen, isEmpty);
    expect(_motion(tester).showing, isTrue);
    await tester.tap(find.text('Duplicate'));
    await tester.pumpAndSettle();
    expect(seen, ['duplicate']);
    expect(_motion(tester).showing, isFalse);
  });

  testWidgets('opened by a pointer no item lights until the pointer moves onto one', (tester) async {
    await tester.pumpWidget(_app(_menu([], over: GlassPopupOver.center)));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: _trigger(tester).center);
    await mouse.down(_trigger(tester).center);
    await mouse.up();
    await tester.pumpAndSettle();
    // The list opened under a pointer that has not moved: nothing is lit.
    expect(_focusedItem(), isNull);
    await mouse.moveTo(tester.getCenter(find.text('Rename')));
    await tester.pump();
    expect(_focusedItem(), 'Rename');
    await mouse.removePointer();
  });

  testWidgets('from the keyboard it opens on the first item; arrows skip the disabled one; Escape gives the focus back', (tester) async {
    final seen = <String>[];
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_app(GlassDropdownMenu(
      focusNode: focus,
      label: 'Actions',
      items: _menu(seen).items,
    )));
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(_motion(tester).showing, isTrue);
    expect(_focusedItem(), 'Rename');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_focusedItem(), 'Duplicate');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_focusedItem(), 'Delete');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isFalse);
    expect(focus.hasPrimaryFocus, isTrue);
    expect(seen, isEmpty);
  });

  testWidgets('a destructive item is red; in a group the control is a 52 × 40 pill of the group', (tester) async {
    await tester.pumpWidget(_app(GlassButtonGroup(
      children: [
        GlassButtonGroup(children: [GlassButtonGroupItem(onPressed: () {}, child: const Icon(Icons.archive))]),
        GlassDropdownMenu(
          inGroup: true,
          over: GlassPopupOver.center,
          semanticLabel: 'More',
          icon: const Icon(Icons.more_horiz),
          items: _menu([]).items,
        ),
      ],
    )));
    expect(_trigger(tester).size, const Size(52, 40));
    expect(find.bySemanticsLabel('More'), findsOneWidget);
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    final red = tester.widget<RichText>(find.descendant(of: find.text('Delete'), matching: find.byType(RichText))).text.style?.color;
    expect(red, const Color(0xFFDC2626));
  });
}
