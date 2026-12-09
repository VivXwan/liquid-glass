import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

Widget _app(GlassToasts toasts, {bool still = false, GlassToastSide side = GlassToastSide.top, String? title = 'Notifications', int maxVisible = 3}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(800, 600), disableAnimations: still),
        child: GlassToaster(
          toasts: toasts,
          title: title,
          side: side,
          maxVisible: maxVisible,
          child: const SizedBox.expand(child: ColoredBox(color: Color(0xFFECECEE))),
        ),
      ),
    );

/// Frame by frame, as the screen would: the toasts' own clock steps at most 64 ms a frame.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The toast card a title stands in: the GlassCard above its text.
Rect _card(WidgetTester tester, String title) => tester.getRect(find.ancestor(of: find.text(title), matching: find.byType(GlassCard)).first);

void main() {
  test('the queue: newest first, an id to change one in place, a reason for each going', () {
    final q = GlassToasts();
    final a = q.show('One');
    final b = q.success('Two', description: 'second');
    expect(q.items.map((t) => t.id), [b, a]);
    expect(q.items.first.type, GlassToastType.success);
    expect(q.show('Two again', id: b), b);
    expect(q.items.first.title, 'Two again');
    expect(q.versionOf(b), 1);
    q.dismiss(a);
    expect(q.reasonOf(a), 'dismiss');
    expect(q.items.map((t) => t.id), [b]);
    // A loading toast waits as long as it takes; the rest go after five seconds.
    final l = q.loading('Busy');
    expect(q.durationOf(q.items.first), greaterThan(const Duration(days: 1)));
    q.update(l, type: GlassToastType.success);
    expect(q.durationOf(q.items.first), const Duration(seconds: 5));
    q.dismiss();
    expect(q.items, isEmpty);
    q.dispose();
  });

  testWidgets('a toast sent before the toaster is built shows once it is', (tester) async {
    final q = GlassToasts();
    q.show('Sent early');
    await tester.pumpWidget(_app(q));
    expect(tester.takeException(), isNull);
    await _run(tester, 1500);
    expect(find.text('Sent early'), findsOneWidget);
    await _run(tester, 6000);
    q.dispose();
  });

  testWidgets('a toast shows at the top end, 16 in, 360 wide, and goes after five seconds', (tester) async {
    final q = GlassToasts();
    await tester.pumpWidget(_app(q));
    final id = q.show('Event created', description: 'Friday, June 12 at 10:00', action: const GlassToastButton(label: 'Undo'));
    await tester.pump();
    await _run(tester, 1500);
    final card = _card(tester, 'Event created');
    expect(card.width, 360);
    expect(card.right, 800 - 16);
    expect(card.top, 16);
    await _run(tester, 4000);
    expect(q.items, isEmpty);
    expect(q.reasonOf(id), 'timeout');
    await _run(tester, 1000);
    expect(find.text('Event created'), findsNothing);
    q.dispose();
  });

  testWidgets('three in a pile, 10 apart and smaller each; a press opens a list under the header', (tester) async {
    final q = GlassToasts(duration: const Duration(minutes: 1));
    await tester.pumpWidget(_app(q));
    for (final t in ['First', 'Second', 'Third', 'Fourth']) {
      q.show(t, description: 'about $t');
      await _run(tester, 50);
    }
    await _run(tester, 2000);
    // Only three show; the oldest waits for room.
    expect(find.text('First'), findsNothing);
    final front = _card(tester, 'Fourth'), next = _card(tester, 'Third'), last = _card(tester, 'Second');
    expect(front.top, 16);
    expect(next.bottom - front.bottom, closeTo(10, 0.5));
    expect(next.width, closeTo(360 * 0.95, 0.5));
    expect(last.bottom - front.bottom, closeTo(20, 0.5));
    expect(last.width, closeTo(360 * 0.9, 0.5));

    await tester.tapAt(front.center);
    await tester.pump();
    await _run(tester, 1000);
    final open = [_card(tester, 'Fourth'), _card(tester, 'Third'), _card(tester, 'Second')];
    expect(open[0].top, 16 + 54);
    expect(open[1].top - open[0].bottom, closeTo(10, 0.5));
    expect(open[2].top - open[1].bottom, closeTo(10, 0.5));
    for (final r in open) {
      expect(r.width, 360);
    }
    // The header: the title, Show less and Clear, centred in its 44.
    expect(tester.getCenter(find.text('Notifications')).dy, closeTo(16 + 22, 1));
    expect(tester.getCenter(find.text('Show less')).dy, closeTo(16 + 22, 1));
    await tester.tap(find.text('Show less'));
    await tester.pump();
    await _run(tester, 1000);
    expect(_card(tester, 'Fourth').top, 16);
    expect(_card(tester, 'Third').width, closeTo(360 * 0.95, 0.5));

    // Clear empties the queue.
    await tester.tapAt(_card(tester, 'Fourth').center);
    await tester.pump();
    await _run(tester, 1000);
    await tester.tap(find.bySemanticsLabel('Clear'));
    await tester.pump();
    expect(q.items, isEmpty);
    await _run(tester, 1000);
    expect(find.byType(GlassCard), findsNothing);
    q.dispose();
  });

  testWidgets('the action runs and closes its toast; the corner close closes it', (tester) async {
    final q = GlassToasts(duration: const Duration(minutes: 1));
    var undone = 0;
    await tester.pumpWidget(_app(q));
    final a = q.show('Message sent', action: GlassToastButton(label: 'Undo', onAction: () => undone++));
    await tester.pump();
    await _run(tester, 1000);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(undone, 1);
    expect(q.reasonOf(a), 'action');
    await _run(tester, 1000);

    final b = q.show('Hollis joined the board');
    await tester.pump();
    await _run(tester, 1000);
    // No mouse on a phone: the corner close is there without a hover.
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pump();
    expect(q.reasonOf(b), 'close');
    await _run(tester, 1000);
    q.dispose();
  });

  testWidgets('a swipe up past 40 sends the toast away; a short one springs back', (tester) async {
    final q = GlassToasts(duration: const Duration(minutes: 1));
    await tester.pumpWidget(_app(q));
    final id = q.show('Swipe me', description: 'up and away');
    await tester.pump();
    await _run(tester, 1000);
    final at = _card(tester, 'Swipe me').center;

    final short = await tester.startGesture(at);
    for (var i = 0; i < 4; i++) {
      await short.moveBy(const Offset(0, -5), timeStamp: Duration(milliseconds: 100 * (i + 1)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await short.up();
    await _run(tester, 1000);
    expect(q.items, hasLength(1));
    expect(_card(tester, 'Swipe me').top, 16);

    final long = await tester.startGesture(at);
    for (var i = 0; i < 10; i++) {
      await long.moveBy(const Offset(0, -30), timeStamp: Duration(milliseconds: 16 * (i + 1)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await long.up();
    await tester.pump();
    expect(q.items, isEmpty);
    expect(q.reasonOf(id), 'swipe');
    await _run(tester, 1000);
    q.dispose();
  });

  testWidgets('a promise loads, then turns into its answer in place', (tester) async {
    final q = GlassToasts();
    await tester.pumpWidget(_app(q, side: GlassToastSide.bottom, title: null));
    q.promise(
      Future.delayed(const Duration(seconds: 2), () => 12),
      loading: const GlassToastMessage('Uploading photos…'),
      success: (n) => GlassToastMessage('Photos uploaded', description: '$n photos added'),
      error: (_) => const GlassToastMessage('Upload failed'),
    );
    await tester.pump();
    await _run(tester, 1000);
    expect(find.text('Uploading photos…'), findsOneWidget);
    // At the bottom end now.
    expect(_card(tester, 'Uploading photos…').bottom, 600 - 16);
    final id = q.items.single.id;
    await _run(tester, 2000);
    expect(q.items.single.id, id);
    expect(q.items.single.type, GlassToastType.success);
    expect(find.text('12 photos added'), findsOneWidget);
    // Its time starts over from the answer: five seconds.
    await _run(tester, 3000);
    expect(q.items, hasLength(1));
    await _run(tester, 2500);
    expect(q.items, isEmpty);
    await _run(tester, 1000);
    q.dispose();
  });

  testWidgets('under reduced motion a toast is simply there, and simply gone', (tester) async {
    final q = GlassToasts(duration: const Duration(minutes: 1));
    await tester.pumpWidget(_app(q, still: true));
    final id = q.show('Still');
    await tester.pump();
    await _run(tester, 20);
    expect(_card(tester, 'Still').top, 16);
    final fade = tester.widget<Opacity>(find.ancestor(of: find.text('Still'), matching: find.byType(Opacity)).last);
    expect(fade.opacity, 1);
    q.dismiss(id);
    await tester.pump();
    await _run(tester, 20);
    expect(find.text('Still'), findsNothing);
    q.dispose();
  });
}
