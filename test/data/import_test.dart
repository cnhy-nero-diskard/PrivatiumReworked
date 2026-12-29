import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_filter.dart';
import 'package:privatium/data/ids.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/data/records.dart';
import 'package:privatium/imports/diaro_csv.dart';
import 'package:privatium/sync/hlc.dart';

const _red = 0xd81b60;
const _blue = 0x1e88e5;
const _colors = [_red, _blue];
const _day = Day(2025, 6, 8);
const _nine = ClockTime(21, 0);

ImportedJournal _from(
  List<ImportedEntry> entries, {
  EntrySource source = EntrySource.diaro,
  Map<String, int> folderColors = const {},
}) => ImportedJournal(
  source: source,
  entries: entries,
  folderColors: folderColors,
);

ImportedEntry _entry(
  String ref, {
  Day day = _day,
  ClockTime? time = _nine,
  String title = 'A walk',
  String text = 'By the river.',
  Mood? mood,
  String? folder,
  List<String> tags = const [],
}) => ImportedEntry(
  ref: ref,
  day: day,
  time: time,
  title: title,
  text: text,
  mood: mood,
  folder: folder,
  tags: tags,
);

/// One that the old Privatium had from Diaro: without a time, and from UTC+8 on
/// the day before.
ImportedEntry _oldEntry(
  String ref, {
  Day day = const Day(2025, 6, 7),
  String title = 'A walk',
  String text = 'By the river.',
}) => ImportedEntry(
  ref: ref,
  day: day,
  title: title,
  text: text,
  createdAt: DateTime.utc(day.year, day.month, day.day),
  wasFromDiaro: true,
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late JournalDatabase database;
  late Journal journal;
  final clock = DateTime.utc(2026, 12, 27, 9);

  setUp(() {
    database = JournalDatabase(NativeDatabase.memory());
    journal = Journal(database, now: () => clock);
  });
  tearDown(() => database.close());

  Future<int> add(
    ImportedJournal imported, {
    Set<ImportedEntry> chosen = const {},
  }) async {
    final result = await journal.addImported(
      imported,
      agreed: await journal.planImport(imported),
      chosen: chosen,
      colors: _colors,
    );
    return result.added!.length;
  }

  Future<List<ImportedEntry>> newIn(ImportedJournal imported) async =>
      (await journal.planImport(imported)).missing;
  Future<List<EntryRow>> rows() => database.select(database.entries).get();
  Future<EntryRow> row() async => (await rows()).single;
  Future<List<OutboxRow>> outbox() => database.select(database.outbox).get();
  Future<List<EntryListItem>> list([
    EntryFilter filter = const EntryFilter(),
  ]) => journal.watchEntries(filter, limit: 100).first;

  test('an entry is written with all that is known about it', () async {
    final written = DateTime.utc(2025, 6, 9, 1, 2, 3);
    final added = await add(
      _from([
        ImportedEntry(
          ref: 'abc',
          kind: EntryKind.quickNote,
          day: _day,
          time: _nine,
          title: 'A walk',
          text: 'By the river.\nIt was “cold”.',
          mood: Mood.happy,
          folder: 'Outside',
          tags: const ['cold', 'river'],
          createdAt: written,
          extras: const {
            'mood': 'Happy',
            'location': {'title': 'Manila'},
          },
        ),
      ]),
    );

    expect(added, 1);
    final entry = await row();
    expect(entry.kind, EntryKind.quickNote);
    expect(entry.entryDate, _day);
    expect(entry.entryTime, _nine);
    expect(entry.title, 'A walk');
    expect(entry.bodyText, 'By the river.\nIt was “cold”.');
    expect(jsonDecode(entry.bodyDelta), [
      {'insert': 'By the river.\nIt was “cold”.\n'},
    ]);
    expect(entry.mood, Mood.happy);
    expect(entry.createdAt, written);
    expect(entry.source, EntrySource.diaro);
    expect(entry.sourceRef, 'abc');
    expect(entry.deletedHlc, isNull);
    expect(jsonDecode(entry.extras), {
      'mood': 'Happy',
      'location': {'title': 'Manila'},
    });

    final shown = (await list()).single;
    expect(shown.folderName, 'Outside');
    expect(shown.tagNames, ['cold', 'river']);
  });

  test('without any text, the body is what the editor makes of none', () async {
    await add(_from([_entry('a', text: '')]));
    expect((await row()).bodyDelta, EntryBody.empty.delta);
  });

  test('what was written down at an unknown time counts from now', () async {
    await add(_from([_entry('a')]));
    expect((await row()).createdAt, clock);
  });

  test('imported entries can be searched and filtered', () async {
    await add(
      _from([
        _entry('a', tags: ['river']),
        _entry('b', title: 'Rain', text: 'All day.'),
      ]),
    );
    final found = await list(const EntryFilter(words: 'riv'));
    expect(found.single.source, EntrySource.diaro);
    final tag = (await journal.watchTags().first).single;
    expect(tag.entryCount, 1);
    expect(await list(EntryFilter(tagIds: {tag.tag.id})), hasLength(1));
  });

  test('every record waits to be synced, with stamps that go up', () async {
    await journal.createFolder(name: 'Mine', color: _blue);
    await add(
      _from([
        _entry('a', folder: 'Outside', tags: ['cold']),
        _entry('b', folder: 'Mine', title: 'Rain'),
      ]),
    );

    final waiting = await outbox();
    expect(
      [for (final row in waiting) row.recordType],
      ['folder', 'folder', 'tag', 'entry', 'entry'],
    );
    final entries = await rows();
    for (final (at, entry) in entries.indexed) {
      final record = waiting[3 + at];
      expect(record.recordId, entry.id);
      expect(jsonDecode(record.payload), entryRecord(entry));
    }
    final stamps = [
      for (final row in waiting)
        Hlc.parse((jsonDecode(row.payload) as Map)['updated_hlc'] as String),
    ];
    expect({...stamps}, hasLength(5));
    expect([...stamps]..sort(), stamps);

    // And so does the next change.
    await journal.createFolder(name: 'Later', color: _blue);
    final last = jsonDecode((await outbox()).last.payload) as Map;
    expect(
      Hlc.parse(last['updated_hlc'] as String).compareTo(stamps.last),
      isPositive,
    );
  });

  test('a thousand entries are all added, in one go', () async {
    final many = _from([
      for (var number = 0; number < 1000; number++)
        _entry('$number', title: 'Entry $number', tags: ['t${number % 7}']),
    ]);
    expect(await add(many), 1000);
    expect(await rows(), hasLength(1000));
    expect(await outbox(), hasLength(1007));
    expect({for (final row in await rows()) row.updatedHlc}, hasLength(1000));
    expect(await add(many), 0);
  });

  test('if one entry fails, nothing is added', () async {
    await database.customStatement(
      'CREATE TRIGGER full BEFORE INSERT ON entries '
      "WHEN new.source_ref = '450' BEGIN SELECT RAISE(ABORT, 'full'); END",
    );
    final many = _from([
      for (var number = 0; number < 500; number++)
        _entry('$number', title: '$number', folder: 'Outside', tags: ['cold']),
    ]);
    await expectLater(add(many), throwsA(isA<JournalUnavailable>()));
    expect(await rows(), isEmpty);
    expect(await outbox(), isEmpty);
    expect(await journal.watchFolders().first, isEmpty);
    expect(await journal.watchTags().first, isEmpty);
  });

  group('folders and tags', () {
    test('are matched without looking at capitals', () async {
      final folder = await journal.createFolder(name: 'Outside', color: _blue);
      final tag = await journal.tagNamed('Cold');
      await add(
        _from([
          _entry('a', folder: 'OUTSIDE', tags: ['cold']),
          _entry('b', title: 'Rain', folder: ' outside ', tags: ['COLD']),
        ]),
      );
      for (final entry in await rows()) {
        expect(entry.folderId, folder);
        expect(entry.tagIds, [tag]);
      }
      expect(await journal.watchFolders().first, hasLength(1));
      expect(await journal.watchTags().first, hasLength(1));
    });

    test('that are missing are made, in their color or another', () async {
      await add(
        _from(
          [
            _entry('a', folder: 'Work'),
            _entry('b', title: 'b', folder: 'Home'),
            _entry('c', title: 'c', folder: 'Trips'),
          ],
          folderColors: {'Home': 0x673ab7},
        ),
      );
      final folders = await journal.watchFolders().first;
      expect(
        {for (final each in folders) each.folder.name: each.folder.color},
        {'Work': _red, 'Home': 0x673ab7, 'Trips': _red},
      );
      expect([for (final each in folders) each.entryCount], [1, 1, 1]);
    });

    test('are only made for an entry that is added', () async {
      await add(_from([_entry('a')]));
      await add(
        _from([
          _entry('a', folder: 'Work', tags: ['cold']),
        ]),
      );
      expect(await journal.watchFolders().first, isEmpty);
      expect(await journal.watchTags().first, isEmpty);
    });

    test('a tag that an entry has twice counts once', () async {
      await add(
        _from([
          _entry('a', tags: ['cold', 'Cold', 'river']),
        ]),
      );
      expect((await row()).tagIds, hasLength(2));
    });

    test('get new ids after they were deleted', () async {
      await add(
        _from([
          _entry('a', folder: 'Work', tags: ['cold']),
        ]),
      );
      final old = await row();
      await journal.deleteFolder(old.folderId!);
      await journal.deleteTag(old.tagIds.single);

      await add(
        _from([
          _entry('b', title: 'Rain', folder: 'Work', tags: ['cold']),
        ]),
      );
      final shown = {for (final entry in await list()) entry.title: entry};
      expect(shown['Rain']!.folderName, 'Work');
      expect(shown['Rain']!.tagNames, ['cold']);
      // The deleted ones don't come back for the entry that had them.
      expect(shown['A walk']!.folderName, isNull);
      expect(shown['A walk']!.tagNames, isEmpty);
    });
  });

  group('importing again', () {
    test('adds nothing, not even to the outbox', () async {
      final imported = _from([
        _entry('a', folder: 'Work', tags: ['cold']),
        _entry('b', title: 'Rain'),
      ]);
      expect(await newIn(imported), hasLength(2));
      expect(await add(imported), 2);
      final before = ['${await rows()}', '${await outbox()}'];

      expect(await newIn(imported), isEmpty);
      expect(await add(imported), 0);
      expect(['${await rows()}', '${await outbox()}'], before);
    });

    test('looking for what is new changes nothing', () async {
      await newIn(_from([_entry('a', folder: 'Work')]));
      expect(await rows(), isEmpty);
      expect(await outbox(), isEmpty);
      expect(await journal.watchFolders().first, isEmpty);
    });

    test('adds only what is new since', () async {
      await add(_from([_entry('a')]));
      final later = _from([_entry('a'), _entry('b', title: 'Rain')]);
      expect((await newIn(later)).single.ref, 'b');
      expect(await add(later), 1);
    });

    test('leaves an entry alone that was changed since', () async {
      await add(_from([_entry('a')]));
      final id = (await row()).id;
      final content = (await journal.readEntry(id))!.content;
      await journal.saveEntry(id, content.copyWith(title: 'A long walk'));
      expect(await add(_from([_entry('a')])), 0);
      expect((await row()).title, 'A long walk');
    });

    test("doesn't bring back an entry that was deleted since", () async {
      await add(_from([_entry('a')]));
      await journal.deleteEntry((await row()).id);
      expect(await add(_from([_entry('a')])), 0);
      expect((await row()).deletedHlc, isNotNull);
    });

    test('the same row twice in one file is one entry', () async {
      expect(await add(_from([_entry('a'), _entry('a')])), 1);
    });
  });

  test('the same import gives the same ids on every device', () async {
    final imported = _from([
      _entry('0a1b', folder: 'Work', tags: ['cold']),
    ]);
    await add(imported);
    final here = await row();

    final elsewhere = JournalDatabase(NativeDatabase.memory());
    addTearDown(elsewhere.close);
    final other = Journal(elsewhere);
    await other.addImported(
      imported,
      agreed: await other.planImport(imported),
      colors: _colors,
    );
    final there = await elsewhere.select(elsewhere.entries).getSingle();

    expect(there.id, here.id);
    expect(there.folderId, here.folderId);
    expect(there.tagIds, here.tagIds);
    // Written out, as another version of the app must get the same ones.
    expect(here.id, '454ba87e-33e0-8d92-9a49-9f8fdfcb39e7');
    expect(here.folderId, 'ab7e4816-8a62-8a68-a596-983c1fa4c134');
    expect(here.tagIds, ['b0cd480f-6393-86ce-96da-0d0567956a6b']);
  });

  group('an entry that came some other way', () {
    test('is known by its words, day and time', () async {
      await add(_from([_entry('csv:1')]));
      expect(await add(_from([_entry('a')])), 0);
      expect(await add(_from([_entry('b', text: 'By the sea.')])), 1);
      expect(await add(_from([_entry('c', title: 'A run')])), 1);
      expect(await add(_from([_entry('d', day: _day.next)])), 1);
      expect(await add(_from([_entry('e', time: null)])), 1);
    });

    test('is known if it was written in the app', () async {
      await journal.saveEntry(
        'mine',
        EntryContent(
          kind: EntryKind.entry,
          day: _day,
          time: _nine,
          title: 'A walk',
          body: EntryBody.plain('By the river.'),
        ),
      );
      expect(await add(_from([_entry('a')])), 0);
    });

    test('leaves a tombstone, and stays away when that one changes', () async {
      await add(_from([_entry('csv:1')]));
      final other = await row();
      final backup = _from([
        _entry('a', mood: Mood.happy, tags: ['river']),
      ]);
      expect(await newIn(backup), isEmpty);
      expect(await rows(), hasLength(1));
      expect(await add(backup), 0);

      final tombstone = (await rows()).last;
      expect(tombstone.id, importedRecordId('diaro a'));
      expect((tombstone.source, tombstone.sourceRef), (EntrySource.diaro, 'a'));
      expect((tombstone.title, tombstone.bodyText), ('', ''));
      expect(tombstone.tagIds, isEmpty);
      expect(await journal.watchTags().first, isEmpty);
      expect(await list(), hasLength(1));
      expect(
        jsonDecode((await outbox()).last.payload),
        containsPair('deleted_hlc', tombstone.deletedHlc),
      );
      // It must not delete the entry where that was imported after all.
      expect(tombstone.updatedHlc, tombstone.deletedHlc);
      expect(tombstone.updatedHlc.compareTo(other.updatedHlc), isNegative);
      expect(Hlc.parse(tombstone.updatedHlc).milliseconds, 0);

      await journal.saveEntry(
        other.id,
        EntryContent(
          kind: EntryKind.entry,
          day: _day,
          title: 'A run',
          body: EntryBody.plain('By the sea.'),
        ),
      );
      expect(await add(backup), 0);
      await journal.deleteEntry(other.id);
      expect(await add(backup), 0);
      expect(await list(), isEmpty);
    });

    test('is new if the other one was deleted before', () async {
      await add(_from([_entry('csv:1')]));
      await journal.deleteEntry((await row()).id);
      expect(await add(_from([_entry('a')])), 1);
    });

    test('is never taken for another when neither has any words', () async {
      ImportedEntry mood(String ref, Mood mood, {ClockTime? time}) =>
          _entry(ref, time: time, title: '', text: '', mood: mood);
      await add(_from([mood('a', Mood.sad)]));
      expect(await add(_from([mood('b', Mood.happy)])), 1);

      // Unless Diaro has both from the same minute.
      await add(_from([mood('c', Mood.sad, time: _nine)]));
      expect(await add(_from([mood('d', Mood.sad, time: _nine)])), 0);
      final later = mood('e', Mood.sad, time: const ClockTime(21, 1));
      expect(await add(_from([later])), 1);
    });
  });

  group('what the old Privatium had from Diaro', () {
    const old = EntrySource.privatium;

    test(
      'is known after a Diaro import, on its day or the day before',
      () async {
        await add(_from([_entry('a')]));
        expect(await add(_from([_oldEntry('1')], source: old)), 0);
        expect(await add(_from([_oldEntry('2', day: _day)], source: old)), 0);
        expect(
          await add(_from([_oldEntry('3', day: _day.next)], source: old)),
          1,
        );
      },
    );

    test('is known however many spaces and line breaks it has', () async {
      final spaced = _entry('a', title: 'A  walk', text: ' By\n\nthe river. ');
      await add(_from([spaced]));
      expect(await add(_from([_oldEntry('1')], source: old)), 0);
      expect(
        await add(_from([_oldEntry('2', text: 'By the rivers.')], source: old)),
        1,
      );
    });

    test('is known without any words, such as when it had a photo', () async {
      final photo = _oldEntry('1', title: '', text: '');
      expect(await newIn(_from([photo], source: old)), hasLength(1));
      await add(_from([_entry('a', title: '', text: '', mood: Mood.sad)]));
      expect(await add(_from([photo], source: old)), 0);
    });

    test('is not the same as a mood without any words in the app', () async {
      await journal.saveEntry(
        'mine',
        const EntryContent(
          kind: EntryKind.quickNote,
          day: _day,
          mood: Mood.happy,
        ),
      );
      final photo = _oldEntry('1', title: '', text: '');
      expect(await add(_from([photo], source: old)), 1);
    });

    test('is known by its title if its text was lost', () async {
      await add(
        _from([
          _entry('a'),
          _entry('b', title: ''),
          _entry('c', title: '', text: 'By the sea.'),
        ]),
      );
      final entries = [
        _oldEntry('1', text: ''),
        _oldEntry('2', title: '', text: ''),
        // The old Privatium can have them another time, with their texts.
        _oldEntry('3'),
        _oldEntry('4', title: 'A run', text: ''),
        _oldEntry('5', day: _day.next, text: ''),
      ];
      final missing = await newIn(_from(entries, source: old));
      expect([for (final entry in missing) entry.ref], ['4', '5']);
    });

    group('and says the same day after day', () {
      const first = Day(2025, 6, 6);
      const second = Day(2025, 6, 7);
      const third = Day(2025, 6, 8);
      List<ImportedEntry> diaro(List<Day> days) => [
        for (final day in days) _entry('$day', day: day),
      ];
      List<ImportedEntry> oldOnes(List<Day> days) => [
        for (final day in days) _oldEntry('$day', day: day),
      ];
      Future<List<Day>> missing(ImportedJournal imported) async => [
        for (final entry in await newIn(imported)) entry.day,
      ];

      test('is known on each, also if all were moved', () async {
        await add(_from(diaro([second, third])));
        for (final days in [
          [first, second],
          [second, first],
          [second, third],
          [first, third],
        ]) {
          expect(await missing(_from(oldOnes(days), source: old)), isEmpty);
        }
      });

      test('is known on each by a Diaro import that comes later', () async {
        await add(_from(oldOnes([first, second]), source: old));
        for (final days in [
          [second, third],
          [third, second],
          [first, second],
          [first, third],
        ]) {
          expect(await missing(_from(diaro(days))), isEmpty);
        }
      });

      test("doesn't hide what is only there on one of them", () async {
        await add(_from(oldOnes([second]), source: old));
        expect(await missing(_from(diaro([second, third]))), [third]);
        expect(await missing(_from(diaro([third, second]))), [third]);
        expect(await missing(_from(diaro([third]))), isEmpty);
      });

      test('nor does it after a Diaro import', () async {
        await add(_from(diaro([third])));
        expect(await missing(_from(oldOnes([second, third]), source: old)), [
          second,
        ]);
      });

      test('is known each time if the old one has it twice a day', () async {
        await add(_from(diaro([second])));
        final twice = [_oldEntry('1', day: first), _oldEntry('2', day: first)];
        expect(await missing(_from(twice, source: old)), isEmpty);
      });

      test('is known by one of two with other times', () async {
        await add(_from(oldOnes([second]), source: old));
        final twice = [
          _entry('a', day: second),
          _entry('b', day: second, time: const ClockTime(9, 0)),
        ];
        final missing = await newIn(_from(twice));
        expect([for (final entry in missing) entry.ref], ['b']);
      });
    });

    test('is known by a Diaro import that comes later', () async {
      await add(_from([_oldEntry('1')], source: old));
      expect(await add(_from([_entry('a')])), 0);
      expect(await add(_from([_entry('b', day: _day.next)])), 1);
    });

    test('is not the same as what was written in the old Privatium', () async {
      await add(_from([_entry('a')]));
      final own = _entry('1', time: null);
      expect(await add(_from([own], source: old)), 1);
    });
  });

  /// Writes an entry in the app, on the day of the imported ones.
  Future<void> write(String id, {String title = 'A walk', String text = ''}) =>
      journal.saveEntry(
        id,
        EntryContent(
          kind: EntryKind.entry,
          day: _day,
          time: _nine,
          title: title,
          body: EntryBody.plain(text),
        ),
      );

  group('only what someone has agreed to is added:', () {
    test('not what is new since they were asked', () async {
      await write('mine', text: 'By the river.');
      final imported = _from([_entry('a', folder: 'Work')]);
      final agreed = await journal.planImport(imported);
      expect(agreed.missing, isEmpty);
      expect(agreed.same, hasLength(1));
      await journal.deleteEntry('mine');
      final before = ['${await rows()}', '${await outbox()}'];

      final (:plan, :added) = await journal.addImported(
        imported,
        agreed: agreed,
        colors: _colors,
      );
      expect(added, isNull);
      expect(plan.missing, imported.entries);
      expect(['${await rows()}', '${await outbox()}'], before);
      expect(await journal.watchFolders().first, isEmpty);

      final again = await journal.addImported(
        imported,
        agreed: plan,
        colors: _colors,
      );
      expect(again.added, imported.entries);
      expect(await list(), hasLength(1));
    });

    test('nor what came some other way since', () async {
      final imported = _from([_entry('a'), _entry('b', title: 'Rain')]);
      final agreed = await journal.planImport(imported);
      await write('mine', text: 'By the river.');
      final (:plan, :added) = await journal.addImported(
        imported,
        agreed: agreed,
        colors: _colors,
      );
      expect(added, isNull);
      expect([for (final entry in plan.missing) entry.ref], ['b']);
      expect(await rows(), hasLength(1));
    });
  });

  group('spaces between words', () {
    test('count, but not how many there are', () async {
      await write('mine', text: 'now here');
      for (final text in ['nowhere', 'no where', 'n o w h e r e']) {
        expect(await newIn(_from([_entry('a', text: text)])), hasLength(1));
      }
      for (final text in ['now\nhere', 'now\n\n  here', ' now\u00a0here ']) {
        expect(await newIn(_from([_entry('a', text: text)])), isEmpty);
      }
    });

    test('count for what the old Privatium had from Diaro too', () async {
      await add(_from([_entry('a', text: 'now here')]));
      final old = [_oldEntry('1', text: 'nowhere')];
      expect(
        await newIn(_from(old, source: EntrySource.privatium)),
        hasLength(1),
      );
    });
  });

  group('one that was skipped before', () {
    /// As it is after an import that has taken "nowhere" for "now here".
    Future<ImportedJournal> skipped() async {
      final imported = _from([
        _entry('a', text: 'nowhere', folder: 'Work', tags: ['cold']),
      ]);
      await write('mine', text: 'nowhere');
      expect(await add(imported), 0);
      await write('mine', text: 'now here');
      return imported;
    }

    test('can be looked at again, and is not added by itself', () async {
      final imported = await skipped();
      final plan = await journal.planImport(imported);
      expect(plan.missing, isEmpty);
      final (:entry, :reason) = plan.unsure.single;
      expect(entry, imported.entries.single);
      expect(reason, contains('skipped before'));
      expect(reason, isNot(contains('nowhere')));
      final before = ['${await rows()}', '${await outbox()}'];
      expect(await add(imported), 0);
      expect(['${await rows()}', '${await outbox()}'], before);
    });

    test('takes the place of its tombstone once it is chosen', () async {
      final imported = await skipped();
      final tombstone = (await rows()).last;
      expect(await add(imported, chosen: {...imported.entries}), 1);
      final entry = (await rows()).last;
      expect(await rows(), hasLength(2));
      expect(entry.id, tombstone.id);
      expect((entry.bodyText, entry.deletedHlc), ('nowhere', null));
      expect(entry.madeFrom, [tombstone.updatedHlc]);
      expect(entry.tagIds, hasLength(1));
      final waiting = [
        for (final row in await outbox())
          if (row.recordId == entry.id) jsonDecode(row.payload),
      ];
      expect(waiting, [entryRecord(entry)]);
      expect((await list(const EntryFilter(words: 'nowhere'))), hasLength(1));

      final plan = await journal.planImport(imported);
      expect([plan.missing, plan.unsure], [isEmpty, isEmpty]);
    });

    test('is not brought up while another one says it', () async {
      await write('mine', text: 'By the river.');
      final imported = _from([_entry('a')]);
      await add(imported);
      expect((await journal.planImport(imported)).unsure, isEmpty);
    });

    test('nor if someone deleted it', () async {
      final imported = await skipped();
      await add(imported, chosen: {...imported.entries});
      await journal.deleteEntry((await rows()).last.id);
      expect((await journal.planImport(imported)).unsure, isEmpty);
    });
  });

  group('rows with the same words', () {
    const top = 'Date,Text,Folder,Tag,Mood,Location';
    const inA = '2026-12-28,Gym,A,x,Happy,Manila';
    const inB = '2026-12-28,Gym,B,,Sad,';
    const inC = '2026-12-28,Gym,C,,,';
    ImportedJournal csv(List<String> rows) =>
        readDiaroCsv([top, ...rows].join('\n'));

    /// What version 1.0.0 made of a file: the first row only.
    Future<void> addAsBefore(String row) async {
      final entry = csv([row]).entries.single;
      await add(
        _from([
          ImportedEntry(
            ref: entry.ref,
            day: entry.day,
            text: entry.text,
            mood: entry.mood,
            folder: entry.folder,
            tags: entry.tags,
            extras: entry.extras,
          ),
        ]),
      );
    }

    Future<List<String?>> folders() async =>
        [for (final entry in await list()) entry.folderName]..sort();

    Future<List<List<String>>> planned(List<String> rows) async {
      final plan = await journal.planImport(csv(rows));
      return [
        [for (final entry in plan.missing) entry.place],
        [for (final each in plan.unsure) each.entry.place],
      ];
    }

    test('are all kept if something else is different', () async {
      expect(await add(csv([inA, inB])), 2);
      expect(await folders(), ['A', 'B']);
      expect(
        {for (final row in await rows()) row.mood},
        {Mood.happy, Mood.sad},
      );
    });

    test('are known again, in any order', () async {
      await add(csv([inA, inB]));
      final before = ['${await rows()}', '${await outbox()}'];
      for (final rows in [
        [inA, inB],
        [inB, inA],
        [inB],
        [inA],
        [inA, inA, inB],
      ]) {
        expect(await planned(rows), [isEmpty, isEmpty], reason: '$rows');
        expect(await add(csv(rows)), 0);
      }
      expect(['${await rows()}', '${await outbox()}'], before);
      expect(await planned([inC, inB, inA]), [
        ['Row 2'],
        isEmpty,
      ]);
    });

    test('get the same ids on every device, in any order', () async {
      await add(csv([inA, inB]));
      final here = {for (final row in await rows()) row.id};
      final elsewhere = JournalDatabase(NativeDatabase.memory());
      addTearDown(elsewhere.close);
      final other = Journal(elsewhere);
      final imported = csv([inB, inA]);
      await other.addImported(
        imported,
        agreed: await other.planImport(imported),
        colors: _colors,
      );
      final there = await elsewhere.select(elsewhere.entries).get();
      expect({for (final row in there) row.id}, here);
    });

    test('are one if all of it is the same', () async {
      expect(await add(csv([inA, inA])), 1);
      // As before, so that nothing is imported twice after an update.
      expect((await row()).sourceRef, csv([inA]).entries.single.ref);
      expect(await planned(['2026-12-28,Gym, a ,"X, x",happy,Manila', inA]), [
        isEmpty,
        isEmpty,
      ]);
    });

    test('one that was only put in another folder is not new', () async {
      await add(csv([inA]));
      expect(await planned([inB]), [isEmpty, isEmpty]);
    });

    for (final rows in [
      [inA, inB],
      [inB, inA],
    ]) {
      final order = rows.first == inA ? 'first' : 'last';
      test('the one that is there from before is known, $order', () async {
        await addAsBefore(inA);
        expect(await planned(rows), [
          [rows.first == inA ? 'Row 3' : 'Row 2'],
          isEmpty,
        ]);
        expect(await add(csv(rows)), 1);
        expect(await folders(), ['A', 'B']);
        expect(await planned(rows), [isEmpty, isEmpty]);

        // Also after someone has changed it.
        final old = await entryIn(journal, 'A');
        await journal.saveEntry(old.$1, old.$2.copyWith(tagIds: const []));
        expect(await planned(rows), [isEmpty, isEmpty]);
        expect(await planned([...rows, inC]), [isEmpty, isNotEmpty]);
      });
    }

    test('are shown with their numbers if nobody can tell', () async {
      await addAsBefore(inA);
      final (id, content) = await entryIn(journal, 'A');
      await journal.saveEntry(id, content.copyWith(tagIds: const []));
      expect(await planned([inA, inB]), [
        isEmpty,
        ['Row 2', 'Row 3'],
      ]);
      final imported = csv([inA, inB]);
      final plan = await journal.planImport(imported);
      expect(plan.unsure.first.reason, contains('Row 2, Row 3'));
      expect(plan.unsure.first.reason, isNot(contains('Gym')));
      expect(await add(imported), 0);

      expect(await add(imported, chosen: {imported.entries.last}), 1);
      expect(await folders(), ['A', 'B']);
      expect(await planned([inA, inB]), [isEmpty, isEmpty]);
    });

    test('are the same as others that say it, if there are enough', () async {
      await add(
        _from([
          for (final ref in ['a', 'b'])
            ImportedEntry(ref: ref, day: const Day(2026, 12, 28), text: 'Gym'),
        ]),
      );
      expect(await planned([inA, inB]), [isEmpty, isEmpty]);
      expect(await planned([inA, inB, inC]), [isEmpty, hasLength(3)]);
    });

    test('are the same as what the old Privatium had, one each', () async {
      ImportedEntry old(String ref) =>
          _oldEntry(ref, day: const Day(2026, 12, 27), title: '', text: 'Gym');
      const source = EntrySource.privatium;
      await add(_from([old('1')], source: source));
      expect(await planned([inA]), [isEmpty, isEmpty]);
      expect(await planned([inA, inB]), [
        isEmpty,
        ['Row 2', 'Row 3'],
      ]);
      await journal.deleteEntry((await row()).id);
      await add(_from([old('2'), old('3')], source: source));
      expect(await planned([inA, inB]), [isEmpty, isEmpty]);
    });
  });
}

/// The entry that is in the folder called [folder].
Future<(String, EntryContent)> entryIn(Journal journal, String folder) async {
  final all = await journal.watchEntries(const EntryFilter(), limit: 9).first;
  final id = all.firstWhere((entry) => entry.folderName == folder).id;
  return (id, (await journal.readEntry(id))!.content);
}
