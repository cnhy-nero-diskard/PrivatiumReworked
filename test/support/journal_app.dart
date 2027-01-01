import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/data/records.dart';
import 'package:privatium/screens/entry_screen.dart';
import 'package:privatium/sync/hlc.dart';
import 'package:privatium/sync/journal_sync.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/private_text_field.dart';
import 'package:privatium/widgets/rich_text.dart';

import 'test_vault.dart';

const emptyJournal = 'Your journal is open, and still empty.';

/// The buttons that start something new. With a keyboard, they also name the
/// keys for it.
final newEntry = find.byTooltip(RegExp('^New entry'));
final newNote = find.byTooltip(RegExp('^New quick note'));

/// The title of the entry that is open, or the thought of a quick note.
Finder get entryTitle => find.descendant(
  of: find.byType(EntryScreen).last,
  matching: find.byWidgetPredicate(
    (each) =>
        each is PrivateTextField &&
        (each.label == 'Title' || each.label == "What's on your mind?"),
  ),
);

/// The body of an entry with nothing but [words] in it.
EntryBody plainText(String words) => EntryBody(
  delta: jsonEncode([
    {'insert': '$words\n'},
  ]),
  text: words,
);

/// The app with an open journal on screen, which has [entries] by their id and
/// what [prepare] puts in it. If that adds entries too, [expected] is how many
/// there are in all.
Future<TestVault> openJournal(
  WidgetTester tester, [
  Map<String, EntryContent> entries = const {},
  Future<void> Function(Journal journal)? prepare,
  int? expected,
]) async {
  final test = await TestVault.withJournal(tester);
  await tester.finish(() async {
    await prepare?.call(test.journal);
    for (final MapEntry(key: id, value: content) in entries.entries) {
      await test.journal.saveEntry(id, content);
    }
  });
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpApp(test);
  final count = expected ?? entries.length;
  await tester.until(
    () => count == 0
        ? find.text(emptyJournal).evaluate().isNotEmpty
        : find.byType(EntryTile).evaluate().length == count,
    reason: 'to see the journal',
  );
  // The filters have these, and nothing shows when they are there.
  await tester.finish(() => test.journal.watchFolders().first);
  await tester.pump();
  return test;
}

/// From now on every change to an entry in [test] fails, as on a full disk. So
/// does a new one, if that is [alsoForNew].
///
/// The test's clock stands still meanwhile. Or what was just typed would be saved
/// before that, if the computer is slow.
Future<void> fillDisk(
  WidgetTester tester,
  TestVault test, {
  bool alsoForNew = false,
}) => tester.finish(() async {
  for (final (name, change) in [
    ('full', 'UPDATE'),
    if (alsoForNew) ('full_for_new', 'INSERT'),
  ]) {
    await test.database.customStatement(
      'CREATE TRIGGER $name BEFORE $change ON entries '
      "BEGIN SELECT RAISE(ABORT, 'full'); END",
    );
  }
}, step: Duration.zero);

/// Ends what [fillDisk] did.
Future<void> emptyDisk(WidgetTester tester, TestVault test) =>
    tester.finish(() async {
      for (final name in ['full', 'full_for_new']) {
        await test.database.customStatement('DROP TRIGGER IF EXISTS $name');
      }
    });

extension JournalRows on TestVault {
  /// Gets a new version of an entry from another device, as sync does. That one
  /// was made from the version that is here now.
  ///
  /// The test's clock stands still meanwhile. Or a page with something new on it
  /// would save that before, if the computer is slow.
  Future<void> getFromElsewhere(
    WidgetTester tester,
    String id, {
    String? title,
    String? text,
    bool deleted = false,
  }) => tester.finish(() async {
    const device = '99999999-9999-4999-8999-999999999999';
    final sync = JournalSync(database);
    final here = await (database.select(
      database.entries,
    )..where((row) => row.id.equals(id))).getSingle();
    // The other one can only know what was uploaded.
    await database.delete(database.outbox).go();
    final stamp =
        '${Hlc(Hlc.parse(here.updatedHlc).milliseconds + 1, 0, device)}';
    final body = text == null ? null : EntryBody.plain(text);
    await sync.addOps(
      OpsBatch(
        deviceId: device,
        seq: ((await sync.cursors())[device] ?? 0) + 1,
        records: [
          EntryRecord(
            here.copyWith(
              title: title,
              bodyDelta: body?.delta,
              bodyText: body?.text,
              updatedHlc: stamp,
              deletedHlc: Value(deleted ? stamp : null),
              madeFrom: [here.updatedHlc, ...here.madeFrom],
            ),
          ),
        ],
      ),
    );
  }, step: Duration.zero);

