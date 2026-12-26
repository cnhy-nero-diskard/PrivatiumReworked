import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/app.dart';

void main() {
  testWidgets('starts under the name Privatium', (tester) async {
    await tester.pumpWidget(const PrivatiumApp());

    expect(find.text('Privatium'), findsOneWidget);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
      'Privatium',
    );
  });

  for (final brightness in Brightness.values) {
    testWidgets('follows the system ${brightness.name} theme', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(const PrivatiumApp());

      final context = tester.element(find.text('Privatium'));
      expect(Theme.of(context).brightness, brightness);
    });
  }
}
