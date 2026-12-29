/// The plan's Two-device sync test plan, one test for each of its cases. Every
/// device is a whole app, with a vault and files of its own.
@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/imports/diaro_csv.dart';
import 'package:privatium/sync/hlc.dart';
import 'package:privatium/sync/sync_engine.dart';
import 'package:privatium/vault/keyring.dart';

import '../support/import_files.dart';
import '../support/installed_app.dart';
import '../support/memory_storage.dart';
import '../support/test_vault.dart';

void main() {
  late MemoryFolder shared;
  setUp(() => shared = MemoryFolder());

  /// Two devices with the same journal. Both know the entry that is returned.
  Future<(InstalledApp a, InstalledApp b, String entry)> both() async {
    final a = await InstalledApp.withJournal('A', shared);
    final entry = await a.write('First', title: 'Entry 1');
    await a.syncNow();
    final b = await InstalledApp.joined('B', shared);
    return (a, b, entry);
  }

  /// Syncs every device until there is nothing left to say.
  Future<void> syncAll(List<InstalledApp> apps) async {
    for (var round = 0; round < 2; round++) {
      for (final app in apps) {
        await app.syncNow();
      }
    }
  }

  /// All of them have the same journal, down to the tombstones.
  Future<void> expectSame(List<InstalledApp> apps) async {
    final first = await apps.first.everything();
    for (final app in apps) {
      expect(await app.everything(), first, reason: app.name);
      expect(await app.database.select(app.database.outbox).get(), isEmpty);
    }
  }

  /// A journal of [count] entries, in folders and with tags.
  Future<InstalledApp> filled(int count) async {
    final a = await InstalledApp.withJournal('A', shared);
    final folders = [
      for (final (color, name) in ['Travel', 'Work'].indexed)
        await a.journal.createFolder(name: name, color: color),
    ];
    for (var i = 0; i < count; i++) {
      await a.write(
        'Text $i',
        title: 'Entry $i',
        folder: folders.elementAtOrNull(i % 3),
        tags: [if (i.isEven) 'even', if (i % 5 == 0) 'fifth'],
      );
    }
    await a.syncNow();
    return a;
  }

  Future<void> expectAll(InstalledApp a, InstalledApp b, int count) async {
    expect(await b.shown(), hasLength(count));
    await expectSame([a, b]);
    final folders = await b.journal.watchFolders().first;
    expect(
      {for (final each in folders) each.folder.name: each.entryCount},
      {'Travel': (count / 3).ceil(), 'Work': ((count - 1) / 3).ceil()},
    );
    final tags = await b.journal.watchTags().first;
    expect(
      {for (final each in tags) each.tag.name: each.entryCount},
      {'even': (count / 2).ceil(), 'fifth': (count / 5).ceil()},
    );
  }

  test('1. Join', () async {
    final a = await filled(200);
    final b = await InstalledApp.on('B', shared);
    final found = await b.sync.connect();
    await b.sync.joinWithPassword(found!, testPassword);
    await b.synced();
    await expectAll(a, b, 200);
  });

  test('2. Join by recovery code', () async {
    final a = await filled(200);
    final b = await InstalledApp.on('B', shared);
    final found = await b.sync.connect();
    await b.sync.joinWithRecoveryCode(found!, a.recoveryCode);
    await b.synced();
    await expectAll(a, b, 200);
    // From then on, it is a device like any other.
    await b.vault.lock();
    await b.unlock();
  });

  test('3. Offline edits, different entries', () async {
    final (a, b, one) = await both();
    final two = await a.write('Second', title: 'Entry 2');
    await syncAll([a, b]);
    for (final app in [a, b]) {
      app.account.isOffline = true;
    }
    await a.write('From A', title: 'Entry 1', id: one);
    await b.write('From B', title: 'Entry 2', id: two);
    for (final app in [a, b]) {
      await app.sync.sync();
      expect(app.sync.failure, isNotNull);
      app.account.isOffline = false;
    }
    await syncAll([a, b]);
    await expectSame([a, b]);
    expect(await a.shown(), ['Entry 1: From A', 'Entry 2: From B']);
  });

  for (final order in ['A first', 'B first']) {
    test('4. Offline edits, same entry ($order)', () async {
      final (a, b, entry) = await both();
      await b.write('From B', title: 'Entry 1', id: entry);
      await a.write('From A', title: 'Entry 1', id: entry);
      await syncAll(order == 'A first' ? [a, b] : [b, a]);
      await expectSame([a, b]);
      expect(await b.shown(), [
        'Entry 1 (conflict copy): From B',
        'Entry 1: From A',
      ]);
      // It stays that way.
      await syncAll([a, b]);
      expect(await a.shown(), hasLength(2));
    });

    test('5. Delete vs edit ($order)', () async {
      final (a, b, entry) = await both();
      await a.delete(entry);
      await b.write('Still needed', title: 'Entry 1', id: entry);
      await syncAll(order == 'A first' ? [a, b] : [b, a]);
      await expectSame([a, b]);
      expect(await a.shown(), ['Entry 1: Still needed']);

      // And the other way around. What was written is not lost either.
      await b.write('A last word', title: 'Entry 1', id: entry);
      await a.delete(entry);
      await syncAll(order == 'A first' ? [a, b] : [b, a]);
      await expectSame([a, b]);
      expect(await a.shown(), ['Entry 1 (conflict copy): A last word']);
    });

    test('6. Same tag made twice ($order)', () async {
      final (a, b, _) = await both();
      await a.write('From A', tags: ['work', 'only A']);
      await b.write('From B', tags: ['only B', 'work']);
      await syncAll(order == 'A first' ? [a, b] : [b, a]);
      await expectSame([a, b]);
      for (final app in [a, b]) {
        final tags = await app.journal.watchTags().first;
        expect(
          {for (final each in tags) each.tag.name: each.entryCount},
          {'work': 2, 'only A': 1, 'only B': 1},
        );
      }
    });

    test('7. Wrong clock ($order)', () async {
      final (a, b, entry) = await both();
      b.ahead = const Duration(hours: 2);
      await b.write('From B', title: 'Entry 1', id: entry);
      // Later, but not by the clocks.
      await a.write('From A', title: 'Entry 1', id: entry);
      await syncAll(order == 'A first' ? [a, b] : [b, a]);
      await expectSame([a, b]);
      expect(await a.shown(), [
        'Entry 1 (conflict copy): From A',
        'Entry 1: From B',
      ]);
      final warning = a.sync.problems.single as WrongClock;
      expect(a.sync.devices[warning.deviceId]?.name, 'B');
      // A has read it a few minutes later.
      expect(warning.ahead.inMinutes, closeTo(120, 5));
      expect(b.sync.problems, isEmpty);

      // What is written with both in sight counts, whatever A's clock says.
      Future<Hlc> stamp() async => Hlc.parse(
        (await (a.database.select(
          a.database.entries,
        )..where((row) => row.id.equals(entry))).getSingle()).updatedHlc,
      );
      final fromB = await stamp();
      expect(fromB.deviceId, b.sync.deviceId);
      await a.write('Seen both', title: 'Entry 1', id: entry);
      expect((await stamp()).deviceId, a.database.writerId);
      expect((await stamp()).compareTo(fromB), isPositive);
      await syncAll([a, b]);
      await expectSame([a, b]);
      expect(await b.shown(), contains('Entry 1: Seen both'));
    });
  }

  test('8. Interrupted upload', () async {
    final (a, b, entry) = await both();
    for (final arrived in [false, true]) {
      await a.write('Once, $arrived', title: 'Entry 1', id: entry);
      await a.write('New, $arrived', title: 'Entry $arrived');
      late Future<void> killed;
      void kill(String request) {
        if (!request.startsWith('write ops.')) return;
        killed = a.kill();
        // Nobody is left to hear of it.
        a.account
          ..before = null
          ..after = null;
      }

      if (arrived) {
        a.account.after = kill;
      } else {
        a.account.before = kill;
      }
      final files = shared.ops.length;
      await a.sync.sync();
      await killed;
      await a.unlock();
      await syncAll([a, b]);
      await expectSame([a, b]);
      // One file has both changes, whether that was the first try or not.
      expect(shared.ops.toSet(), hasLength(files + 1));
      expect(await b.shown(), contains('Entry 1: Once, $arrived'));
    }
    expect(await b.shown(), hasLength(3));
  });

  test('9. Missing file', () async {
    final (a, b, _) = await both();
    await a.write('Two', title: 'Entry 2');
    await a.syncNow();
    final file = shared.ops.last;
    await a.write('Three', title: 'Entry 3');
    await a.syncNow();
    shared.remove(file);

    await b.syncNow();
    final problem = b.sync.problems.single;
    expect(problem, isA<MissingChanges>());
    expect(b.sync.devices[problem.deviceId]?.name, 'A');
    // Nothing is skipped.
    expect(await b.shown(), ['Entry 1: First']);
    // The next time that A is there, it sends what is missing.
    await syncAll([a, b]);
    expect(b.sync.problems, isEmpty);
    expect(await b.shown(), hasLength(3));
    await expectSame([a, b]);
  });

  test('10. Tampered or renamed file', () async {
    final (a, b, _) = await both();
    for (final number in ['Two', 'Three']) {
      await a.write(number, title: 'Entry $number');
      await a.syncNow();
    }
    final before = await b.everything();
    final [_, two, three] = shared.ops;
    Future<void> expectRejected() async {
      await b.syncNow();
      expect(b.sync.problems.single, isA<UnreadableChanges>());
      expect(await b.everything(), before);
    }

    // One bit, anywhere in the file.
    final bytes = shared[two].bytes;
    for (final place in [0, 5, 10, 30, 100, bytes.length - 1]) {
      bytes[place] ^= 1;
      await expectRejected();
      bytes[place] ^= 1;
    }
    // One in the place of the other.
    shared
      ..[two].name = 'swapping'
      ..[three].name = two
      ..['swapping'].name = three;
    await expectRejected();
    shared
      ..[two].name = 'swapping'
      ..[three].name = two
      ..['swapping'].name = three;
    await b.syncNow();
    expect(b.sync.problems, isEmpty);
    expect(await b.shown(), hasLength(3));
    await expectSame([a, b]);
  });

  test('11. Password change', () async {
    final (a, b, _) = await both();
    await a.vault.changePassword(current: testPassword, next: 'the next one');
    await a.synced();

    // B is still open, and stays that way.
    await b.syncNow();
    await b.write('Goes on', title: 'Entry 2');
    await syncAll([b, a]);
    expect(await a.shown(), contains('Entry 2: Goes on'));

    await b.vault.lock();
    await expectLater(
      b.vault.unlockWithPassword(testPassword),
      throwsA(isA<WrongPassword>()),
    );
    await b.unlock('the next one');
    await expectSame([a, b]);
  });

  test('12. Snapshot start', () async {
    final (a, b, _) = await both();
    for (var i = shared.ops.length; i < 600; i++) {
      final app = i.isEven ? a : b;
      await app.write('Text $i', title: 'Entry $i');
      await app.syncNow();
    }
    await syncAll([a, b]);
    expect(shared.ops, hasLength(600));
    expect(shared.snapshots, hasLength(1));

    final c = await InstalledApp.joined('C', shared);
    await expectSame([a, b, c]);
    expect(await c.shown(), hasLength(600));
    // It has only read the changes since then.
    bool isOps(String request) => request.startsWith('read ops.');
    final reads = c.account.requests.where((each) => each.startsWith('read '));
    expect(reads.where((each) => each.startsWith('read snap.')), hasLength(1));
    expect(reads.where(isOps), hasLength(lessThan(105)));
  });

  test('13. Import then sync', () async {
    final a = await InstalledApp.withJournal('A', shared);
    final imported = readDiaroCsv(
      [
        'Date,Title,Text,Folder,Tag,Mood',
        for (var i = 0; i < 1000; i++)
          [
            '"${1 + i % 28} MAY ${2000 + i % 25}, 09:${10 + i % 50} PM"',
            'Title $i',
            '"Text $i, with a comma"',
            ['Personal', 'Work', ''][i % 3],
            '"tag ${i % 7},tag ${i % 11}"',
            'happy',
          ].join(','),
      ].join('\n'),
    );
    expect(imported.entries, hasLength(1000));
    await addNew(a.journal, imported);
    await a.syncNow();
    final b = await InstalledApp.joined('B', shared);
    await expectSame([a, b]);

    final entries = await b.database.select(b.database.entries).get();
    expect(entries, hasLength(1000));
    final byRef = {for (final row in entries) row.title: row};
    final folders = {
      for (final each in await b.journal.watchFolders().first)
        each.folder.id: each.folder.name,
    };
    final tags = {
      for (final each in await b.journal.watchTags().first)
        each.tag.id: each.tag.name,
    };
    for (final entry in imported.entries) {
      final EntryRow(
        :entryDate,
        :entryTime,
        :bodyText,
        :mood,
        :folderId,
        :tagIds,
      ) = byRef[entry.title]!;
      expect(
        (entryDate, entryTime, bodyText, mood, folders[folderId]),
        (entry.day, entry.time, entry.text, entry.mood, entry.folder),
      );
      expect({for (final id in tagIds) tags[id]}, entry.tags.toSet());
    }
  });

  test('14. Size privacy', () async {
    final a = await InstalledApp.withJournal('A', shared);
    Future<int> sizeOf(int words) async {
      await a.write(List.filled(words, 'word').join(' '));
      await a.syncNow();
      return shared[shared.ops.last].bytes.length;
    }

    // The smallest size there is, and the one after that. What comes on top is
    // the same for all.
    const header = 62;
    for (final words in [1, 2, 50, 300]) {
      expect(await sizeOf(words), 4 * 1024 + header, reason: '$words');
    }
    for (final words in [1999, 2000, 2500]) {
      expect(await sizeOf(words), 64 * 1024 + header, reason: '$words');
    }
  });
}