  Future<List<EntryRow>> rows(WidgetTester tester) =>
      tester.finish(() => database.select(database.entries).get());

  Future<EntryRow> row(WidgetTester tester) async =>
      (await rows(tester)).single;

  /// Everything in the journal and the outbox. For comparing, as rows with a
  /// list in them are never equal.
  Future<String> everything(WidgetTester tester) async {
    final waiting = await tester.finish(
      () => database.select(database.outbox).get(),
    );
    return '${await rows(tester)} $waiting';
  }
}

extension JournalTester on WidgetTester {
  /// The text of the only entry in [vault], which is one that has [quit].
  Future<String> textIn(Vault vault) async => (await runAsync(() async {
    await vault.unlockWithPassword(testPassword);
    final entries = vault.database.select(vault.database.entries);
    final text = (await entries.getSingle()).bodyText;
    await vault.lock();
    return text;
  }))!;

  Future<void> pressIcon(String tooltip) async {
    await tap(find.byTooltip(tooltip));
    await pump();
  }

  /// Presses [finder], and lets what it opens or closes finish moving.
  Future<void> choose(Finder finder) async {
    await tap(finder);
    await pumpAndSettle();
  }

  Future<void> create() => _openPage(newEntry);

  Future<void> createNote() => _openPage(newNote);

  Future<void> openEntry(String title) => _openPage(find.text(title));

  /// Shows the controls for the date, the time, the folder, the mood and the
  /// tags of what is open.
  Future<void> openDetails() => choose(find.byTooltip('Show details').last);

  /// Types in the title of the entry that is open, or in a quick note.
  Future<void> writeTitle(String text) async {
    await enterText(entryTitle, text);
    await pump();
  }

  Future<void> _openPage(Finder button) async {
    await tap(button);
    await see(find.byTooltip('Delete'));
    await pumpAndSettle();
  }

  /// Waits for the page with the entry to be gone.
  Future<void> seeHome() async {
    await until(
      () => find.byTooltip('Delete').evaluate().isEmpty,
      reason: 'to be back',
    );
    expect(newEntry, findsOneWidget);
  }

  Future<void> goBack() async {
    await pressIcon('Back');
    await seeHome();
  }

  /// Whether there is a place to write more than a title.
  bool get hasEditor => find.byType(QuillEditor).evaluate().isNotEmpty;

  QuillEditor get _editor => widget<QuillEditor>(find.byType(QuillEditor));

  /// The text of the entry that is open, while it is being edited.
  RichTextController get body => _editor.controller as RichTextController;

  /// Whether the cursor is in the text of the entry that is open.
  bool get isInBody => _editor.focusNode.hasFocus;

  /// Whether the cursor is in the title, or in a quick note.
  bool get isInTitle => widget<EditableText>(
    find.descendant(of: entryTitle, matching: find.byType(EditableText)),
  ).focusNode.hasFocus;
}

/// For a computer, with a window and a keyboard.
extension ComputerTester on WidgetTester {
  /// Changes the size of the window, in logical pixels.
  Future<void> resize(double width, double height) async {
    view.physicalSize = Size(width, height) * view.devicePixelRatio;
    await pumpAndSettle();
  }

  /// Presses [key] together with Cmd on a Mac, and with Ctrl elsewhere.
  Future<void> command(LogicalKeyboardKey key, {bool shift = false}) async {
    final held = [
      defaultTargetPlatform == TargetPlatform.macOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft,
      if (shift) LogicalKeyboardKey.shiftLeft,
    ];
    for (final each in held) {
      await sendKeyDownEvent(each);
    }
    await sendKeyEvent(key);
    for (final each in held.reversed) {
      await sendKeyUpEvent(each);
    }
    await pumpAndSettle();
  }

  Future<void> pressKey(LogicalKeyboardKey key) async {
    await sendKeyEvent(key);
    await pumpAndSettle();
  }

  /// The title of the entry in the list that has the focus.
  String? get focused => primaryFocus?.context
      ?.findAncestorWidgetOfExactType<EntryTile>()
      ?.entry
      .title
      .replaceAll(RegExp('[\x02\x03]'), '');
}
