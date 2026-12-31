// Quill's ClipboardService is the only way to have something to paste in a test.
// ignore_for_file: experimental_member_use

import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show Attribute, ChangeSource, FlutterQuillLocalizations, QuillEditor;
import 'package:flutter_quill/internal.dart'
    show ClipboardService, ClipboardServiceProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/widgets/journal_theme.dart';
import 'package:privatium/widgets/rich_text.dart';

import '../support/colors.dart';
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
    Brightness brightness = Brightness.light,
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
        theme: journalTheme(brightness),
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
    testWidgets('goes out of a list with Shift and Tab, without writing any', (
      tester,
    ) async {
      final controller = await pumpEditor(
        tester,
        rich([
          {'insert': 'Tide\n'},
        ]),
      );
      Future<void> pressBoth() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
      }

      final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      await tester.tap(find.byType(QuillEditor));
      await tester.pumpAndSettle();
      await pressBoth();
      expect(controller.body.text, 'Tide');

      // One level at a time, wherever the cursor is in the line.
      editor.focusNode.requestFocus();
      await tester.pumpAndSettle();
      controller
        ..updateSelection(
          const TextSelection.collapsed(offset: 2),
          ChangeSource.local,
        )
        ..formatSelection(Attribute.ul)
        ..indentSelection(true);
      expect('${partsOf(controller)}', contains('indent'));
      await pressBoth();
      expect(editor.focusNode.hasFocus, isTrue);
      expect('${partsOf(controller)}', isNot(contains('indent')));
      expect('${partsOf(controller)}', contains('bullet'));
      expect(controller.body.text, isNot(contains('\t')));
    });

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
    /// The text to paste, or what was copied last.
    String? clipboard;

    /// An editor for [parts], with the cursor in it. The clipboard has [text],
    /// and what else a browser puts there.
    Future<RichTextController> pumpWith(
      WidgetTester tester,
      List<Map<String, Object?>> parts, {
      String? text,
    }) async {
      clipboard = text;
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
          switch (call.method) {
            case 'Clipboard.setData':
              clipboard = (call.arguments as Map)['text'] as String?;
            case 'Clipboard.getData':
              return clipboard == null ? null : {'text': clipboard};
          }
          return null;
        });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      ClipboardServiceProvider.setInstance(_Clipboard());
      addTearDown(ClipboardServiceProvider.setInstanceToDefault);

      final controller = await pumpEditor(tester, rich(parts));
      await tester.tap(find.byType(QuillEditor));
      await tester.pump();
      // Android's keyboard gets to know every step, and refuses this.
      controller.addListener(() {
        if (controller.selection.end >= controller.document.length) {
          fail('The cursor is outside of the text.');
        }
      });
      return controller;
    }

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
    }

    void select(RichTextController controller, int start, int end) =>
        controller.updateSelection(
          TextSelection(baseOffset: start, extentOffset: end),
          ChangeSource.local,
        );

    testWidgets('takes only the words, just as they are', (tester) async {
      final controller = await pumpWith(tester, [
        {'insert': 'We went home\n'},
      ], text: 'walked by the\r\nsea');
      select(controller, 3, 7);
      await press(tester, LogicalKeyboardKey.keyV);
      await tester.write(', swam and went');
      expect(partsOf(controller), [
        {'insert': 'We walked by the\nsea, swam and went home\n'},
      ]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('keeps the formatting of what was copied in an entry', (
      tester,
    ) async {
      const bold = {'bold': true};
      final controller = await pumpWith(tester, [
        {'insert': 'Salt', 'attributes': bold},
        {'insert': ' and more \n'},
      ]);
      select(controller, 0, 4);
      await press(tester, LogicalKeyboardKey.keyC);
      expect(clipboard, 'Salt');
      select(controller, 14, 14);
      await press(tester, LogicalKeyboardKey.keyV);
      expect(controller.selection.baseOffset, 18);
      expect(partsOf(controller), [
        {'insert': 'Salt', 'attributes': bold},
        {'insert': ' and more '},
        {'insert': 'Salt', 'attributes': bold},
        {'insert': '\n'},
      ]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    for (final (what, before, pasted) in [
      ('a web address over a word', 'the sea', 'https://example.com/sea'),
      ('a word over a web address', 'https://example.com/sea', 'the sea'),
      ('a word in front of a tab and a web address', 'sea', 'lake'),
    ]) {
      testWidgets('puts $what', (tester) async {
        final controller = await pumpWith(tester, [
          {'insert': 'See $before\thttps://example.com now\n'},
        ], text: pasted);
        select(controller, 4, 4 + before.length);
        await press(tester, LogicalKeyboardKey.keyV);
        await tester.write(' and then');
        expect(
          controller.body.text,
          'See $pasted and then\thttps://example.com now',
        );
      }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
    }

    testWidgets('does nothing if there are no words', (tester) async {
      final controller = await pumpWith(tester, [
        {'insert': 'We went home\n'},
      ]);
      select(controller, 3, 7);
      await press(tester, LogicalKeyboardKey.keyV);
      expect(partsOf(controller), [
        {'insert': 'We went home\n'},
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

  testWidgets('a box says what it is for, and whether it is ticked', (
    tester,
  ) async {
    final controller = await pumpEditor(
      tester,
      rich([
        for (final (words, list) in [
          ('Towels', 'unchecked'),
          ('Sandwiches', 'checked'),
        ]) ...[
          {'insert': words},
          {
            'insert': '\n',
            'attributes': {'list': list},
          },
        ],
      ]),
    );
    for (final (words, isTicked) in [('Towels', false), ('Sandwiches', true)]) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(words)),
        isSemantics(
          label: words,
          hasCheckedState: true,
          isChecked: isTicked,
          hasTapAction: true,
        ),
      );
    }

    // As a screen reader presses it.
    tester.semantics.tap(find.semantics.byLabel('Towels'));
    await tester.pump();
    expect(partsOf(controller)[1], {
      'insert': '\n',
      'attributes': {'list': 'checked'},
    });
    expect(
      tester.getSemantics(find.bySemanticsLabel('Towels')),
      isSemantics(hasCheckedState: true, isChecked: true),
    );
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

  for (final brightness in Brightness.values) {
    group('in the ${brightness.name} theme', () {
      final colors = journalTheme(brightness).colorScheme;
      final style = journalTheme(brightness).extension<JournalStyle>()!;

      /// How [words] are drawn.
      TextStyle look(WidgetTester tester, String words) {
        TextStyle? found;
        for (final text in tester.widgetList<RichText>(
          find.descendant(
            of: find.byType(QuillEditor),
            matching: find.byType(RichText),
          ),
        )) {
          final base = text.text.style ?? const TextStyle();
          text.text.visitChildren((span) {
            if (span is! TextSpan || span.text != words) return true;
            found = base.merge(span.style);
            return false;
          });
        }
        return found!;
      }

      testWidgets('prose, emphasis, headings and code are all distinct', (
        tester,
      ) async {
        await pumpEditor(
          tester,
          rich([
            {'insert': 'We walked '},
            {
              'insert': 'home',
              'attributes': {'italic': true},
            },
            {'insert': '\nTides'},
            {
              'insert': '\n',
              'attributes': {'header': 2},
            },
            {
              'insert': '06:42',
              'attributes': {'code': true},
            },
            {'insert': '\n'},
          ]),
          brightness,
        );
        final prose = look(tester, 'We walked ');
        expect(prose.fontFamily, 'serif');
        expect(prose.fontSize, 16);
        expect(prose.color, colors.onSurface);
        expect(look(tester, 'home').fontStyle, FontStyle.italic);
        final heading = look(tester, 'Tides');
        expect(heading.fontSize, 21);
        expect(heading.fontWeight, FontWeight.w600);
        final code = look(tester, '06:42');
        expect(code.fontFamily, 'monospace');
        expect(code, isNot(prose));
        expect(
          contrast(code.color!, colors.surfaceContainerHighest),
          greaterThanOrEqualTo(4.5),
        );
        expect(style.prose.fontFamily, 'serif');
      });

      for (final (platform, menu, kind, button) in [
        (
          TargetPlatform.android,
          'TextSelectionToolbar',
          PointerDeviceKind.touch,
          kPrimaryButton,
        ),
        (
          TargetPlatform.macOS,
          'CupertinoDesktopTextSelectionToolbar',
          PointerDeviceKind.mouse,
          kSecondaryButton,
        ),
      ]) {
        testWidgets('the menu of the editor goes with it', (tester) async {
          await pumpEditor(
            tester,
            rich([
              {'insert': 'We walked home\n'},
            ]),
            brightness,
          );
          final place =
              tester.getTopLeft(find.byType(QuillEditor)) +
              const Offset(40, 10);
          // Before it has the focus, it wouldn't keep the menu open.
          await tester.tapAt(place, kind: kind);
          await tester.pump(const Duration(seconds: 1));
          final press = await tester.startGesture(
            place,
            kind: kind,
            buttons: button,
          );
          if (kind == PointerDeviceKind.touch) {
            await tester.pump(const Duration(seconds: 1));
          }
          await press.up();
          await tester.pumpAndSettle();
          // Of Flutter's own widgets, which Quill still uses.
          final shown = find.byWidgetPredicate(
            (widget) => '${widget.runtimeType}' == menu,
          );
          expect(shown, findsOneWidget);
          final words = find.descendant(
            of: shown,
            matching: find.byType(RichText),
          );
          // The pointer is on the first one, which looks different for that.
          final ink = tester.widget<RichText>(words.last).text.style!.color!;
          // Not the one for the other theme, on either platform.
          expect(
            ink.computeLuminance() > 0.5,
            brightness == Brightness.dark,
            reason: '$ink',
          );
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }, variant: TargetPlatformVariant.only(platform));
      }
    });
  }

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

  testWidgets('replaces a web address when someone types over it', (
    tester,
  ) async {
    const bold = {'bold': true};
    final controller = await pumpEditor(
      tester,
      rich([
        {'insert': 'See https://example.com/sea or '},
        {'insert': 'the lake', 'attributes': bold},
        {'insert': '\n'},
      ]),
    );
    controller.replaceText(
      4,
      'https://example.com/sea'.length,
      'w',
      const TextSelection.collapsed(offset: 5),
    );
    expect(controller.body.text, 'See w or the lake');
    expect(controller.selection.baseOffset, 5);
    // Anything else still looks like what it replaces.
    controller.replaceText(
      9,
      'the lake'.length,
      'o',
      const TextSelection.collapsed(offset: 10),
    );
    expect(partsOf(controller), [
      {'insert': 'See w or '},
      {'insert': 'o', 'attributes': bold},
      {'insert': '\n'},
    ]);
    controller.undo();
    expect(controller.body.text, 'See https://example.com/sea or the lake');
  });

  testWidgets('keeps the Ctrl keys that every text on a Mac has', (
    tester,
  ) async {
    final controller = await pumpEditor(tester);
    await tester.write('Salt');
    controller.updateSelection(
      const TextSelection.collapsed(offset: 1),
      ChangeSource.local,
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    expect(controller.selection.baseOffset, 2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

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

/// The words 'walked by the sea' as a browser copies them, with a picture. In
/// HTML, a line may end where there is only a space.
class _Clipboard extends Fake implements ClipboardService {
  @override
  Future<String?> getHtmlText() async =>
      '<p><b>walked</b> by the\nsea<img src="https://example.com/sea.jpg"></p>';

  @override
  Future<Uint8List?> getImageFile() async =>
      Uint8List.fromList([137, 80, 78, 71]);
}
