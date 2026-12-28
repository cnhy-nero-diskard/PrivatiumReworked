import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/changes.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_filter.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/data/merge.dart';
import 'package:privatium/data/records.dart';
import 'package:privatium/sync/hlc.dart';

const _a = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _b = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _c = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';

final _day = DateTime.utc(2026, 12, 28, 9);

/// The stamp of what [device] did so many [minutes] into the day.
String _at(int minutes, String device) =>
    '${Hlc(_day.add(Duration(minutes: minutes)).millisecondsSinceEpoch, 0, device)}';

EntryRecord _entry(
  String text,
  String stamp, {
  String? from,
  String title = 'Title',
  Mood? mood,
  String id = 'entry1',
}) => EntryRecord(
  EntryRow(
    localId: 0,
    id: id,
    kind: EntryKind.entry,
    entryDate: const Day(2026, 12, 28),
    title: title,
    bodyDelta: EntryBody.plain(text).delta,
    bodyText: text,
    mood: mood,
    tagIds: const [],
    createdAt: _day,
    updatedHlc: stamp,
    source: EntrySource.app,
    extras: '{}',
    baseHlc: from,
  ),
);

EntryRecord _deleted(String stamp, {String? from, String id = 'entry1'}) =>
    EntryRecord(
      _entry('', stamp, from: from, title: '', id: id).row.copyWith(
        bodyDelta: EntryBody.empty.delta,
        deletedHlc: Value(stamp),
      ),
    );

TagRecord _tag(String id, String name, String stamp) => TagRecord(
  TagRow(
    id: id,
    name: name,
    nameKey: keyOfName(name),
    createdAt: _day,
    updatedHlc: stamp,
  ),
);

FolderRecord _folder(String id, String name, String stamp, {int color = 1}) =>
    FolderRecord(
      FolderRow(
        id: id,
        name: name,
        color: color,
        sortOrder: 0,
        createdAt: _day,
        updatedHlc: stamp,
      ),
    );

Iterable<List<T>> _orders<T>(List<T> all) sync* {
  if (all.isEmpty) yield [];
  for (final (at, first) in all.indexed) {
    for (final rest in _orders([...all]..removeAt(at))) {
      yield [first, ...rest];
    }
  }
}

/// A journal that only gets what the others send.
final class _Device {
  _Device() : database = JournalDatabase(NativeDatabase.memory());

  final JournalDatabase database;
  late final changes = Changes(database, () => _day);
  late final merge = Merge(database, changes);
  late final journal = Journal(database, now: () => _day);

  Future<void> add(List<SyncRecord> versions, {bool knowsOurs = false}) async {
    for (final version in versions) {
      await database.change(() async {
        await changes.haveSeen(Hlc.parse(version.hlc));
        await merge.add(version, knowsOurs: knowsOurs);
      });
    }
  }

  /// The entries that can be seen, as "title: text".
  Future<Set<String>> shown() async => {
    for (final row in await database.select(database.entries).get())
      if (row.deletedHlc == null) '${row.title}: ${row.bodyText}',
  };

  /// All of the journal, tombstones included.
  Future<List<String>> everything() async => [
    for (final row in await database.select(database.entries).get())
      jsonEncode(entryRecord(row)),
    for (final row in await database.select(database.folders).get())
      jsonEncode(folderRecord(row)),
    for (final row in await database.select(database.tags).get())
      jsonEncode(tagRecord(row)),
  ]..sort();

  Future<List<OutboxRow>> outbox() => database.select(database.outbox).get();

  Future<Map<String, String?>> tags() async => {
    for (final row in await database.select(database.tags).get())
      row.id: row.deletedHlc == null ? row.name : row.mergedInto,
  };
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Future<_Device> having(
    List<SyncRecord> versions, {
    bool knowsOurs = false,
  }) async {
    final device = _Device();
    addTearDown(device.database.close);
    await device.add(versions, knowsOurs: knowsOurs);
    return device;
  }

  /// Checks that a device shows [shown] after getting [versions], in whichever
  /// order they come, and that nothing at all depends on that order. Then the
  /// same after it also got what the first of them had to say about it, as every
  /// device tells the others what copies it has made.
  Future<void> inAnyOrder(List<SyncRecord> versions, Set<String> shown) async {
    final said = <String, SyncRecord>{};
    final devices = <_Device>[];
    for (final order in _orders(versions)) {
      final device = await having(order);
      devices.add(device);
      expect(await device.shown(), shown);
      for (final row in await device.outbox()) {
        final sent = SyncRecord.toJson(
          row.recordType,
          jsonDecode(row.payload) as Map<String, Object?>,
        );
        final record = SyncRecord.fromJson(jsonDecode(jsonEncode(sent)));
        said['${record.id} ${record.hlc} ${jsonEncode(sent)}'] = record;
      }
    }
    for (final device in devices) {
      await device.add([...said.values]);
      expect(await device.shown(), shown);
      expect(await device.everything(), await devices.first.everything());
    }
  }

