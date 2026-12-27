import 'dart:convert';

import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/widgets/entry_tile.dart';

import 'test_vault.dart';

const emptyJournal = 'Your journal is open, and still empty.';

/// The buttons that start something new. With a keyboard, they also name the
/// keys for it.
final newEntry = find.byTooltip(RegExp('^New entry'));
final newNote = find.byTooltip(RegExp('^New quick note'));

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

/// From now on every change to an entry in [test] fails, as on a full disk.
Future<void> fillDisk(WidgetTester tester, TestVault test) => tester.finish(
  () => test.database.customStatement(
    'CREATE TRIGGER full BEFORE UPDATE ON entries '
    "BEGIN SELECT RAISE(ABORT, 'full'); END",
  ),
);

extension JournalRows on TestVault {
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
}
