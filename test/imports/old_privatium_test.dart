import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/data/known_entries.dart';
import 'package:privatium/imports/old_privatium.dart';
import 'package:privatium/imports/supabase.dart';

import '../support/fake_supabase.dart';
import '../support/import_files.dart';

void main() {
  Future<ImportedJournal> read(
    FakeSupabase project, {
    String password = oldPassword,
    void Function(int done, int all)? onProgress,
  }) {
    final reader = SupabaseReader(project.address, FakeSupabase.key);
    addTearDown(reader.close);
    return OldPrivatium(
      reader,
      password: password,
    ).read(onProgress: onProgress);
  }

  Matcher refusal(String words) => throwsA(
    isA<ImportException>().having(
      (error) => error.message,
      'message',
      contains(words),
    ),
  );

  late FakeSupabase project;
  late ImportedJournal imported;
  final progress = <(int, int)>[];
  setUpAll(() async {
    project = await FakeSupabase.startWithOldJournal();
    imported = await read(
      project,
      onProgress: (done, all) => progress.add((done, all)),
    );
  });

  test('a journal that its own code has encrypted', () {
    expect(imported.source, EntrySource.privatium);
    expect(imported.fileCount, 0);
    expect(imported.folderColors, {
      'Personal': 0xf87171,
      'Notes': 0xfcd34d,
      'Work': 0x60a5fa,
    });
    expect(
      {for (final entry in imported.entries) entry.ref: told(entry)},
      {
        '1': {
          'when': '2025-06-10',
          'title': 'A long day',
          'text': 'We walked by the river 🌊.\n\nThen home.',
          'mood': 'veryHappy',
          'folder': 'Personal',
          'tags': ['river', 'cold'],
          'extras': {
            'mood': 'very_happy',
            'updated_at': '2025-06-11T01:02:03+00:00',
          },
        },
        '2': {
          'kind': 'note',
          'when': '2025-06-10',
          'title': 'Buy milk',
          'folder': 'Notes',
          'extras': {'updated_at': '2025-06-10T14:00:00+00:00'},
        },
        '3': {
          'when': '2024-01-02',
          'title': 'Before it was encrypted',
          'text': 'All of this is plain.',
          'mood': 'sad',
          'folder': 'Work',
          'tags': ['plain'],
          'extras': {'mood': 'Sad', 'updated_at': '2024-01-02T03:04:05+00:00'},
        },
        '4': {
          'when': '2024-01-03',
          'title': 'In quotes',
          'text': 'Two\nlines',
          'extras': {
            'mood': 'grumpy',
            'updated_at': '2024-01-03T03:04:05+00:00',
          },
        },
        '8': {
          'when': '2025-06-07',
          'text': 'By the river.',
          'mood': 'neutral',
          'folder': 'General',
          'extras': {
            'mood': 'neutral',
            'updated_at': '2025-06-20T08:00:00+00:00',
          },
        },
        '9': {
          'kind': 'note',
          'when': '2025-06-12',
          'title': 'Untitled',
          'mood': 'sad',
          'folder': 'Lost',
          'extras': {
            'mood': 'anxious',
            'updated_at': '2025-06-12T03:04:05+00:00',
          },
        },
      },
    );
    final first = imported.entries.first;
    expect(first.createdAt, DateTime.utc(2025, 6, 10, 13, 0, 0, 123, 456));
    expect(
      [
        for (final entry in imported.entries)
          if (entry.wasFromDiaro) entry.ref,
      ],
      ['8'],
    );
  });

  test('what was from Diaro is known by when it was written down', () {
    const day = Day(2025, 6, 8);
    expect(isFromDiaro(day, DateTime.utc(2025, 6, 8)), isTrue);
    // As it was in the first version, on the day that it got them.
    expect(isFromDiaro(day, DateTime.utc(2025, 11, 17, 5)), isTrue);
    expect(isFromDiaro(day, DateTime.utc(2025, 6, 10)), isTrue);

    expect(isFromDiaro(day, DateTime.utc(2025, 6, 8, 0, 0, 0, 1)), isFalse);
    expect(isFromDiaro(day, DateTime.utc(2025, 6, 9, 23, 59)), isFalse);
    expect(isFromDiaro(day, DateTime.utc(2025, 6, 7, 23)), isFalse);
    expect(isFromDiaro(day, null), isFalse);
  });

  test('a project with fewer columns', () async {
    final tables = oldJournal(only: {1});
    for (final row in tables.values.expand((rows) => rows)) {
      for (final column in ['mood', 'color', 'created_at', 'updated_at']) {
        row.remove(column);
      }
    }
    final imported = await read(await FakeSupabase.start(tables));
    expect(told(imported.entries.single), {
      'when': '2025-06-10',
      'title': 'A long day',
      'text': 'We walked by the river 🌊.\n\nThen home.',
      'folder': 'Personal',
      'tags': ['river', 'cold'],
    });
    expect(imported.entries.single.createdAt, isNull);
    expect(imported.folderColors, isEmpty);
  });

  test('every row it can’t read is listed, without what is in it', () {
    expect(toldLeftOut(imported), [
      "Folder 4: Its name doesn't open with this encryption key.",
      "Tag 4: Its name doesn't open with this encryption key.",
      "Entry 5: Its title doesn't open with this encryption key.",
      "Entry 6: Its text doesn't open with this encryption key.",
      'Entry 7: The old Privatium had lost its words already, and has an error '
          'message in their place.',
      "Entry 10: Its date can't be read.",
    ]);
  });

  test('it only reads', () {
    expect({for (final asked in project.asked) asked.method}, {'GET'});
    expect(
      {for (final asked in project.asked) asked.uri.path},
      {
        '/rest/v1/journals',
        '/rest/v1/folders',
        '/rest/v1/tags',
        '/rest/v1/journal_tags',
      },
    );
    // The password stays here.
    expect('${project.asked}', isNot(contains(oldPassword)));
    expect(
      '${project.asked}',
      isNot(contains(Uri.encodeQueryComponent(oldPassword))),
    );
  });

  test('a wrong encryption key is noticed', () async {
    final project = await FakeSupabase.startWithOldJournal(only: {1});
    await expectLater(
      read(project, password: 'a wrong one'),
      refusal("That encryption key doesn't open"),
    );
  });

  test('the key from before opens what it had encrypted', () async {
    final project = await FakeSupabase.startWithOldJournal(only: {1, 3, 4, 5});
    final imported = await read(project, password: 'another password');
    expect([for (final entry in imported.entries) entry.ref], ['3', '4', '5']);
    // Folders 1 and 2, and the color of 4. Tags 1 and 2. The first entry.
    expect(imported.leftOut, hasLength(3 + 2 + 1));
  });

  test('a journal without anything encrypted, or without tags', () async {
    final tables = oldJournal();
    final project = await FakeSupabase.start({
      'journals': [
        for (final row in tables['journals']!)
          if (row['id'] == 3 || row['id'] == 4) row,
      ],
      'folders': [],
    });
    final imported = await read(project, password: '');
    expect(imported.entries, hasLength(2));
    expect(imported.entries.first.tags, isEmpty);
    expect(imported.leftOut, isEmpty);
  });

  test('one that is empty, or that the key may not see', () async {
    final project = await FakeSupabase.start({'journals': []});
    await expectLater(read(project), refusal('no entries'));
  });

  test('says how far it is', () {
    final all = progress.first.$2;
    expect(progress.first, (0, all));
    expect(progress.last, (all, all));
  });

  test('can be stopped', () async {
    final reader = SupabaseReader(project.address, FakeSupabase.key);
    final old = OldPrivatium(reader, password: oldPassword);
    final reading = old.read(onProgress: (_, _) => old.stop());
    await expectLater(reading, throwsA(isA<ImportException>()));
  });

  test('importing it again adds nothing', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final database = JournalDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final journal = Journal(database);

    expect(await journal.addImported(imported, colors: [1]), 6);
    final before = '${await database.select(database.entries).get()}';
    final again = await read(project);
    expect(await journal.newIn(again), isEmpty);
    expect(await journal.addImported(again, colors: [1]), 0);
    expect('${await database.select(database.entries).get()}', before);
  });
}
