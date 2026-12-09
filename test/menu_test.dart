import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

class _Options extends StatefulWidget {
  const _Options({required this.seen, this.focusNode});
  final List<String> seen;
  final FocusNode? focusNode;
  @override
  State<_Options> createState() => _OptionsState();
}

class _OptionsState extends State<_Options> {
  bool sidebar = true;
  String sort = 'name';
  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: GlassScope(
            surface: const Color(0xFFECECEE),
            child: Stack(
              children: [
                Positioned(
                  left: 200,
                  top: 100,
                  child: GlassMenu(
                    label: 'View',
                    focusNode: widget.focusNode,
                    items: [
                      GlassMenuGroup(children: [
                        const GlassMenuLabel('Show'),
                        GlassMenuCheckboxItem(label: const Text('Sidebar'), checked: sidebar, onChanged: (v) => setState(() => sidebar = v)),
                      ]),
                      const GlassMenuSeparator(),
                      GlassMenuRadioGroup<String>(
                        value: sort,
                        onChanged: (v) => setState(() => sort = v),
                        children: const [
                          GlassMenuRadioItem(value: 'name', label: Text('Name')),
                          GlassMenuRadioItem(value: 'size', label: Text('Size')),
                        ],
                      ),
                      GlassMenuSub(
                        label: const Text('Move to'),
                        items: [
                          GlassMenuItem(label: const Text('Archive'), onSelected: () => widget.seen.add('archive')),
                          GlassMenuItem(label: const Text('Favourites'), onSelected: () => widget.seen.add('favourites')),
                        ],
                      ),
                      GlassMenuItem(label: const Text('Refresh'), trailing: const GlassMenuShortcut('⌘R'), onSelected: () => widget.seen.add('refresh')),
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

String? _focused() {
  final c = FocusManager.instance.primaryFocus?.context;
  final item = c?.findAncestorWidgetOfExactType<GlassDropdownMenuItem>();
  final sub = c?.findAncestorWidgetOfExactType<GlassMenuSub>();
  final label = item?.label ?? sub?.label;
  return label is Text ? label.data : null;
}

void main() {
  setUp(() => GlassLayer.debugAssumeDrawn = true);
  tearDown(() => GlassLayer.debugAssumeDrawn = false);

  testWidgets('it grows 8 px below its control, lined up with its start, at least 176 wide', (tester) async {
    await tester.pumpWidget(_Options(seen: []));
    final t = _trigger(tester);
    await tester.tapAt(t.center);
    await tester.pumpAndSettle();
    final s = _motion(tester).surface!;
    expect(s.top - t.bottom, moreOrLessEquals(8, epsilon: 0.5));
    expect(s.left, moreOrLessEquals(t.left, epsilon: 0.5));
    expect(s.width, greaterThanOrEqualTo(176));
    // Measured to its widest row, each label counted once.
    expect(s.width, lessThan(260));
  });

  testWidgets('a checkbox item flips and a radio item chooses, and the menu stays open', (tester) async {
    await tester.pumpWidget(_Options(seen: []));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.text('Sidebar')).flagsCollection.isChecked, isNotNull);
    await tester.tap(find.text('Sidebar'));
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isTrue);
    final cb = tester.widget<GlassMenuCheckboxItem>(find.byType(GlassMenuCheckboxItem));
    expect(cb.checked, isFalse);
    await tester.tap(find.text('Size'));
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isTrue);
    final group = tester.widget<GlassMenuRadioGroup<String>>(find.byType(GlassMenuRadioGroup<String>));
    expect(group.value, 'size');
  });

  testWidgets('an action shuts it; the label of a group is not an item', (tester) async {
    final seen = <String>[];
    await tester.pumpWidget(_Options(seen: seen));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(seen, ['refresh']);
    expect(_motion(tester).showing, isFalse);
  });

  testWidgets('a submenu opens beside it on a press, and a choice in it shuts the whole menu', (tester) async {
    final seen = <String>[];
    await tester.pumpWidget(_Options(seen: seen));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    expect(find.text('Archive'), findsNothing);
    final row = tester.getRect(find.byType(GlassMenuSub));
    await tester.tap(find.text('Move to'));
    await tester.pumpAndSettle();
    final card = tester.getRect(find.byType(GlassCard));
    expect(card.left - row.right, moreOrLessEquals(14, epsilon: 0.5));
    expect(card.top - row.top, moreOrLessEquals(-6, epsilon: 0.5));
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(seen, ['favourites']);
    expect(_motion(tester).showing, isFalse);
    expect(find.text('Favourites'), findsNothing);
  });

  testWidgets('the menu shutting with its submenu open takes the submenu too, cleanly', (tester) async {
    await tester.pumpWidget(_Options(seen: []));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to'));
    await tester.pumpAndSettle();
    expect(find.text('Favourites'), findsOneWidget);
    // Away from both cards: the menu goes, and the submenu with it, outside the build.
    await tester.tapAt(const Offset(780, 580));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(find.text('Favourites'), findsNothing);
  });

  testWidgets('pointing at the submenu opens it; pointing at another item shuts it', (tester) async {
    await tester.pumpWidget(_Options(seen: []));
    await tester.tapAt(_trigger(tester).center);
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.text('Name')));
    await mouse.moveTo(tester.getCenter(find.text('Move to')));
    await tester.pumpAndSettle();
    expect(find.text('Archive'), findsOneWidget);
    await mouse.moveTo(tester.getCenter(find.text('Refresh')));
    await tester.pumpAndSettle();
    expect(find.text('Archive'), findsNothing);
    await mouse.removePointer();
  });

  testWidgets('from the keyboard: arrows walk the items, the arrow right goes into the submenu, left comes back', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_Options(seen: [], focusNode: focus));
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(_focused(), 'Sidebar');
    for (final want in ['Name', 'Size', 'Move to']) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_focused(), want);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(_focused(), 'Archive');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(_focused(), 'Move to');
    expect(find.text('Archive'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_motion(tester).showing, isFalse);
    expect(focus.hasPrimaryFocus, isTrue);
  });
}
