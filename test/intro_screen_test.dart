import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ms10/ui/intro/intro_screen.dart';

void main() {
  testWidgets('intro screen shows skip and enter button in test env', (WidgetTester tester) async {
    var done = false;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      home: IntroScreen(onDone: () => done = true),
    ));
    // Bare test harness has no localization delegates, so it gets the English fallback.
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Tap to enter'), findsOneWidget);
    await tester.tap(find.text('Tap to enter'));
    expect(done, isTrue);
  });
}