  group('entries', () {
    final first = _entry('one', _at(0, _a));

    test('a version takes the place of the one it was made from', () async {
      final second = _entry('two', _at(1, _b), from: _at(0, _a));
      final device = await having([first, second]);
      expect(await device.shown(), {'Title: two'});
      expect(await device.outbox(), isEmpty);
      // Twice changes nothing.
      final before = await device.everything();
      await device.add([first, second, first]);
      expect(await device.everything(), before);
      expect(await device.outbox(), isEmpty);
    });

    test('one that is older than what was made from it is no news', () async {
      final second = _entry('two', _at(1, _b), from: _at(0, _a));
      final device = await having([second, first]);
      expect(await device.shown(), {'Title: two'});
    });

    test('two changes at the same time keep both texts', () async {
      final here = _entry('from A', _at(5, _a), from: _at(0, _a));
      final there = _entry('from B', _at(3, _b), from: _at(0, _a));
      await inAnyOrder(
        [here, there],
        {'Title: from A', 'Title (conflict copy): from B'},
      );
    });

    test('the copy has the same id and stamp everywhere', () async {
      final device = await having([
        _entry('from A', _at(5, _a), from: _at(0, _a)),
        _entry('from B', _at(3, _b), from: _at(0, _a), mood: Mood.values.first),
      ]);
      final rows = await device.database.select(device.database.entries).get();
      final copy = rows.singleWhere((row) => row.id != 'entry1');
      // SHA-256 of "conflict entry1 <stamp of B>", as Python has it.
      expect(copy.id, 'd49f956e-f994-8f8e-8f9a-dbbc37fc1d64');
      expect(copy.updatedHlc, _at(3, _b));
      expect(copy.baseHlc, isNull);
      expect(copy.mood, Mood.values.first);
      // The others may not have it.
      final [waiting] = await device.outbox();
      expect(waiting.recordId, copy.id);
    });

    test('there is no copy when both say the same', () async {
      await inAnyOrder(
        [
          _entry('same ', _at(5, _a), title: 'Title', mood: Mood.values.first),
          _entry('same', _at(3, _b), title: ' Title ', mood: Mood.values.last),
        ],
        {'Title: same '},
      );
    });

    test('nor of one that said nothing', () async {
      await inAnyOrder(
        [
          _entry('text', _at(5, _a), from: _at(0, _a)),
          _entry(' ', _at(3, _b), from: _at(0, _a), title: ''),
        ],
        {'Title: text'},
      );
    });

    test('the later of a change and a deletion counts', () async {
      final change = _entry('changed', _at(5, _b), from: _at(0, _a));
      await inAnyOrder(
        [change, _deleted(_at(3, _a), from: _at(0, _a))],
        {'Title: changed'},
      );
      // What was written is never lost.
      await inAnyOrder(
        [change, _deleted(_at(7, _a), from: _at(0, _a))],
        {'Title (conflict copy): changed'},
      );
    });

    test('three changes at the same time keep three texts', () async {
      await inAnyOrder(
        [
          _entry('from A', _at(5, _a), from: _at(0, _a)),
          _entry('from B', _at(3, _b), from: _at(0, _a)),
          _entry('from C', _at(4, _c), from: _at(0, _a)),
        ],
        {
          'Title: from A',
          'Title (conflict copy): from B',
          'Title (conflict copy): from C',
        },
      );
    });

    test('a copy goes when someone has gone on from what it says', () async {
      final here = _entry('from A', _at(5, _a), from: _at(0, _a));
      final there = _entry('from B', _at(3, _b), from: _at(0, _a));
      // B hadn't heard from A yet, and changed its own version again.
      final later = _entry('more from B', _at(4, _b), from: _at(3, _b));
      final device = await having([here, there]);
      await device.add([later]);
      expect(await device.shown(), {
        'Title: from A',
        'Title (conflict copy): more from B',
      });
    });

    test('also if that wins', () async {
      final here = _entry('from A', _at(5, _a), from: _at(0, _a));
      final there = _entry('from B', _at(3, _b), from: _at(0, _a));
      final later = _entry('more from B', _at(8, _b), from: _at(3, _b));
      final device = await having([here, there, later]);
      expect(await device.shown(), {
        'Title: more from B',
        'Title (conflict copy): from A',
      });
    });

    test('also if only another device has it', () async {
      final here = _entry('from A', _at(5, _a), from: _at(0, _a));
      final there = _entry('from B', _at(3, _b), from: _at(0, _a));
      // B goes on before it hears from A, and that never gets sent: when it does
      // hear from A, that wins, and B's words are only in a copy.
      final b = await having([there]);
      final page = (await b.journal.readEntry('entry1'))!;
      await b.journal.saveEntry(
        'entry1',
        page.content.copyWith(body: EntryBody.plain('more from B')),
        madeFrom: page.stamp,
      );
      await b.add([here]);
      expect(await b.shown(), {
        'Title: from A',
        'Title (conflict copy): more from B',
      });

      // C made a copy of what B had sent first.
      final c = await having([here, there]);
      expect(await c.shown(), {
        'Title: from A',
        'Title (conflict copy): from B',
      });
      await c.add([
        for (final row in await b.outbox())
          SyncRecord.fromJson(
            jsonDecode(
              jsonEncode(
                SyncRecord.toJson(
                  row.recordType,
                  jsonDecode(row.payload) as Map<String, Object?>,
                ),
              ),
            ),
          ),
      ]);
      expect(await c.shown(), await b.shown());
    });

    test('but not if someone has written in it', () async {
      final here = _entry('from A', _at(5, _a), from: _at(0, _a));
      final there = _entry('from B', _at(3, _b), from: _at(0, _a));
      final device = await having([here, there]);
      final rows = await device.database.select(device.database.entries).get();
      final copy = rows.singleWhere((row) => row.id != 'entry1');
      await device.journal.saveEntry(
        copy.id,
        EntryContent(
          kind: EntryKind.entry,
          day: copy.entryDate,
          title: 'Mine now',
          body: EntryBody.plain('and longer'),
        ),
      );
      await device.add([_entry('more from B', _at(4, _b), from: _at(3, _b))]);
      expect(await device.shown(), {
        'Title: from A',
        'Mine now: and longer',
        'Title (conflict copy): more from B',
      });
    });

    test('a copy of a copy still says so once', () async {
      const title = 'Title (conflict copy)';
      final device = await having([
        _entry('from A', _at(5, _a), from: _at(0, _a), title: title),
        _entry('from B', _at(3, _b), from: _at(0, _a), title: title),
      ]);
      expect(await device.shown(), {'$title: from A', '$title: from B'});
    });

    test('someone who knows what is here is never in conflict', () async {
      final far = _entry('four', _at(4, _b), from: _at(3, _b));
      expect(await (await having([first, far])).shown(), {
        'Title: four',
        'Title (conflict copy): one',
      });
      final device = await having([first]);
      await device.add([far], knowsOurs: true);
      expect(await device.shown(), {'Title: four'});
      expect(await device.outbox(), isEmpty);
    });

    test('unless it has not been sent yet', () async {
      final device = await having([first]);
      await device.journal.saveEntry(
        'entry1',
        EntryContent(
          kind: EntryKind.entry,
          day: const Day(2026, 12, 28),
          title: 'Title',
          body: EntryBody.plain('unsent'),
        ),
      );
      await device.add([
        _entry('four', _at(4, _b), from: _at(3, _b)),
      ], knowsOurs: true);
      expect(await device.shown(), {
        'Title: four',
        'Title (conflict copy): unsent',
      });
    });

    test('a page that was open keeps what it was changing', () async {
      final device = await having([first]);
      final opened = await device.journal.readEntry('entry1');
      await device.add([_entry('from B', _at(1, _b), from: _at(0, _a))]);
      await device.journal.saveEntry(
        'entry1',
        opened!.content.copyWith(body: EntryBody.plain('typed here')),
        madeFrom: opened.stamp,
      );
      expect(await device.shown(), {
        'Title: typed here',
        'Title (conflict copy): from B',
      });
    });

    test('a version can be found by search, and the old one can not', () async {
      final device = await having([
        first,
        _entry('elephants', _at(1, _b), from: _at(0, _a)),
      ]);
      Future<int> found(String words) async {
        await device.database.customStatement(
          "INSERT INTO entries_fts (entries_fts, rank) VALUES ('integrity-check', 1)",
        );
        final all = device.journal.watchEntries(
          EntryFilter(words: words),
          limit: 10,
        );
        return (await all.first).length;
      }

      expect(await found('elephants'), 1);
      expect(await found('one'), 0);
    });
  });

