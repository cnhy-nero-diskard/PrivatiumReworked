import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_filter.dart';
import 'package:privatium/data/ids.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/sync/hlc.dart';

const _today = Day(2026, 12, 26);
const _red = 0xd81b60;
const _blue = 0x1e88e5;

EntryBody _body(String text) => EntryBody(
  delta: jsonEncode([
    {'insert': '$text\n'},
  ]),
  text: text,
);

EntryContent _entry(
  String title, {
  EntryKind kind = EntryKind.entry,
  Day day = _today,
  ClockTime? time,
  String text = '',
  Mood? mood,
  String? folderId,
  List<String> tagIds = const [],
}) => EntryContent(
  kind: kind,
  day: day,
  time: time,
  title: title,
  body: text.isEmpty ? EntryBody.empty : _body(text),
  mood: mood,
  folderId: folderId,
  tagIds: tagIds,
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late JournalDatabase database;
  late Journal journal;
  late DateTime clock;

  setUp(() {
    database = JournalDatabase(NativeDatabase.memory());
    clock = DateTime.utc(2026, 12, 26, 13, 15);
    journal = Journal(database, now: () => clock);
  });
  tearDown(() => database.close());

  Future<List<Map<String, Object?>>> sql(
    String query, [
    List<Object> values = const [],
  ]) async => [
    for (final row
        in await database
            .customSelect(query, variables: values.map(Variable.new).toList())
            .get())
      {...row.data},
  ];

  Future<Map<String, Object?>> row(String table, String id) async =>
      (await sql('SELECT * FROM $table WHERE id = ?', [id])).single;

  Future<List<Map<String, Object?>>> outbox() =>
      sql('SELECT * FROM outbox ORDER BY seq');

  Future<String> save(EntryContent content) async {
    final id = newRecordId();
    await journal.saveEntry(id, content);
    return id;
  }

  Stream<List<EntryListItem>> watchAll() =>
      journal.watchEntries(const EntryFilter(), limit: 100);

  Future<List<String>> titles() async => [
    for (final entry in await watchAll().first) entry.title,
  ];

  Future<Map<String, int>> folderCounts() async => {
    for (final folder in await journal.watchFolders().first)
      folder.folder.name: folder.entryCount,
  };

  Future<Map<String, int>> tagCounts() async => {
    for (final tag in await journal.watchTags().first)
      tag.tag.name: tag.entryCount,
  };

  /// The titles that search finds, from an index that has to match its table.
  Future<List<Object?>> found(String words) async {
    await database.customStatement(
      "INSERT INTO entries_fts (entries_fts, rank) VALUES ('integrity-check', 1)",
    );
    return [
      for (final row in await sql(
        'SELECT title FROM entries WHERE local_id IN '
        '(SELECT rowid FROM entries_fts WHERE entries_fts MATCH ?)',
        [words],
      ))
        row['title'],
    ];
  }

  group('an entry', () {
    test('is stored as in the Data model', () async {
      final folder = await journal.createFolder(name: 'Travel', color: _blue);
      final tag = await journal.tagNamed('Sea');
      final id = await save(
        _entry(
          'At the beach',
          day: const Day(2026, 12, 24),
          time: const ClockTime(9, 5),
          text: 'Salt and wind',
          mood: Mood.veryHappy,
          folderId: folder,
          tagIds: [tag],
        ),
      );

      final stored = await row('entries', id);
      expect(stored..remove('local_id'), {
        'id': id,
        'kind': 'entry',
        'entry_date': '2026-12-24',
        'entry_time': '09:05',
        'title': 'At the beach',
        'body_delta': r'[{"insert":"Salt and wind\n"}]',
        'body_text': 'Salt and wind',
        'mood': 5,
        'folder_id': folder,
        'tag_ids': '["$tag"]',
        'created_at': clock.millisecondsSinceEpoch,
        'updated_hlc': isA<String>(),
        'deleted_hlc': null,
        'source': 'app',
        'source_ref': null,
        'extras': '{}',
        'made_from': '[]',
      });
    });

    test('is read back as it was saved', () async {
      final folder = await journal.createFolder(name: 'Travel', color: _blue);
      final tags = [
        await journal.tagNamed('Wind'),
        await journal.tagNamed('Sea'),
      ];
      final content = _entry(
        'At the beach',
        time: const ClockTime(23, 59),
        text: 'Salt and “wind” 🌊\nand more',
        mood: Mood.sad,
        folderId: folder,
        tagIds: tags,
      );
      final id = await save(content);

      expect((await journal.readEntry(id))?.content, content);
      expect(await journal.readEntry(newRecordId()), isNull);
    });

    test(
      'can move to another day and time, and stays as old as it is',
      () async {
        final id = await save(_entry('Tea', time: const ClockTime(9, 5)));
        final before = await row('entries', id);

        clock = clock.add(const Duration(days: 3));
        await journal.saveEntry(
          id,
          _entry(
            'Tea',
            day: const Day(2020, 2, 29),
            time: const ClockTime(0, 0),
          ),
        );
        final moved = await row('entries', id);
        expect(moved['entry_date'], '2020-02-29');
        expect(moved['entry_time'], '00:00');
        expect(moved['created_at'], before['created_at']);

        await journal.saveEntry(id, _entry('Tea', day: const Day(2020, 2, 29)));
        final timeless = await row('entries', id);
        expect(timeless['entry_time'], isNull);
        expect(timeless['created_at'], before['created_at']);
      },
    );

    test('is not changed by saving what it already says', () async {
      final tag = await journal.tagNamed('Tea');
      final id = await save(_entry('Tea', text: 'Green', tagIds: [tag]));
      final before = (await row('entries', id), await outbox());

      clock = clock.add(const Duration(hours: 1));
      await journal.saveEntry(id, _entry('Tea', text: 'Green', tagIds: [tag]));

      expect(await row('entries', id), before.$1);
      expect(await outbox(), before.$2);
    });

    test('becomes a tombstone without its words when deleted', () async {
      final folder = await journal.createFolder(name: 'Private', color: _red);
      final tag = await journal.tagNamed('Secret');
      final id = await save(
        _entry(
          'A secret',
          time: const ClockTime(9, 5),
          text: 'Nobody should know',
          mood: Mood.verySad,
          folderId: folder,
          tagIds: [tag],
        ),
      );
      await database.customStatement(
        "UPDATE entries SET source = 'diaro', source_ref = '12', "
        '''extras = '{"weather":"rain"}' ''',
      );
      final before = await row('entries', id);
      clock = clock.add(const Duration(minutes: 1));
      await journal.deleteEntry(id);

      final tombstone = await row('entries', id);
      expect(tombstone['deleted_hlc'], tombstone['updated_hlc']);
      expect(tombstone['deleted_hlc'], isNotNull);
      expect(tombstone..remove('local_id'), {
        'id': id,
        'kind': 'entry',
        'entry_date': '2026-12-26',
        'entry_time': null,
        'title': '',
        'body_delta': r'[{"insert":"\n"}]',
        'body_text': '',
        'mood': null,
        'folder_id': null,
        'tag_ids': '[]',
        'created_at': DateTime.utc(2026, 12, 26, 13, 15).millisecondsSinceEpoch,
        'updated_hlc': isA<String>(),
        'deleted_hlc': isA<String>(),
        // So that the same import doesn't bring it back.
        'source': 'diaro',
        'source_ref': '12',
        'extras': '{}',
        'made_from': jsonEncode([before['updated_hlc']]),
      });

      expect(await titles(), isEmpty);
      expect(await journal.readEntry(id), isNull);
      expect(await folderCounts(), {'Private': 0});
      expect(await tagCounts(), {'Secret': 0});
      expect(await found('nobody OR secret'), isEmpty);
      for (final waiting in await outbox()) {
        expect('${waiting['payload']}', isNot(contains('Nobody should know')));
      }
    });

    test('is deleted only once', () async {
      final id = await save(_entry('Tea'));
      await journal.deleteEntry(id);
      final before = await row('entries', id);
      clock = clock.add(const Duration(minutes: 1));
      await journal.deleteEntry(id);
      await journal.deleteEntry(newRecordId());

      expect(await row('entries', id), before);
      expect(await outbox(), hasLength(1));
    });

    test('comes back when it is saved after it was deleted', () async {
      final id = await save(_entry('Tea', text: 'Green'));
      final before = await row('entries', id);
      await journal.deleteEntry(id);
      clock = clock.add(const Duration(minutes: 1));
      await journal.saveEntry(id, _entry('Tea', text: 'Black'));

      final after = await row('entries', id);
      expect(after['deleted_hlc'], isNull);
      expect(after['local_id'], before['local_id']);
      expect(after['created_at'], before['created_at']);
      expect(await titles(), ['Tea']);
      expect(await found('black'), ['Tea']);
      expect(await found('green'), isEmpty);
    });

    test('is what it says it is, with or without text', () async {
      final note = await save(_entry('Call home', kind: EntryKind.quickNote));
      final entry = await save(_entry('Nothing happened'));

      expect((await row('entries', note))['kind'], 'quick_note');
      expect((await row('entries', entry))['kind'], 'entry');
      expect(
        (await journal.readEntry(note))!.content.kind,
        EntryKind.quickNote,
      );

      // A note can grow into an entry.
      await journal.saveEntry(note, _entry('Call home', text: 'We talked'));
      expect((await row('entries', note))['kind'], 'entry');
    });

    test('has one of five moods, or none', () async {
      expect([for (final mood in Mood.values) mood.number], [1, 2, 3, 4, 5]);
      for (final mood in [...Mood.values, null]) {
        final id = await save(_entry('Tea', mood: mood));
        expect((await row('entries', id))['mood'], mood?.number);
        expect((await journal.readEntry(id))!.content.mood, mood);
      }
    });

    test('is never shown with a value that makes no sense', () async {
      final id = await save(_entry('Tea', time: const ClockTime(9, 5)));
      const wrong = {
        'kind': "'poem'",
        'entry_date': "'2026-02-30'",
        'entry_time': "'25:00'",
        'mood': '6',
        'tag_ids': "'not a list'",
        'source': "'elsewhere'",
      };
      for (final MapEntry(key: column, :value) in wrong.entries) {
        final right = (await row('entries', id))[column];
        // Not by the triggers, which would refuse the tags before this can.
        await database.customStatement(
          'DROP TRIGGER IF EXISTS entry_tags_update',
        );
        await database.customStatement('UPDATE entries SET $column = $value');

        await expectLater(
          journal.readEntry(id),
          throwsA(isA<JournalUnreadable>()),
          reason: column,
        );
        if (column != 'tag_ids') {
          await expectLater(
            watchAll().first,
            throwsA(isA<JournalUnreadable>()),
            reason: column,
          );
        }
        await database.customStatement('UPDATE entries SET $column = ?', [
          right,
        ]);
      }
      expect(await journal.readEntry(id), isNotNull);
    });
  });

  group('the list', () {
    test('has the newest first, and entries without a time last', () async {
      await save(_entry('noon', time: const ClockTime(12, 0)));
      await save(_entry('some time'));
      await save(_entry('evening', time: const ClockTime(20, 30)));
      await save(_entry('last year', day: const Day(2025, 12, 31)));
      await save(_entry('tomorrow', day: const Day(2026, 12, 27)));
      clock = clock.add(const Duration(seconds: 1));
      await save(_entry('some other time'));

      expect(await titles(), [
        'tomorrow',
        'evening',
        'noon',
        'some other time',
        'some time',
        'last year',
      ]);
    });

    test('has what there is to see of each entry', () async {
      final folder = await journal.createFolder(name: 'Travel', color: _blue);
      final id = await save(
        _entry(
          'At the beach',
          time: const ClockTime(9, 5),
          text: 'Salt ' * 100,
          mood: Mood.happy,
          folderId: folder,
          tagIds: [
            await journal.tagNamed('wind'),
            await journal.tagNamed('Sea'),
          ],
        ),
      );

      final item = (await watchAll().first).single;
      expect(item.id, id);
      expect(item.kind, EntryKind.entry);
      expect(item.entryDate, _today);
      expect(item.entryTime, const ClockTime(9, 5));
      expect(item.title, 'At the beach');
      expect(item.excerpt, ('Salt ' * 100).substring(0, 200));
      expect(item.mood, Mood.happy);
      expect(item.folderName, 'Travel');
      expect(item.folderColor, _blue);
      expect(item.tagNames, ['Sea', 'wind']);
    });

    test('follows every change', () async {
      final seen = <List<String>>[];
      final watching = watchAll()
          .map((all) => [for (final entry in all) entry.title])
          .listen(seen.add);
      addTearDown(watching.cancel);
      await pumpEventQueue();

      final id = await save(_entry('Tea'));
      await pumpEventQueue();
      await journal.saveEntry(id, _entry('Coffee'));
      await pumpEventQueue();
      await journal.deleteEntry(id);
      await pumpEventQueue();

      expect(seen, [
        <String>[],
        ['Tea'],
        ['Coffee'],
        <String>[],
      ]);
    });
  });

  group('folders', () {
    test('have a name, a color and a place in the list', () async {
      final travel = await journal.createFolder(name: ' Travel ', color: _blue);
      final work = await journal.createFolder(name: 'Work', color: 0x00000f);

      expect(await row('folders', travel), {
        'id': travel,
        'name': 'Travel',
        'color': '#1e88e5',
        'sort_order': 0,
        'created_at': clock.millisecondsSinceEpoch,
        'updated_hlc': isA<String>(),
        'deleted_hlc': null,
        'merged_into': null,
      });
      expect(await row('folders', work), containsPair('sort_order', 1));
      expect(await row('folders', work), containsPair('color', '#00000f'));

      await journal.changeFolder(travel, name: 'Trips', color: _red);
      final folders = await journal.watchFolders().first;
      expect(
        [for (final each in folders) (each.folder.name, each.folder.color)],
        [('Trips', _red), ('Work', 0x00000f)],
      );
    });

    test('go to the end of the list, also after one was deleted', () async {
      final first = await journal.createFolder(name: 'a', color: _red);
      await journal.createFolder(name: 'c', color: _red);
      await journal.deleteFolder(first);
      await journal.createFolder(name: 'b', color: _red);

      expect((await folderCounts()).keys, ['c', 'b']);
    });

    test('count the entries in them, right after every change', () async {
      final travel = await journal.createFolder(name: 'Travel', color: _blue);
      final work = await journal.createFolder(name: 'Work', color: _red);
      final counts = <List<int>>[];
      final watching = journal
          .watchFolders()
          .map((all) => [for (final folder in all) folder.entryCount])
          .listen(counts.add);
      addTearDown(watching.cancel);
      await pumpEventQueue();

      final id = await save(_entry('Tea', folderId: travel));
      await pumpEventQueue();
      await save(_entry('Note', kind: EntryKind.quickNote, folderId: travel));
      await pumpEventQueue();
      await journal.saveEntry(id, _entry('Tea', folderId: work));
      await pumpEventQueue();
      await journal.saveEntry(id, _entry('Tea'));
      await pumpEventQueue();
      await journal.saveEntry(id, _entry('Tea', folderId: work));
      await pumpEventQueue();
      await journal.deleteEntry(id);
      await pumpEventQueue();

      expect(counts, [
        [0, 0],
        [1, 0],
        [2, 0],
        [1, 1],
        [1, 0],
        [1, 1],
        [1, 0],
      ]);
    });

    test('leave their entries alone when they are deleted', () async {
      final travel = await journal.createFolder(name: 'Travel', color: _blue);
      final id = await save(_entry('Tea', folderId: travel));
      final before = await row('entries', id);
      await journal.deleteFolder(travel);

      expect(await folderCounts(), isEmpty);
      final tombstone = await row('folders', travel);
      expect(tombstone['name'], '');
      expect(tombstone['deleted_hlc'], tombstone['updated_hlc']);
      expect(tombstone['deleted_hlc'], isNotNull);

      expect(await row('entries', id), before);
      expect((await journal.readEntry(id))!.content.folderId, isNull);
      final item = (await watchAll().first).single;
      expect(item.folderName, isNull);
      expect(item.folderColor, isNull);
    });

    test('have different names', () async {
      final travel = await journal.createFolder(name: 'Travel', color: _blue);
      final work = await journal.createFolder(name: 'Work', color: _blue);
      final before = await outbox();

      for (final change in [
        () => journal.createFolder(name: 'travel ', color: _red),
        () => journal.changeFolder(work, name: 'TRAVEL', color: _red),
      ]) {
        await expectLater(change(), throwsA(isA<NameTaken>()));
      }
      await expectLater(
        journal.createFolder(name: '  ', color: _red),
        throwsArgumentError,
      );
      expect(await outbox(), before);

      // Its own name in capitals is fine, and so is that of a deleted one.
      await journal.changeFolder(travel, name: 'TRAVEL', color: _blue);
      await journal.deleteFolder(travel);
      await journal.createFolder(name: 'Travel', color: _red);
      expect((await folderCounts()).keys, unorderedEquals(['Work', 'Travel']));
    });
  });

  group('tags', () {
    test('are made the first time their name is used', () async {
      final sea = await journal.tagNamed(' Deep Sea ');

      expect(await row('tags', sea), {
        'id': sea,
        'name': 'Deep Sea',
        'name_key': 'deep sea',
        'created_at': clock.millisecondsSinceEpoch,
        'updated_hlc': isA<String>(),
        'deleted_hlc': null,
        'merged_into': null,
      });
      expect(await journal.tagNamed('deep sea'), sea);
      expect(await journal.tagNamed('DEEP SEA  '), sea);
      expect(await journal.tagNamed('sea'), isNot(sea));
      expect(await tagCounts(), {'Deep Sea': 0, 'sea': 0});
      await expectLater(journal.tagNamed(' '), throwsArgumentError);
    });

    test('can be made together with an entry that has them', () async {
      final sea = await journal.tagNamed('Sea');
      const names = {'a': ' Deep Water ', 'b': 'SEA', 'c': 'on no entry'};
      final tea = _entry('Tea', tagIds: ['a', 'b', sea]);
      final id = newRecordId();
      await journal.saveEntry(id, tea, newTags: names);

      // The name of b was taken, so the entry got the tag that has it.
      expect((await journal.readEntry(id))!.content.tagIds, ['a', sea]);
      expect(await tagCounts(), {'Deep Water': 1, 'Sea': 1});
      final waiting = await outbox();
      expect([for (final row in waiting) row['record_id']], [sea, 'a', id]);

      await journal.saveEntry(id, tea, newTags: names);
      expect(await outbox(), waiting, reason: 'nothing has changed');
    });

    test('are not made again after they were deleted', () async {
      const names = {'a': 'sea'};
      final id = await save(_entry('Tea'));
      await journal.saveEntry(id, _entry('Tea', tagIds: ['a']), newTags: names);
      await journal.deleteTag('a');
      await journal.saveEntry(id, _entry('Rum', tagIds: ['a']), newTags: names);

      expect(await titles(), ['Rum']);
      expect(await tagCounts(), isEmpty);
    });

    test('can not share a name, whatever writes them', () async {
      await journal.tagNamed('sea');

      await expectLater(
        database.customStatement(
          'INSERT INTO tags (id, name, name_key, created_at, updated_hlc) '
          "VALUES ('x', 'Sea', 'sea', 0, '')",
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test(
      'count the entries that have them, right after every change',
      () async {
        final sea = await journal.tagNamed('sea');
        final wind = await journal.tagNamed('wind');
        final counts = <List<int>>[];
        final watching = journal
            .watchTags()
            .map((all) => [for (final tag in all) tag.entryCount])
            .listen(counts.add);
        addTearDown(watching.cancel);
        await pumpEventQueue();

        final id = await save(_entry('Tea', tagIds: [sea, wind]));
        await pumpEventQueue();
        await save(_entry('Coffee', tagIds: [wind]));
        await pumpEventQueue();
        await journal.saveEntry(id, _entry('Tea', tagIds: [sea]));
        await pumpEventQueue();
        await journal.deleteEntry(id);
        await pumpEventQueue();

        expect(counts, [
          [0, 0],
          [1, 1],
          [1, 2],
          [1, 1],
          [0, 1],
        ]);
      },
    );

    test('are rebuilt from the entry, which has each only once', () async {
      final sea = await journal.tagNamed('sea');
      final wind = await journal.tagNamed('wind');
      final id = await save(_entry('Tea', tagIds: [sea, sea]));
      expect(await sql('SELECT * FROM entry_tags'), [
        {'entry_id': id, 'tag_id': sea},
      ]);

      await journal.saveEntry(id, _entry('Tea', tagIds: [wind, sea, wind]));
      expect(
        await sql('SELECT * FROM entry_tags'),
        unorderedEquals([
          {'entry_id': id, 'tag_id': sea},
          {'entry_id': id, 'tag_id': wind},
        ]),
      );

      await database.customStatement('DELETE FROM entries');
      expect(await sql('SELECT * FROM entry_tags'), isEmpty);
    });

    test('can be renamed, but not to one that is there', () async {
      final sea = await journal.tagNamed('sea');
      await journal.tagNamed('wind');
      final id = await save(_entry('Tea', tagIds: [sea]));

      await expectLater(
        journal.renameTag(sea, 'Wind'),
        throwsA(isA<NameTaken>()),
      );
      await journal.renameTag(sea, 'Ocean');

      expect(await tagCounts(), {'Ocean': 1, 'wind': 0});
      expect(await row('tags', sea), containsPair('name_key', 'ocean'));
      expect((await journal.readEntry(id))!.content.tagIds, [sea]);
      expect(await journal.tagNamed('sea'), isNot(sea));
    });

    test('leave their entries alone when they are deleted', () async {
      final sea = await journal.tagNamed('sea');
      final wind = await journal.tagNamed('wind');
      final id = await save(_entry('Tea', tagIds: [sea, wind]));
      final before = await row('entries', id);
      await journal.deleteTag(sea);

      expect(await tagCounts(), {'wind': 1});
      final tombstone = await row('tags', sea);
      expect((tombstone['name'], tombstone['name_key']), ('', ''));
      expect(tombstone['deleted_hlc'], tombstone['updated_hlc']);
      expect(tombstone['deleted_hlc'], isNotNull);

      expect(await row('entries', id), before);
      expect((await journal.readEntry(id))!.content.tagIds, [wind]);
      expect((await watchAll().first).single.tagNames, ['wind']);

      // Two tombstones have the same empty name, and a new one is a new tag.
      await journal.deleteTag(wind);
      expect(await journal.tagNamed('sea'), isNot(sea));
      expect(await tagCounts(), {'sea': 0});
    });
  });

  group('search', () {
    test('knows the words of every entry, and only the latest', () async {
      final id = await save(_entry('Beach', text: 'Salt and wind'));
      await save(_entry('Office', text: 'Coffee and wind'));
      expect(await found('salt'), ['Beach']);
      expect(await found('beach'), ['Beach']);
      expect(await found('wind'), unorderedEquals(['Beach', 'Office']));

      await journal.saveEntry(id, _entry('Mountain', text: 'Snow and wind'));
      expect(await found('salt OR beach'), isEmpty);
      expect(await found('mountain'), ['Mountain']);
      expect(await found('snow'), ['Mountain']);
    });

    test('ignores accents and capitals', () async {
      await save(_entry('Piña colada', text: 'Ở quê'));

      expect(await found('PINA'), ['Piña colada']);
      expect(await found('o que'), ['Piña colada']);
    });
  });

  group('every change', () {
    // Each way there is to change something, on records that are there already.
    late String entry;
    late String folder;
    late String tag;
    late Map<String, (String, String Function(), Future<void> Function())> all;

    setUp(() async {
      folder = await journal.createFolder(name: 'Travel', color: _blue);
      tag = await journal.tagNamed('sea');
      entry = await save(_entry('Tea', text: 'Green', folderId: folder));
      final fresh = newRecordId();
      late String freshFolder;
      late String freshTag;
      EntryContent changed(
        EntryContent Function(EntryContent content) change,
      ) => change(_entry('Tea', text: 'Green', folderId: folder));
      Future<void> save_(EntryContent content) =>
          journal.saveEntry(entry, content);
      all = {
        'a new entry': (
          'entry',
          () => fresh,
          () => journal.saveEntry(fresh, _entry('New')),
        ),
        'a new quick note': (
          'entry',
          () => fresh,
          () => journal.saveEntry(
            fresh,
            _entry('New', kind: EntryKind.quickNote),
          ),
        ),
        'a title': (
          'entry',
          () => entry,
          () => save_(changed((content) => content.copyWith(title: 'Coffee'))),
        ),
        'a text': (
          'entry',
          () => entry,
          () => save_(changed((it) => it.copyWith(body: _body('Black')))),
        ),
        'a date': (
          'entry',
          () => entry,
          () => save_(changed((it) => it.copyWith(day: const Day(2020, 1, 1)))),
        ),
        'a time': (
          'entry',
          () => entry,
          () => save_(
            changed((it) => it.copyWith(time: () => const ClockTime(1, 2))),
          ),
        ),
        'a mood': (
          'entry',
          () => entry,
          () => save_(changed((it) => it.copyWith(mood: () => Mood.happy))),
        ),
        'taking an entry out of its folder': (
          'entry',
          () => entry,
          () => save_(changed((it) => it.copyWith(folderId: () => null))),
        ),
        'adding a tag': (
          'entry',
          () => entry,
          () => save_(changed((it) => it.copyWith(tagIds: [tag]))),
        ),
        'adding a new tag': (
          'entry',
          () => entry,
          () => journal.saveEntry(
            entry,
            changed((it) => it.copyWith(tagIds: [tag, 'new'])),
            newTags: {'new': 'rain'},
          ),
        ),
        'taking a tag off': (
          'entry',
          () => entry,
          () => save_(changed((it) => it)),
        ),
        'deleting an entry': (
          'entry',
          () => entry,
          () => journal.deleteEntry(entry),
        ),
        'a new folder': (
          'folder',
          () => freshFolder,
          () async => freshFolder = await journal.createFolder(
            name: 'Work',
            color: _red,
          ),
        ),
        "a folder's name": (
          'folder',
          () => folder,
          () => journal.changeFolder(folder, name: 'Trips', color: _blue),
        ),
        "a folder's color": (
          'folder',
          () => folder,
          () => journal.changeFolder(folder, name: 'Trips', color: _red),
        ),
        'deleting a folder': (
          'folder',
          () => folder,
          () => journal.deleteFolder(folder),
        ),
        'a new tag': (
          'tag',
          () => freshTag,
          () async => freshTag = await journal.tagNamed('wind'),
        ),
        "a tag's name": ('tag', () => tag, () => journal.renameTag(tag, 'Sea')),
        'deleting a tag': ('tag', () => tag, () => journal.deleteTag(tag)),
      };
    });

    test('gets a newer stamp and a row in the outbox', () async {
      const tables = {'entry': 'entries', 'folder': 'folders', 'tag': 'tags'};
      const json = {'tag_ids', 'body_delta', 'extras', 'made_from'};
      final device = await database.readMeta('device_id');
      var lastStamp = (await outbox()).fold('', (last, row) {
        final record = jsonDecode('${row['payload']}') as Map<String, Object?>;
        return '${record['updated_hlc']}'.compareTo(last) > 0
            ? '${record['updated_hlc']}'
            : last;
      });
      var lastSeq = (await outbox()).last['seq']! as int;

      for (final MapEntry(key: what, value: (type, id, change))
          in all.entries) {
        // The clock stands still for some, goes back, and on.
        clock = clock.add(Duration(seconds: what.length % 3 - 1));
        await change();

        final stored = await row(tables[type]!, id());
        final stamp = '${stored['updated_hlc']}';
        expect(stamp.compareTo(lastStamp), isPositive, reason: what);
        // A tick is not from the clock, and says who has the file open.
        final Hlc(:counter, deviceId: by) = Hlc.parse(stamp);
        expect(by, counter == 0 ? device : database.writerId, reason: what);

        final queued = (await outbox()).last;
        expect(queued['seq'], greaterThan(lastSeq), reason: what);
        expect(queued['record_type'], type, reason: what);
        expect(queued['record_id'], id(), reason: what);
        expect(queued['written_at'], clock.millisecondsSinceEpoch);
        // All of the record, as it is stored now.
        expect(jsonDecode('${queued['payload']}'), {
          for (final MapEntry(:key, :value) in stored.entries)
            if (key != 'local_id')
              key: json.contains(key) ? jsonDecode('$value') : value,
        }, reason: what);

        lastStamp = stamp;
        lastSeq = queued['seq']! as int;
      }
    });

    test('takes the place of an older one that is waiting', () async {
      for (final title in ['T', 'Te', 'Tea!']) {
        await journal.saveEntry(entry, _entry(title));
      }

      final waiting = await outbox();
      expect(
        [for (final row in waiting) row['record_id']],
        [folder, tag, entry],
      );
      expect(jsonDecode('${waiting.last['payload']}'), {
        ...jsonDecode('${waiting.last['payload']}') as Map,
        'title': 'Tea!',
      });
    });

    test('says which versions the others know that it was made from', () async {
      Future<Object?> madeFrom() async =>
          jsonDecode('${(await row('entries', entry))['made_from']}');
      Future<Object?> stamp() async =>
          (await row('entries', entry))['updated_hlc'];
      Future<void> upload() => database.customStatement('DELETE FROM outbox');

      // Nobody has seen any of these. But the first can be a conflict copy, and
      // then the others have made the same one.
      expect(await madeFrom(), isEmpty);
      final first = await stamp();
      for (final title in ['T', 'Te', 'Tea']) {
        await journal.saveEntry(entry, _entry(title));
        expect(await madeFrom(), [first]);
      }
      await upload();
      final second = await stamp();
      // The others have that one, and never see the next.
      for (final title in ['Coffee', 'Cocoa']) {
        await journal.saveEntry(entry, _entry(title));
        expect(await madeFrom(), [second, first]);
      }
      await journal.deleteEntry(entry);
      expect(await madeFrom(), [second, first]);
      await upload();
      final gone = await stamp();
      await journal.saveEntry(entry, _entry('Tea again'));
      expect(await madeFrom(), [gone, second, first]);
    });

    test('says so for the last few of them, however many there were', () async {
      final stamps = <Object?>[];
      for (var i = 0; i < 25; i++) {
        stamps.insert(0, (await row('entries', entry))['updated_hlc']);
        await database.customStatement('DELETE FROM outbox');
        await journal.saveEntry(entry, _entry('Tea $i'));
      }
      expect(
        jsonDecode('${(await row('entries', entry))['made_from']}'),
        stamps.take(20),
      );
    });

    test('never gets the number of one that was uploaded', () async {
      final uploaded = (await outbox()).last['seq']! as int;
      await database.customStatement('DELETE FROM outbox');
      await journal.saveEntry(entry, _entry('Coffee'));

      expect((await outbox()).single['seq'], greaterThan(uploaded));
    });

    test('happens as a whole or not at all', () async {
      Future<Object> everything() async => [
        for (final table in ['entries', 'folders', 'tags', 'entry_tags'])
          await sql('SELECT * FROM $table'),
        await sql('SELECT * FROM meta ORDER BY key'),
      ];
      final before = '${await everything()}';
      await database.customStatement('ALTER TABLE outbox RENAME TO gone');

      for (final MapEntry(key: what, value: (_, _, change)) in all.entries) {
        if (what == 'taking a tag off') continue; // Changes nothing by itself.
        await expectLater(change(), throwsA(isA<Exception>()), reason: what);
        expect('${await everything()}', before, reason: what);
      }
    });
  });

  group('on disk', () {
    late Directory folder;
    late File file;
    final key = Uint8List.fromList(List.generate(32, (i) => i * 3 % 256));

    Future<JournalDatabase> open() async {
      final database = await JournalDatabase.open(file, key: key);
      addTearDown(database.close);
      return database;
    }

    setUp(() async {
      folder = await Directory.systemTemp.createTemp('privatium_journal_');
      file = File('${folder.path}/journal.db');
    });
    tearDown(() => folder.delete(recursive: true));

    test(
      'goes on counting from the last stamp, whatever the clock says',
      () async {
        final id = newRecordId();
        final stamps = <String>[];
        final devices = <String>{};
        for (final hours in [5, 3, 0]) {
          final database = await open();
          await Journal(
            database,
            now: () => clock.add(Duration(hours: hours)),
          ).saveEntry(id, _entry('$hours'));
          stamps.add((await database.readMeta('last_hlc'))!);
          devices.add((await database.readMeta('device_id'))!);
          await database.close();
        }

        expect(devices, hasLength(1));
        expect(stamps.toSet(), hasLength(3));
        expect([...stamps]..sort(), stamps);
      },
    );

    test('takes no new work while it is being closed', () async {
      final database = await open();
      final closing = database.close();
      for (final work in [
        () => database.change(() => Journal(database).tagNamed('Late')),
        () => database.read(() => database.readMeta('device_id')),
        () => database.writeMeta('late', 'yes'),
        () => database.deleteMeta('device_id'),
      ]) {
        await expectLater(work(), throwsStateError);
      }
      await closing;
      final again = await open();
      expect(await again.readMeta('late'), isNull);
      expect(await again.readMeta('device_id'), isNotNull);
      expect(await again.select(again.tags).get(), isEmpty);
    });

    test('keeps settings that were being written when it was closed', () async {
      var database = await open();
      const names = ['one', 'two', 'three'];
      final saving = [for (final name in names) database.writeMeta(name, 'on')];
      await database.close();
      await Future.wait(saving);

      database = await open();
      for (final name in names) {
        expect(await database.readMeta(name), 'on');
      }
    });

    test('keeps a change that was being written when it was closed', () async {
      final database = await open();
      final journal = Journal(database);
      final ids = [for (var i = 0; i < 5; i++) newRecordId()];
      final saving = [
        for (final id in ids)
          journal.saveEntry(id, _entry(id, text: 'x' * 9999)),
      ];
      await database.close();
      await Future.wait(saving);

      final again = Journal(await open());
      for (final id in ids) {
        expect((await again.readEntry(id))!.content.title, id);
      }
    });

    test(
      'says so when there is no room left, and goes on when there is',
      () async {
        final database = await open();
        final journal = Journal(database);
        final id = newRecordId();
        await journal.saveEntry(id, _entry('short'));
        final pages = (await database.customSelect('PRAGMA page_count').get())
            .single
            .data
            .values
            .single!;
        await database.customSelect('PRAGMA max_page_count = $pages').get();

        final long = _entry('long', text: 'a lot of words ' * 10000);
        await expectLater(
          journal.saveEntry(id, long),
          throwsA(isA<JournalUnavailable>()),
        );
        expect((await journal.readEntry(id))!.content.title, 'short');

        await database.customSelect('PRAGMA max_page_count = 100000').get();
        await journal.saveEntry(id, long);
        expect((await journal.readEntry(id))!.content.title, 'long');
      },
    );
  });
}
