import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/widgets/private_text_field.dart';

void main() {
  /// The files in lib with one of [widgets].
  List<String> users(String widgets) {
    final used = RegExp(r'\b(' + widgets + r')\b\s*[(.<]');
    return [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            used.hasMatch(file.readAsStringSync()))
          file.path,
    ];
  }

  test('no other kind of text field is used', () {
    expect(
      users(
        'TextField|TextFormField|EditableText|CupertinoTextField|SearchBar|'
        'SearchAnchor|Autocomplete|DropdownMenu',
      ),
      ['lib/widgets/private_text_field.dart'],
    );
    expect(
      users(
        'QuillEditor|QuillRawEditor|QuillController|QuillSimpleToolbar|'
        r'QuillToolbar\w*',
      ),
      ['lib/widgets/rich_text.dart'],
    );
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

  testWidgets('for words, helps with writing but still does not learn', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PrivateTextField(
            controller: controller,
            label: 'Title',
            words: true,
            plain: true,
            onDone: () => done++,
          ),
        ),
      ),
    );

    await tester.showKeyboard(find.byType(PrivateTextField));
    final sent = tester.testTextInput.setClientArgs!;
    expect(sent['enableIMEPersonalizedLearning'], isFalse);
    expect(sent['enableSuggestions'], isTrue);
    expect(sent['autocorrect'], isTrue);
    expect(sent['textCapitalization'], 'TextCapitalization.sentences');
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).autofillHints,
      isNull,
    );

    // It stays one line of text, also when it needs more on the screen.
    tester.testTextInput.enterText('By the sea\r\n\nat last');
    expect(controller.text, 'By the sea at last');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(done, 1);
  });

  testWidgets('for a search, is no higher when its name does not fit', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final heights = <double>{};
    for (final width in [700.0, 300.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SizedBox(
                width: width,
                child: PrivateTextField.search(
                  controller: controller,
                  label: 'Search (Ctrl+F)',
                ),
              ),
            ),
          ),
        ),
      );
      heights.add(tester.getSize(find.byType(PrivateTextField)).height);
    }
    expect(heights, hasLength(1));
  });

  testWidgets('for a search, suggests words but corrects none of them', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PrivateTextField.search(
            controller: controller,
            label: 'Search',
            onDone: () => done++,
          ),
        ),
      ),
    );

    await tester.showKeyboard(find.byType(PrivateTextField));
    final sent = tester.testTextInput.setClientArgs!;
    expect(sent['enableIMEPersonalizedLearning'], isFalse);
    expect(sent['enableSuggestions'], isTrue);
    expect(sent['autocorrect'], isFalse);
    expect(sent['textCapitalization'], 'TextCapitalization.none');
    expect(sent['inputAction'], 'TextInputAction.search');
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).autofillHints,
      isNull,
    );

    tester.testTextInput.enterText('light\nhouse');
    expect(controller.text, 'light house');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    expect(done, 1);
  });
}
