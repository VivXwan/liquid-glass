import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_ui_example/gallery.dart';
import 'package:liquid_glass_ui_example/main.dart';

void main() {
  testWidgets('the demo builds', (tester) async {
    await tester.pumpWidget(const DemoApp());
    expect(find.byType(GalleryPage), findsOneWidget);
  });
}
