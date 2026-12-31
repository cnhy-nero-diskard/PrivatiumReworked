import 'dart:convert';

import 'package:flutter_quill/flutter_quill.dart' show Attribute;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/widgets/rich_text.dart';
import 'package:privatium/widgets/word_count.dart';

void main() {
  Future<RichTextController> pumpCount(
    WidgetTester tester, [
    EntryBody body = EntryBody.empty,
  ]) async {
    final controller = RichTextController(body);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WordCount(controller: controller)),
      ),
    );
    return controller;
  }

  testWidgets('follows what is typed', (tester) async {
    final controller = await pumpCount(tester);
    expect(find.text('0 words · 0 characters'), findsOneWidget);

    controller.replaceText(0, 0, 'I', null);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.text('1 word · 1 character · about 1 min to read'),
      findsOneWidget,
    );
    controller.replaceText(0, 1, '', null);

    controller.replaceText(0, 0, 'Swimming', null);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.text('1 word · 8 characters · about 1 min to read'),
      findsOneWidget,
    );
    controller.replaceText(8, 0, ' again ' * 200, null);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.text('201 words · 1408 characters · about 2 min to read'),
      findsOneWidget,
    );
    controller.replaceText(0, controller.document.length - 1, '', null);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('0 words · 0 characters'), findsOneWidget);
  });

  testWidgets('leaves out how it looks', (tester) async {
    final body = EntryBody(
      delta: jsonEncode([
        {'insert': 'By the '},
        {
          'insert': 'sea',
          'attributes': {'bold': true},
        },
        {
          'insert': '\n',
          'attributes': {'header': 2},
        },
        {'insert': 'We sw'},
        {
          'insert': 'am',
          'attributes': {'link': 'https://example.com/a/b'},
        },
        {
          'insert': '\n',
          'attributes': {'list': 'checked'},
        },
      ]),
      text: '',
    );
    final controller = await pumpCount(tester, body);
    final count = find.text('5 words · 17 characters · about 1 min to read');
    expect(count, findsOneWidget);

    final before = controller.body.delta;
    for (final style in <Attribute<Object?>>[
      Attribute.italic,
      Attribute.h3,
      Attribute.ul,
      Attribute.blockQuote,
    ]) {
      controller.formatText(0, 12, style);
      await tester.pump(const Duration(milliseconds: 400));
      expect(count, findsOneWidget, reason: style.key);
    }
    expect(controller.body.delta, isNot(before));
  });
}