  group('folders and tags', () {
    test('the newest version counts, without a copy', () async {
      await inAnyOrder([
        _tag('tag1', 'Work', _at(0, _a)),
        _tag('tag1', 'Job', _at(3, _b)),
        _tag('tag1', 'Office', _at(2, _a)),
      ], {});
      final device = await having([
        _tag('tag1', 'Job', _at(3, _b)),
        _tag('tag1', 'Work', _at(0, _a)),
      ]);
      expect(await device.tags(), {'tag1': 'Job'});
      expect(await device.outbox(), isEmpty);
    });

    test('two by the same name become one, with the lower id', () async {
      final versions = [
        _tag('tag2', 'work', _at(1, _a)),
        _tag('tag1', ' Work', _at(4, _b)),
        _folder('folder2', 'Home', _at(1, _a)),
        _folder('folder1', 'home', _at(2, _b)),
      ];
      await inAnyOrder(versions, {});
      final device = await having(versions);
      expect(await device.tags(), {'tag1': ' Work', 'tag2': 'tag1'});
      final gone = await (device.database.select(
        device.database.tags,
      )..where((row) => row.id.equals('tag2'))).getSingle();
      // One tick after the newer of the two, as the plan has it.
      expect(gone.updatedHlc, '${Hlc.parse(_at(4, _b)).tick}');
      final folders = await device.journal.watchFolders().first;
      expect(folders.single.folder.id, 'folder1');
    });

    test('so do three of them', () async {
      await inAnyOrder([
        _tag('tag3', 'work', _at(1, _a)),
        _tag('tag1', 'work', _at(4, _b)),
        _tag('tag2', 'work', _at(2, _c)),
      ], {});
    });

    test('entries follow the one that stays', () async {
      final device = await having([
        _tag('tag2', 'work', _at(1, _a)),
        _folder('folder2', 'home', _at(1, _a)),
      ]);
      await device.journal.saveEntry(
        'entry1',
        const EntryContent(
          kind: EntryKind.entry,
          day: Day(2026, 12, 28),
          title: 'Title',
          folderId: 'folder2',
          tagIds: ['tag2'],
        ),
      );
      final before = await device.outbox();
      await device.add([
        _tag('tag1', 'Work', _at(3, _b)),
        _folder('folder1', 'Home', _at(3, _b)),
      ]);

      final version = (await device.journal.readEntry('entry1'))!;
      expect(version.content.folderId, 'folder1');
      expect(version.content.tagIds, ['tag1']);
      final tags = await device.journal.watchTags().first;
      expect(
        [for (final tag in tags) (tag.tag.name, tag.entryCount)],
        [('Work', 1)],
      );
      final folders = await device.journal.watchFolders().first;
      expect(folders.single.entryCount, 1);
      for (final filter in const [
        EntryFilter(folderId: 'folder1'),
        EntryFilter(tagIds: {'tag1'}),
      ]) {
        final found = device.journal.watchEntries(filter, limit: 10);
        expect(await found.first, hasLength(1));
      }
      // The entry itself hasn't changed, so there is nothing new to send of it.
      final after = await device.outbox();
      final entries = after.where((row) => row.recordType == RecordType.entry);
      expect(entries.single, before.single);
      // And reading it and saving the same is no change either.
      await device.journal.saveEntry('entry1', version.content);
      expect(await device.outbox(), after);
    });

    test('someone who changes the name after that gets it back', () async {
      final device = await having([
        _tag('tag2', 'work', _at(1, _a)),
        _tag('tag1', 'work', _at(3, _b)),
        _tag('tag2', 'garden', _at(9, _a)),
      ]);
      expect(await device.tags(), {'tag1': 'work', 'tag2': 'garden'});
    });

    test('one that was deleted leaves its name to others', () async {
      final deleted = TagRecord(
        _tag(
          'tag1',
          '',
          _at(2, _a),
        ).row.copyWith(deletedHlc: Value(_at(2, _a))),
      );
      await inAnyOrder([deleted, _tag('tag2', 'work', _at(1, _b))], {});
      final device = await having([
        _tag('tag1', 'work', _at(0, _a)),
        deleted,
        _tag('tag2', 'work', _at(1, _b)),
      ]);
      expect(await device.tags(), {'tag1': null, 'tag2': 'work'});
    });
  });

  test('later changes here get later stamps than anything seen', () async {
    final device = await having([]);
    final ahead = Hlc(
      _day.add(const Duration(hours: 2)).millisecondsSinceEpoch,
      0,
      _b,
    );
    await device.database.change(() => device.changes.haveSeen(ahead));
    final stamp = await device.database.change(device.changes.stamp);
    expect(Hlc.parse(stamp).compareTo(ahead), greaterThan(0));
    // An older one doesn't take that back.
    await device.database.change(
      () => device.changes.haveSeen(Hlc.parse(_at(0, _c))),
    );
    expect('${await device.changes.lastStamp()}', stamp);
  });
}
