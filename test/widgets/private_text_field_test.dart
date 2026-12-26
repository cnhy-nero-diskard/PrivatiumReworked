import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/widgets/private_text_field.dart';

void main() {
  test('no other kind of text field is used', () {
    final other = RegExp(
      r'\b(TextField|TextFormField|EditableText|CupertinoTextField|SearchBar|'
      r'SearchAnchor|Autocomplete)\b\s*[(.<]',
    );
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            file.path != 'lib/widgets/private_text_field.dart' &&
            other.hasMatch(file.readAsStringSync()))
          file.path,
    ];

    expect(offenders, isEmpty);
  });

  testWidgets('tells the keyboard not to learn, suggest or autofill', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PasswordField(controller: controller, label: 'Password'),
        ),
      ),
    );

    for (final hidden in [true, false]) {
      await tester.showKeyboard(find.byType(PasswordField));
      final sent = tester.testTextInput.setClientArgs!;
      expect(sent['enableIMEPersonalizedLearning'], isFalse);
      expect(sent['enableSuggestions'], isFalse);
      expect(sent['autocorrect'], isFalse);
      expect(sent['obscureText'], hidden);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).autofillHints,
        isNull,
      );

      if (hidden) {
        await tester.tap(find.byTooltip('Show password'));
        await tester.pump();
      }
    }
  });
}
