// Quill's ClipboardService is the only way to have something to paste in a test.
// ignore_for_file: experimental_member_use

import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show ChangeSource, FlutterQuillLocalizations, QuillEditor;
import 'package:flutter_quill/internal.dart'
    show ClipboardService, ClipboardServiceProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/widgets/rich_text.dart';

import '../support/rich_text.dart';

void main() {
  EntryBody rich(List<Map<String, Object?>> parts) =>
      EntryBody(delta: jsonEncode(parts), text: '');

  List<Object?> partsOf(RichTextController controller) =>
      jsonDecode(controller.body.delta) as List<Object?>;

  /// An editor for [body] with its toolbar, on a page of its own.
  Future<RichTextController> pumpEditor(
    WidgetTester tester, [
    EntryBody body = EntryBody.empty,
  ]) async {
    tester.view
      ..physicalSize = const Size(900, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = RichTextController(body);
    final focus = FocusNode();
    final scroll = ScrollController();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [FlutterQuillLocalizations.delegate],
        // ignore: deprecated_member_use
        builder: (_, page) => MaterialUiCompatibilityBridge(child: page!),
        home: Scaffold(
          body: Column(
            children: [
              RichTextToolbar(controller: controller),
              Expanded(
                child: SingleChildScrollView(
                  controller: scroll,
                  child: RichTextEditor(
                    controller: controller,
                    focusNode: focus,
                    scrollController: scroll,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return controller;
  }

  group('the text of an entry', () {
    test('comes back as it was', () {
      expect(RichTextController(EntryBody.empty).body, EntryBody.empty);
      expect(RichTextController(EntryBody.empty).body.text, '');

      final body = rich([
        {
          'insert': 'By the sea',
          'attributes': {'bold': true},
        },
        {'insert': '\nWe swam.\n'},
      ]);
      final again = RichTextController(body).body;
      expect(jsonDecode(again.delta), jsonDecode(body.delta));
      expect(again.text, 'By the sea\nWe swam.');
    });

    test('is not shown if it is something else', () {
      for (final delta in [
        '',
        'secret words',
        '{}',
        '[]',
        '["secret words"]',
        '[{"insert":"secret words"}]',
        '[{"delete":3}]',
      ]) {
        expect(
          () => RichTextController(EntryBody(delta: delta, text: '')),
          throwsA(isA<JournalUnreadable>()),
          reason: delta,
        );
      }
    });
  });

  group('pasting', () {
    /// An editor in which Cmd+V has been pressed, with [clipboard] to paste.
    Future<RichTextController> pasted(
      WidgetTester tester,
      ClipboardService clipboard,
    ) async {
      ClipboardServiceProvider.setInstance(clipboard);
      addTearDown(ClipboardServiceProvider.setInstanceToDefault);
      final controller = await pumpEditor(tester);
      await tester.write('We ');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      return controller;
    }

    testWidgets('takes the words and their formatting', (tester) async {
      final controller = await pasted(
        tester,
        _Clipboard(
          html:
              '<p><b>swam</b> <span style="color: #ffffff; background-color: '
              '#000000; font-size: 40px">far</span>'
              '<img src="https://example.com/sea.jpg"></p>',
        ),
      );
      expect(controller.body.text, 'We swam far');
      expect(partsOf(controller), [
        {'insert': 'We '},
        {
          'insert': 'swam',
          'attributes': {'bold': true},
        },
        {'insert': startsWith(' far')},
      ]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('does not take a picture', (tester) async {
      final picture = Uint8List.fromList([137, 80, 78, 71]);
      final controller = await pasted(tester, _Clipboard(picture: picture));
      expect(partsOf(controller), [
        {'insert': 'We \n'},
      ]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });

  testWidgets('formats what is selected, and shows how it is formatted', (
    tester,
  ) async {
    final controller = await pumpEditor(tester);
    await tester.write('Salt and wind');
    Finder button(String name) => find.ancestor(
      of: find.byTooltip(name),
      matching: find.byType(IconButton),
    );
    bool isOn(String name) =>
        tester.widget<IconButton>(button(name)).isSelected!;

    Future<void> press(String name) async {
      await tester.tap(find.byTooltip(name));
      await tester.pump();
    }

    void select(int start, int end) => controller.updateSelection(
      TextSelection(baseOffset: start, extentOffset: end),
      ChangeSource.local,
    );

    select(0, 4);
    for (final (name, format) in [
      ('Bold', 'bold'),
      ('Italic', 'italic'),
      ('Underline', 'underline'),
      ('Strikethrough', 'strike'),
    ]) {
      expect(isOn(name), isFalse);
      await press(name);
      expect(isOn(name), isTrue);
      expect(partsOf(controller).first, {
        'insert': 'Salt',
        'attributes': {format: true},
      });
      await press(name);
      expect(isOn(name), isFalse);
      expect(partsOf(controller), [
        {'insert': 'Salt and wind\n'},
      ]);
    }

    for (final (name, format) in [
      ('Heading', {'header': 2}),
      ('Smaller heading', {'header': 3}),
      ('Bulleted list', {'list': 'bullet'}),
      ('Numbered list', {'list': 'ordered'}),
      ('Checklist', {'list': 'unchecked'}),
      ('Quote', {'blockquote': true}),
    ]) {
      expect(isOn(name), isFalse);
      await press(name);
      expect(isOn(name), isTrue);
      expect(partsOf(controller), [
        {'insert': 'Salt and wind'},
        {'insert': '\n', 'attributes': format},
      ]);
    }
    await press('Quote');
    expect(isOn('Quote'), isFalse);
    expect(partsOf(controller), [
      {'insert': 'Salt and wind\n'},
    ]);
  });

  testWidgets('undoes and redoes', (tester) async {
    final controller = await pumpEditor(tester);
    Future<void> press(String name) async {
      await tester.tap(find.byTooltip(name));
      await tester.pump();
    }

    await press('Undo');
    await press('Redo');
    expect(controller.body, EntryBody.empty);

    await tester.write('Salt');
    await press('Undo');
    expect(controller.body, EntryBody.empty);
    await press('Redo');
    expect(controller.body.text, 'Salt');
  });

  testWidgets('a ticked box is still in a checklist', (tester) async {
    final controller = await pumpEditor(
      tester,
      rich([
        {'insert': 'Towels'},
        {
          'insert': '\n',
          'attributes': {'list': 'unchecked'},
        },
      ]),
    );
    await tester.tapAt(
      tester.getTopLeft(find.byType(QuillEditor)) + const Offset(12, 12),
    );
    await tester.pump();
    expect(partsOf(controller).last, {
      'insert': '\n',
      'attributes': {'list': 'checked'},
    });

    await tester.tap(find.byTooltip('Checklist'));
    await tester.pump();
    expect(partsOf(controller), [
      {'insert': 'Towels\n'},
    ]);
  });

  testWidgets('clears formatting that has no button', (tester) async {
    final controller = await pumpEditor(
      tester,
      rich([
        {
          'insert': 'const',
          'attributes': {'code': true},
        },
        {
          'insert': 'ant',
          'attributes': {'link': 'https://example.com', 'bold': true},
        },
        {
          'insert': '\n',
          'attributes': {'header': 1},
        },
      ]),
    );
    controller.updateSelection(
      const TextSelection(baseOffset: 0, extentOffset: 8),
      ChangeSource.local,
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Clear formatting'));
    await tester.pump();

    expect(partsOf(controller), [
      {'insert': 'constant\n'},
    ]);
  });

  group('a link', () {
    final body = rich([
      {
        'insert': 'The hotel by the sea',
        'attributes': {'link': 'https://example.com/hotel'},
      },
      {'insert': '\n'},
    ]);

    /// Everything the app asks of the platform, except for text fields.
    List<MethodCall> watchPlatform(WidgetTester tester) {
      final calls = <MethodCall>[];
      for (final channel in [
        SystemChannels.platform,
        const MethodChannel('plugins.flutter.io/url_launcher'),
      ]) {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            calls.add(call);
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
      }
      return calls;
    }

    Object? copied(List<MethodCall> calls) => [
      for (final call in calls)
        if (call.method == 'Clipboard.setData')
          (call.arguments as Map<Object?, Object?>)['text'],
    ].singleOrNull;

    Offset linkPlace(WidgetTester tester) =>
        tester.getTopLeft(find.byType(QuillEditor)) + const Offset(40, 10);

    testWidgets('can be copied or taken away with a long press', (
      tester,
    ) async {
      final calls = watchPlatform(tester);
      final controller = await pumpEditor(tester, body);

      await tester.longPressAt(linkPlace(tester));
      await tester.pumpAndSettle();
      expect(find.text('https://example.com/hotel'), findsOneWidget);
      await tester.tap(find.text('Copy link'));
      await tester.pumpAndSettle();
      expect(copied(calls), 'https://example.com/hotel');

      await tester.longPressAt(linkPlace(tester));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove link'));
      await tester.pumpAndSettle();
      expect(partsOf(controller), [
        {'insert': 'The hotel by the sea\n'},
      ]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('can be copied with a click and Cmd', (tester) async {
      final calls = watchPlatform(tester);
      await pumpEditor(tester, body);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      await tester.tapAt(linkPlace(tester), kind: PointerDeviceKind.mouse);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(find.text('Remove link'), findsNothing);
      await tester.tap(find.text('Copy link'));
      await tester.pumpAndSettle();
      expect(copied(calls), 'https://example.com/hotel');
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });

  testWidgets('has no shortcuts to windows with other text fields', (
    tester,
  ) async {
    final controller = await pumpEditor(tester);
    await tester.write('Salt');
    controller.updateSelection(
      const TextSelection(baseOffset: 0, extentOffset: 4),
      ChangeSource.local,
    );

    /// With Cmd and with Ctrl. Quill picks one of them for as long as it runs.
    Future<void> press(LogicalKeyboardKey key) async {
      for (final held in [
        LogicalKeyboardKey.metaLeft,
        LogicalKeyboardKey.controlLeft,
      ]) {
        await tester.sendKeyDownEvent(held);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(held);
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    // This one shows that the keys get through at all.
    await press(LogicalKeyboardKey.keyB);
    final bold = [
      {
        'insert': 'Salt',
        'attributes': {'bold': true},
      },
      {'insert': '\n'},
    ];
    expect(partsOf(controller), bold);

    for (final key in [
      LogicalKeyboardKey.keyK,
      LogicalKeyboardKey.keyF,
      LogicalKeyboardKey.keyG,
    ]) {
      await press(key);
      expect(find.byType(EditableText), findsNothing, reason: '$key');
      expect(find.byType(QuillEditor).hitTestable(), findsOneWidget);
    }
    expect(partsOf(controller), bold);
  });
}

class _Clipboard extends Fake implements ClipboardService {
  _Clipboard({this.html, this.picture});

  final String? html;
  final Uint8List? picture;

  @override
  Future<String?> getHtmlText() async => html;

  @override
  Future<String?> getHtmlFile() async => null;

  @override
  Future<String?> getMarkdownFile() async => null;

  @override
  Future<Uint8List?> getImageFile() async => picture;

  @override
  Future<Uint8List?> getGifFile() async => null;

  @override
  Future<bool> get hasClipboardContent async => true;
}
