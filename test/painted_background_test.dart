import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';
import 'package:liquid_glass_ui/src/glass_painted.dart' show glassPictureOf;

void main() {
  testWidgets('glass under a GlassPaintedBackground is painted from its picture, but not in a GlassLive', (tester) async {
    GlassBackgroundPicture? page, live, outside;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            Expanded(
              child: GlassPaintedBackground(
                background: const ColoredBox(color: Color(0xFF3366FF)),
                child: Column(
                  children: [
                    Builder(builder: (context) => SizedBox(height: 10, child: Text('${page = glassPictureOf(context)}'))),
                    GlassLive(child: Builder(builder: (context) => SizedBox(height: 10, child: Text('${live = glassPictureOf(context)}')))),
                  ],
                ),
              ),
            ),
            Builder(builder: (context) => SizedBox(height: 10, child: Text('${outside = glassPictureOf(context)}'))),
          ],
        ),
      ),
    );
    expect(page, isNotNull);
    expect(live, isNull);
    expect(outside, isNull);

    // The picture is taken after the frame the background was painted in, at the screen's size.
    await tester.pump();
    final image = page!.image;
    expect(image, isNotNull);
    expect(image!.width, greaterThan(0));
    expect(page!.origin, Offset.zero);
  });

  testWidgets('switched off, the page glass runs over the screen', (tester) async {
    GlassBackgroundPicture? page;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: GlassPaintedBackground(
          enabled: false,
          background: const SizedBox.expand(),
          child: Builder(builder: (context) => Text('${page = glassPictureOf(context)}')),
        ),
      ),
    );
    expect(page, isNull);
  });
}
