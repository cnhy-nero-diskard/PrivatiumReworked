import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/sync/hlc.dart';
import 'package:privatium/sync/journal_sync.dart';
import 'package:privatium/sync/sealed_changes.dart';
import 'package:privatium/sync/sealed_file.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/sync/sync_engine.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/import_files.dart';
import '../support/memory_storage.dart';
import '../support/sync_device.dart';
import '../support/updates.dart';

Matcher _fails(StorageProblem problem) => throwsA(
  isA<StorageException>().having((error) => error.problem, 'problem', problem),
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FileSealer sealer;
  late MemoryFolder folder;

  setUp(() async {
    sealer = sealerFor(await VaultCrypto.load());
    folder = MemoryFolder();
  });

  SyncDevice device() => SyncDevice(sealer, folder);

  Future<int> count(JournalDatabase database, String table) async {
    final row = await database
        .customSelect('SELECT count(*) AS n FROM $table')
        .getSingle();
    return row.read<int>('n');
  }

  /// Syncs [devices] until nobody has anything to say, and checks that all of
  /// them have the same journal.
  Future<void> settle(List<SyncDevice> devices) async {
    for (var round = 0; round < 3; round++) {
      for (final device in devices) {
        await device.run();
      }
    }
    final files = folder.files.length;
    for (final device in devices) {
      expect(await count(device.database, 'outbox'), 0);
      expect(await count(device.database, 'uploads'), 0);
      expect(await device.everything(), await devices.first.everything());
      await device.run();
    }
    expect(folder.files, hasLength(files), reason: 'there is nothing to add');
  }

  group('from one device to another:', () {
    test('the first sync uploads the journal', () async {
      final a = device();
      await a.write('one');
      await a.write('two');
      expect(await a.run(), isEmpty);
      final id = await a.sync.deviceId();
      expect(folder.names, [
        'keyring.enc',
        'device.$id.enc',
        'ops.$id.000000000001.enc',
      ]);
      expect(await count(a.database, 'outbox'), 0);
      expect(await count(a.database, 'uploads'), 0);
      expect(await a.sync.cursors(), {id: 1});
    });

    test('the other one gets all of it', () async {
      final a = device();
      final b = device();
      final tag = await a.journal.tagNamed('Work');
      final home = await a.journal.createFolder(name: 'Home', color: 0x1e88e5);
      await a.write('one', tagIds: [tag], folderId: home);
      final gone = await a.write('two');
      await a.run();
      await a.delete(gone);
      await a.run();
      expect(await b.run(), isEmpty);
      expect(await b.shown(), ['Title: one']);
      expect(await b.everything(), await a.everything());
      final tags = await b.journal.watchTags().first;
      expect((tags.single.tag.name, tags.single.entryCount), ('Work', 1));
    });

    test('and then the other way', () async {
      final a = device();
      final b = device();
      final id = await a.write('one');
      await a.run();
      await b.run();
      await b.write('two', id: id);
      await b.run();
      expect(await a.run(), isEmpty);
      expect(await a.shown(), ['Title: two']);
      await settle([a, b]);
    });

    test('when nothing has changed, it only looks', () async {
      final a = device();
      final b = device();
      await a.write('one');
      await a.run();
      await b.run();
      await a.run();
      for (final each in [a, b]) {
        each.storage.requests.clear();
        await each.run();
        expect(each.storage.requests, ['list']);
      }
    });

    test('an entry that is changed often is sent once', () async {
      final a = device();
      final id = await a.write('one');
      await a.write('two', id: id);
      await a.write('three', id: id);
      await a.run();
      final name = folder.ops.single;
      final batch = OpsBatch.open(
        sealer,
        folder[name].bytes,
        deviceId: await a.sync.deviceId(),
        seq: 1,
      );
      expect(batch.records, hasLength(1));
    });

    test('and is no conflict with what the others had', () async {
      final a = device();
      final b = device();
      final id = await a.write('one');
      await settle([a, b]);
      await a.write('two', id: id);
      await a.write('three', id: id);
      await a.delete(id);
      await a.write('four', id: id);
      await settle([a, b]);
      expect(await b.shown(), ['Title: four']);
    });

    test('nor is what went from one to the other and back', () async {
      final a = device();
      final b = device();
      final id = await a.write('one');
      for (var at = 0; at < 8; at++) {
        final each = [a, b][at % 2];
        await each.run();
        await each.write('$at', id: id);
        await each.run();
      }
      // It reads the files of both, and has to do so in the right order.
      final c = device();
      await c.run();
      expect(await c.shown(), ['Title: 7']);
      await settle([a, b, c]);
      expect(await a.shown(), ['Title: 7']);
    });

    test('names can change places before they are sent', () async {
      final a = device();
      final b = device();
      // Each is a folder and a tag, and each of them has an entry of its own.
      final folders = <String>[];
      final tags = <String>[];
      for (final name in ['one', 'two']) {
        folders.add(await a.journal.createFolder(name: name, color: 1));
        tags.add(await a.journal.tagNamed(name));
        await a.write(name, folderId: folders.last, tagIds: [tags.last]);
      }
      Future<void> rename(int which, String name) async {
        folder.pass(const Duration(seconds: 1));
        await a.journal.changeFolder(folders[which], name: name, color: 1);
        await a.journal.renameTag(tags[which], name);
      }

      Future<void> expectNames(SyncDevice device, List<String> names) async {
        expect(
          {
            for (final item in await device.journal.watchFolders().first)
              item.folder.id: (item.folder.name, item.entryCount),
          },
          {folders[0]: (names[0], 1), folders[1]: (names[1], 1)},
        );
        expect(
          {
            for (final item in await device.journal.watchTags().first)
              item.tag.id: (item.tag.name, item.entryCount),
          },
          {tags[0]: (names[0], 1), tags[1]: (names[1], 1)},
        );
      }

      await settle([a, b]);
      var names = ['one', 'two'];
      for (final (first, hasBegun) in [
        (0, false),
        (1, false),
        (0, true),
        (1, true),
      ]) {
        final other = 1 - first;
        await rename(first, 'for now');
        await rename(other, names[first]);
        // A sync can have begun by then.
        final last = hasBegun ? (await a.sync.lastWaiting())! : 0;
        await rename(first, names[other]);
        while (await a.sync.sealNext(sealer, last: last)) {}
        names = [names[1], names[0]];
        await settle([a, b]);
        await expectNames(a, names);
        await expectNames(b, names);
      }
    });

    test('they know what the other one is called', () async {
      final a = device();
      final b = device();
      await a.run();
      await b.run();
      final devices = await b.sync.devices();
      expect(
        devices.keys,
        unorderedEquals([await a.sync.deviceId(), await b.sync.deviceId()]),
      );
      expect(devices.values.first.name, 'Test');
    });

    group('what a device says about itself', () {
      late SyncDevice a, b;
      late String record;

      setUp(() async {
        a = device();
        b = device();
        await a.write('one');
        await settle([a, b]);
        record = SyncFileName.device(await a.sync.deviceId());
      });

      /// Syncs [device], and returns what it asked for.
      Future<List<String>> requestsOf(SyncDevice device) async {
        device.storage.requests.clear();
        expect(await device.run(), isEmpty);
        return [...device.storage.requests];
      }

      Future<DeviceInfo?> seenBy(SyncDevice device) async =>
          (await device.sync.devices())[await a.sync.deviceId()];

      test('is sent again after an update, and read by the others', () async {
        for (final info in const [
          DeviceInfo(name: 'Test', platform: 'test', version: '1.1', build: 4),
          DeviceInfo(name: 'Test', platform: 'test', version: '1.2', build: 5),
          // It has got a new name.
          DeviceInfo(name: 'Mine', platform: 'test', version: '1.2', build: 5),
        ]) {
          a.info = info;
          expect(await requestsOf(a), ['list', 'write $record']);
          expect(await seenBy(a), info);
          expect(await requestsOf(b), ['list', 'read $record']);
          expect(await seenBy(b), info);
          for (final each in [a, b]) {
            expect(await requestsOf(each), ['list']);
          }
        }
        expect(folder.names.where((name) => name == record), hasLength(1));
      });

      test('is read once more in a journal from version 1.0.1', () async {
        final other = await b.sync.deviceId();
        // It has kept no more than this, and has sent no more either.
        for (final id in [await a.sync.deviceId(), other]) {
          await a.database.writeMeta(
            'sync.device.$id',
            '{"name":"Test","platform":"test"}',
          );
        }
        a.info = const DeviceInfo(
          name: 'Test',
          platform: 'test',
          version: '1.1.0',
          build: 4,
        );
        expect(await requestsOf(a), [
          'list',
          'write $record',
          'read ${SyncFileName.device(other)}',
        ]);
        expect(await seenBy(a), a.info);
        // The other one hasn't been updated yet.
        final (version, build) = switch ((await a.sync.devices())[other]!) {
          DeviceInfo(:final version, :final build) => (version, build),
        };
        expect((version, build), (null, null));
        expect(await requestsOf(a), ['list']);
      });

      test('stays as it was if the new one is damaged', () async {
        final before = await seenBy(b);
        folder[record].bytes[100] ^= 1;
        expect(await requestsOf(b), ['list', 'read $record']);
        expect(await seenBy(b), before);
        // Whoever it is about puts it right.
        expect(await requestsOf(a), ['list', 'write $record']);
        expect(await requestsOf(b), ['list', 'read $record']);
        expect(await requestsOf(b), ['list']);
      });

      test('arrives if the answer to it was lost', () async {
        a.info = const DeviceInfo(
          name: 'Test',
          platform: 'test',
          version: '1.1.0',
          build: 4,
        );
        a.storage.after = (request) {
          if (request != 'write $record') return;
          throw const StorageException(StorageProblem.offline);
        };
        await expectLater(a.run(), _fails(StorageProblem.offline));
        a.storage.after = null;
        await requestsOf(a);
        expect(await requestsOf(a), ['list']);
        await b.run();
        expect(await seenBy(b), a.info);
      });
    });

    test('much at once is split into files of the largest bucket', () async {
      final a = device();
      final b = device();
      for (var at = 0; at < 40; at++) {
        // Some 40 KB each, as the text is in there twice.
        await a.write('$at ${'x' * 20000}');
      }
      await a.write('long ${'y' * 600000}');
      await a.run();
      // Six fit into each, and the long one gets its own.
      expect(folder.ops, hasLength(8));
      const around = 46 + VaultCrypto.tagBytes;
      for (final name in folder.ops) {
        final size = folder[name].bytes.length - around;
        expect(size, lessThan(6 * FileSealer.largestBucket));
        if (size > 64 * 1024) expect(size % FileSealer.largestBucket, 0);
      }
      await b.run();
      expect(await b.everything(), await a.everything());
    });

    test('progress goes from 0 to 1, for each way', () async {
      final a = device();
      final b = device();
      for (var at = 0; at < 5; at++) {
        await a.write('$at');
        await a.run();
      }
      for (var at = 0; at < 30; at++) {
        await b.write('$at ${'x' * 20000}');
      }
      final seen = <SyncProgress>[];
      await b.engine(onProgress: seen.add).sync();
      for (final isSending in [false, true]) {
        final parts = [
          for (final each in seen)
            if (each.isSending == isSending) each.part,
        ];
        expect(parts.length, greaterThan(2));
        expect(parts, [...parts]..sort());
        expect(parts.first, 0);
        expect(parts.last, lessThanOrEqualTo(1));
      }
    });
  });

  group('when it is cut off:', () {
    test('offline, everything waits', () async {
      final a = device();
      await a.write('one');
      a.storage.isOffline = true;
      await expectLater(a.run(), _fails(StorageProblem.offline));
      expect(await count(a.database, 'outbox'), 1);
      a.storage.isOffline = false;
      await a.run();
      expect(folder.ops, hasLength(1));
    });

    test('before an upload arrives, the same file is sent again', () async {
      final a = device();
      await a.write('one');
      Uint8List? first;
      a.storage.before = (request) {
        if (!request.startsWith('write ops.')) return;
        throw const StorageException(StorageProblem.offline);
      };
      await expectLater(a.run(), _fails(StorageProblem.offline));
      expect(folder.ops, isEmpty);
      first = await a.sync.uploadFile(1);

      // What is written in between goes into the next one.
      await a.write('two');
      a.storage.before = null;
      await a.run();
      expect(folder.ops, hasLength(2));
      expect(folder[folder.ops.first].bytes, first);
      final b = device();
      await b.run();
      expect(await b.shown(), ['Title: one', 'Title: two']);
    });

    test('after an upload has arrived, it is not sent twice', () async {
      final a = device();
      await a.write('one');
      a.storage.after = (request) {
        if (!request.startsWith('write ops.')) return;
        throw const StorageException(StorageProblem.offline);
      };
      await expectLater(a.run(), _fails(StorageProblem.offline));
      expect(folder.ops, hasLength(1));
      expect(await count(a.database, 'uploads'), 1);

      a.storage
        ..after = null
        ..requests.clear();
      await a.run();
      expect(a.storage.requests, ['list']);
      expect(await count(a.database, 'uploads'), 0);
      expect(folder.ops, hasLength(1));
    });

    test('at any request, the next one goes on', () async {
      final a = device();
      final b = device();
      for (var at = 0; at < 20; at++) {
        await a.write('$at ${'x' * 30000}');
      }
      // Each time a bit further.
      for (var most = 1; most < 40; most++) {
        for (final each in [a, b]) {
          var asked = 0;
          each.storage.before = (_) {
            if (++asked > most) {
              throw const StorageException(StorageProblem.offline);
            }
          };
          try {
            await each.run();
          } on StorageException {
            // As it should.
          }
          each.storage.before = null;
        }
      }
      expect(await b.shown(), hasLength(20));
      await settle([a, b]);
      final names = folder.names;
      expect(names.toSet(), hasLength(names.length));
    });

    test('stop ends it before the next step', () async {
      final a = device();
      await a.write('one');
      final engine = a.engine();
      a.storage.after = (request) {
        if (request == 'write keyring.enc') engine.stop();
      };
      await expectLater(engine.sync(), throwsA(isA<SyncStopped>()));
      expect(folder.names, ['keyring.enc']);
      a.storage.after = null;
      await a.run();
      expect(folder.ops, hasLength(1));
    });

    test(
      'a journal that closes in the middle is no error of its own',
      () async {
        final a = device();
        await a.write('one');
        final engine = a.engine();
        a.storage.after = (request) {
          if (request == 'write keyring.enc') {
            engine.stop();
            sealer.close();
          }
        };
        await expectLater(engine.sync(), throwsA(isA<SyncStopped>()));
      },
    );

    test('someone who goes on writing does not keep it going', () async {
      final a = device();
      await a.write('0');
      var written = 0;
      a.storage.before = (request) {
        if (!request.startsWith('write ops.')) return;
        if (written++ > 20) fail('It never ends.');
        a.write('more $written');
      };
      await a.run();
      expect(folder.ops, hasLength(1));
      a.storage.before = null;
      await a.run();
      expect(folder.ops, hasLength(2));
    });
  });

  group('files that are missing or wrong:', () {
    /// A and B, where A has uploaded three files that B hasn't read yet.
    Future<(SyncDevice, SyncDevice)> withThreeFiles() async {
      final a = device();
      final b = device();
      await a.run();
      await b.run();
      for (final text in ['one', 'two', 'three']) {
        await a.write(text);
        await a.run();
      }
      return (a, b);
    }

    test('it stops at a gap, and goes on once the file is there', () async {
      final (a, b) = await withThreeFiles();
      final lost = folder[folder.ops[1]];
      folder.files.remove(lost);
      final [problem] = await b.run();
      expect(problem, isA<MissingChanges>());
      expect(problem.deviceId, await a.sync.deviceId());
      expect(await b.shown(), ['Title: one']);
      // Its own still get uploaded.
      await b.write('from B');
      expect(await b.run(), hasLength(1));
      expect(folder.ops, hasLength(3));

      folder.files.add(lost);
      expect(await b.run(), isEmpty);
      expect(await b.shown(), hasLength(4));
    });

    test('nothing of a damaged file is used', () async {
      final (a, b) = await withThreeFiles();
      final file = folder[folder.ops[1]];
      final bytes = file.bytes;
      file.bytes = Uint8List.fromList(bytes)..[bytes.length ~/ 2] ^= 1;
      final [problem] = await b.run();
      expect(problem, isA<UnreadableChanges>());
      expect((problem as UnreadableChanges).reason, SealedFileProblem.damaged);
      expect(await b.shown(), ['Title: one']);
      file.bytes = bytes;
      expect(await b.run(), isEmpty);
      await settle([a, b]);
    });

    test('nor of one that was renamed or swapped', () async {
      final (_, b) = await withThreeFiles();
      final [_, second, third] = folder.ops;
      final bytes = folder[second].bytes;
      folder[second].bytes = folder[third].bytes;
      folder[third].bytes = bytes;
      final [problem] = await b.run();
      expect(problem, isA<UnreadableChanges>());
      expect(await b.shown(), ['Title: one']);
    });

    test('nor of a snapshot from a newer version, until later', () async {
      final a = device();
      await a.write('one');
      await a.run();
      folder.pass(const Duration(days: 31));
      await a.write('two');
      await a.run();
      final snapshot = folder[folder.snapshots.single];
      folder.files.removeWhere((file) => folder.ops.contains(file.name));
      snapshot.bytes[4] = 2;
      final b = device();
      for (var times = 0; times < 2; times++) {
        final [problem] = await b.run();
        expect(
          (problem as UnreadableChanges).reason,
          SealedFileProblem.newerVersion,
        );
      }
      // As if the app had been updated.
      snapshot.bytes[4] = 1;
      expect(await b.run(), isEmpty);
      expect(await b.shown(), hasLength(2));
    });

    test('nor of one from a newer version', () async {
      final (_, b) = await withThreeFiles();
      folder[folder.ops[1]].bytes[4] = 2;
      final [problem] = await b.run();
      expect(
        (problem as UnreadableChanges).reason,
        SealedFileProblem.newerVersion,
      );
      expect(await b.shown(), ['Title: one']);
    });

    test('the other devices are not held up by it', () async {
      final (_, b) = await withThreeFiles();
      final c = device();
      await c.write('from C');
      folder.remove(folder.ops.first);
      await c.run();
      await b.run();
      expect(await b.shown(), ['Title: from C']);
    });

    test('a file that shows up a moment later is no gap', () async {
      final (_, b) = await withThreeFiles();
      final late = folder[folder.ops[1]];
      folder.files.remove(late);
      var lists = 0;
      b.storage.after = (request) {
        if (request == 'list' && ++lists == 1) folder.files.add(late);
      };
      expect(await b.run(), isEmpty);
      expect(await b.shown(), hasLength(3));
    });
  });

  group('snapshots:', () {
    test('there is one after 500 files', () async {
      final a = device();
      for (var at = 0; at < 499; at++) {
        await a.write('$at');
        await a.run();
        // So that it isn't for the 30 days.
      }
      expect(folder.snapshots, isEmpty);
      await a.write('last');
      await a.run();
      expect(folder.snapshots, hasLength(1));
      await a.run();
      await a.write('and one more');
      await a.run();
      expect(folder.snapshots, hasLength(1));

      // A new device only needs that and what came after it.
      final b = device();
      await b.run();
      expect(b.storage.requests.where((request) => request.contains('ops.')), [
        'read ${folder.ops.last}',
      ]);
      expect(await b.everything(), await a.everything());
    });

    test('or with the first change after 30 days', () async {
      final a = device();
      await a.write('one');
      await a.run();
      folder.pass(const Duration(days: 29));
      await a.write('two');
      await a.run();
      expect(folder.snapshots, isEmpty);
      folder.pass(const Duration(days: 1));
      await a.run();
      expect(folder.snapshots, isEmpty);
      await a.write('three');
      await a.run();
      expect(folder.snapshots, hasLength(1));
      folder.pass(const Duration(days: 29));
      await a.write('four');
      await a.run();
      expect(folder.snapshots, hasLength(1));
      folder.pass(const Duration(days: 1));
      await a.write('five');
      await a.run();
      expect(folder.snapshots, hasLength(2));
    });

    test('whatever the clock of a device says', () async {
      final a = device()..ahead = const Duration(days: 400);
      await a.write('one');
      await a.run();
      await a.write('two');
      await a.run();
      expect(folder.snapshots, isEmpty);
    });

    test('someone who is leaving does not wait for one', () async {
      final a = device();
      await a.write('one');
      await a.run();
      folder.pass(const Duration(days: 31));
      await a.write('two');
      await a.engine(isLeaving: true).sync();
      expect(folder.ops, hasLength(2));
      expect(folder.snapshots, isEmpty);
      await a.run();
      expect(folder.snapshots, hasLength(1));
    });

    test('someone can go on writing while it is made', () async {
      final a = device();
      final id = await a.write('one');
      await a.run();
      folder.pass(const Duration(days: 31));
      await a.write('something else');
      Future<void>? saving;
      a.storage.after = (request) {
        // Too late for the changes of this sync, but in time for the snapshot.
        if (request.startsWith('write ops.')) {
          saving ??= a.write('half a sen', id: id);
        }
      };
      await a.run();
      a.storage.after = null;
      expect(folder.snapshots, hasLength(1));
      await saving;
      await a.write('half a sentence', id: id);
      await a.run();

      final b = device();
      expect(await b.run(), isEmpty);
      expect(await b.shown(), [
        'Title: half a sentence',
        'Title: something else',
      ]);
      await settle([a, b]);
      expect(await b.shown(), hasLength(2));
    });

    test('a damaged one is as good as none', () async {
      final a = device();
      await a.write('one');
      await a.run();
      folder.pass(const Duration(days: 31));
      await a.write('two');
      await a.run();
      folder[folder.snapshots.single].bytes[100] ^= 1;
      final b = device();
      final [problem] = await b.run();
      expect(problem.deviceId, await a.sync.deviceId());
      expect((problem as UnreadableChanges).reason, SealedFileProblem.damaged);
      expect(await b.shown(), ['Title: one', 'Title: two']);
      // Nobody but A knows what else was in there, so it goes on saying so. But
      // it doesn't get the file again.
      b.storage.requests.clear();
      final [still] = await b.run();
      expect((still as UnreadableChanges).reason, SealedFileProblem.damaged);
      expect(b.storage.requests, ['list']);
      expect(await b.engine(isLeaving: true).sync(), hasLength(1));
      await a.engine(sendsAll: true).sync();
      expect(await b.run(), isEmpty);
      await settle([a, b]);
    });

    group('if the newest is damaged,', () {
      late SyncDevice a;

      /// Damages the newest one there is.
      void damage() => folder[folder.snapshots.last].bytes[100] ^= 1;

      setUp(() async {
        a = device();
        await a.write('one');
        await a.run();
        // From now on, "one" is only in snapshots.
        folder.files.clear();
        await a.run();
        folder.pass(const Duration(days: 31));
        await a.write('two');
        await a.run();
        expect(folder.snapshots, hasLength(2));
        expect(folder.ops, hasLength(1));
        damage();
      });

      test('an older one has to do, with a warning', () async {
        final b = device();
        for (var times = 0; times < 3; times++) {
          final [problem] = await b.run();
          expect(problem.deviceId, await a.sync.deviceId());
          expect(
            (problem as UnreadableChanges).reason,
            SealedFileProblem.damaged,
          );
          expect(await b.shown(), ['Title: one', 'Title: two']);
        }
        // Also after A was there, which doesn't know about it.
        await a.run();
        expect(await b.run(), hasLength(1));

        await a.engine(sendsAll: true).sync();
        expect(await b.run(), isEmpty);
        await settle([a, b]);
      });

      test('the next device finds all of it too', () async {
        await device().run();
        final c = device();
        await c.run();
        expect(await c.shown(), ['Title: one', 'Title: two']);
      });

      test('and the one before it too, there is yet another', () async {
        folder.pass(const Duration(days: 31));
        await a.write('three');
        await a.run();
        expect(folder.snapshots, hasLength(3));
        damage();
        final b = device();
        expect(await b.run(), hasLength(1));
        expect(await b.shown(), hasLength(3));
      });

      test('each of the others can have something of its own', () async {
        folder.files.clear();
        final b = device();
        await a.run();
        final fromA = folder[folder.snapshots.single];
        folder.files.clear();
        await b.write('from B');
        await b.run();
        folder.files.clear();
        await b.run();
        folder.files.add(fromA);
        await b.engine(sendsAll: true).sync();
        damage();
        final c = device();
        expect(await c.run(), hasLength(1));
        expect(await c.shown(), ['Title: from B', 'Title: one', 'Title: two']);
      });

      test('someone can settle for what is here', () async {
        final b = device();
        expect(await b.run(), hasLength(1));
        // A is gone for good, so it can't send anything any more.
        expect(await b.engine(sendsAll: true).sync(), isEmpty);
        expect(await b.run(), isEmpty);
        final c = device();
        expect(await c.run(), isEmpty);
        expect(await c.everything(), await b.everything());
      });

      test('one from a newer version is read later', () async {
        folder[folder.snapshots.last].bytes
          ..[100] ^= 1
          ..[4] = 2;
        final b = device();
        for (var times = 0; times < 2; times++) {
          final [problem] = await b.run();
          expect(
            (problem as UnreadableChanges).reason,
            SealedFileProblem.newerVersion,
          );
          expect(await b.shown(), ['Title: one', 'Title: two']);
        }
        folder[folder.snapshots.last].bytes[4] = 1;
        expect(await b.run(), isEmpty);
      });
    });

    group('that two devices write without seeing the other one,', () {
      late SyncDevice a;
      late SyncDevice b;

      /// Each of the two has an entry that is only in its own snapshot. The
      /// folder doesn't show what the first one has uploaded to the other.
      Future<void> write({required bool isBFirst}) async {
        a = device();
        b = device();
        await a.run();
        await b.run();
        final (first, other) = isBFirst ? (b, a) : (a, b);
        await first.write('first');
        await first.run();
        folder.remove(folder.ops.single);
        // It misses that file, and makes up for it.
        await first.run();
        folder.hidden.add(folder.snapshots.single);
        await other.write('second');
        await other.engine(sendsAll: true).sync();
        folder.remove(folder.ops.single);
        folder.hidden.clear();
        expect(folder.snapshots, hasLength(2));
      }

      for (final isBFirst in [false, true]) {
        final order = isBFirst ? 'B then A' : 'A then B';
        test('are both read by a new device, $order', () async {
          await write(isBFirst: isBFirst);
          final c = device();
          expect(await c.run(), isEmpty);
          expect(await c.shown(), ['Title: first', 'Title: second']);
          // Both stay offline, and the next one still finds all of it.
          final d = device();
          expect(await d.run(), isEmpty);
          expect(await d.everything(), await c.everything());
          await settle([a, b, c, d]);
        });

        test('are read once, $order', () async {
          await write(isBFirst: isBFirst);
          final c = device();
          await c.run();
          final read = c.storage.requests.where(
            (request) => request.startsWith('read snap.'),
          );
          expect(read, hasLength(2));
          for (var times = 0; times < 3; times++) {
            c.storage.requests.clear();
            expect(await c.run(), isEmpty);
            expect(c.storage.requests, ['list']);
          }
        });
      }

      test('are both read by a device that knew only the newest', () async {
        await write(isBFirst: false);
        folder.hidden.add(folder.snapshots.first);
        final c = device();
        await c.run();
        expect(await c.shown(), ['Title: second']);
        folder.hidden.clear();
        expect(await c.run(), isEmpty);
        expect(await c.shown(), ['Title: first', 'Title: second']);
      });
    });

    test('one is from its device, also when the clock was put back', () async {
      final a = device()..ahead = const Duration(hours: 2);
      await a.write('one');
      await a.run();
      a.ahead = Duration.zero;
      await a.engine(sendsAll: true).sync();
      final id = await a.sync.deviceId();
      final [name] = folder.snapshots;
      expect(SyncFileName.deviceOfSnapshot(name), id);
      expect((await a.sync.snapshots())[name], {id: 1});
      final b = device();
      await b.run();
      expect(await b.shown(), ['Title: one']);
    });

    test('one helps a device that is stuck at a gap', () async {
      final a = device();
      final b = device();
      await a.run();
      await b.run();
      for (final text in ['one', 'two', 'three']) {
        await a.write(text);
        await a.run();
      }
      folder.remove(folder.ops[1]);
      expect(await b.run(), hasLength(1));
      // A misses it as well, and has what was in it.
      await a.run();
      expect(folder.snapshots, hasLength(1));
      expect(await b.run(), isEmpty);
      expect(await b.shown(), hasLength(3));
      await a.write('four');
      await a.run();
      expect(await b.run(), isEmpty);
      await settle([a, b]);
    });
  });

  group('when the folder is emptied:', () {
    test('it is uploaded again', () async {
      final a = device();
      final b = device();
      await a.write('one');
      await a.run();
      await b.run();
      await a.write('two');
      await a.run();
      folder.files.clear();

      // B hadn't seen "two", so it matters that A has it.
      expect(await b.run(), isEmpty);
      expect(await a.run(), isEmpty);
      expect(await b.run(), isEmpty);
      expect(await b.shown(), ['Title: one', 'Title: two']);
      expect(folder.names, contains('keyring.enc'));
      await settle([a, b]);

      final c = device();
      expect(await c.run(), isEmpty);
      expect(await c.everything(), await a.everything());
      await c.write('three');
      await c.run();
      await settle([a, b, c]);
    });

    test('also what nobody can tell from the names', () async {
      final a = device();
      final b = device();
      await a.run();
      await b.write('one');
      await b.run();
      folder.files.clear();
      // A never heard of what B had uploaded, and B has no files there now.
      await a.write('two');
      await a.run();
      await b.run();
      expect(folder.ops, hasLength(1));
      expect(await a.run(), isEmpty);
      expect(await a.shown(), ['Title: one', 'Title: two']);
      await settle([a, b]);
    });

    test('by two devices at the same time', () async {
      final a = device();
      final b = device();
      await a.write('one');
      await a.run();
      await b.write('two');
      await b.run();
      await a.write('three');
      await a.run();
      // B hasn't got "three", and A doesn't know what B is about to write.
      folder.files.clear();
      await Future.wait([a.run(), b.run()]);
      expect(folder.snapshots, hasLength(2));
      await settle([a, b]);
      final snapshots = folder.snapshots.length;
      for (final each in [a, b, a, b]) {
        each.storage.requests.clear();
        await each.run();
        expect(each.storage.requests, ['list']);
      }
      expect(folder.snapshots, hasLength(snapshots));
      final c = device();
      expect(await c.run(), isEmpty);
      expect(await c.shown(), hasLength(3));
    });

    test('while the last files are sent without the key', () async {
      final a = device();
      final b = device();
      await a.write('one');
      await settle([a, b]);
      for (final text in ['two', 'three']) {
        await a.write(text);
        final last = await a.sync.lastWaiting();
        expect(await a.sync.sealNext(sealer, last: last!), isTrue);
      }
      final rest = await SealedChanges.of(a.sync, sealer);
      // Only the second of these is there in the end, and A can't note anything.
      a.storage.after = (request) {
        if (!request.startsWith('write ops')) return;
        folder.files.clear();
        a.storage.after = null;
      };
      await rest!.send(a.storage);
      expect(folder.names, hasLength(1));

      // Whoever comes first.
      await b.run();
      await a.run();
      await settle([a, b]);
      final c = device();
      expect(await c.run(), isEmpty);
      await settle([a, b, c]);
      expect(await c.shown(), ['Title: one', 'Title: three', 'Title: two']);
    });

    group('of the last files, only as many go as may at once:', () {
      /// A device with three files that wait, and how large those are.
      Future<(SyncDevice, List<int>)> withThree() async {
        final a = device();
        await a.run();
        // The second one is larger than the others.
        for (final text in ['one', 'two ' * 5000, 'three']) {
          await a.write(text);
          final last = await a.sync.lastWaiting();
          expect(await a.sync.sealNext(sealer, last: last!), isTrue);
        }
        final files = (await a.sync.uploadFiles(most: 1 << 30)).files;
        expect(files.keys, [1, 2, 3]);
        final sizes = [for (final file in files.values) file.length];
        expect(sizes[1], greaterThan(sizes[0]));
        return (a, sizes);
      }

      test(
        'all that fit exactly, and one byte less is one file less',
        () async {
          final (a, [one, two, three]) = await withThree();
          for (final (most, seqs) in [
            (one + two + three, [1, 2, 3]),
            (one + two + three - 1, [1, 2]),
            (one + two, [1, 2]),
            (one + two - 1, [1]),
            (one, [1]),
          ]) {
            final files = (await a.sync.uploadFiles(most: most)).files;
            expect(files.keys, seqs, reason: '$most');
            final size = files.values.fold(
              0,
              (size, each) => size + each.length,
            );
            expect(size, lessThanOrEqualTo(most));
          }
        },
      );

      test('none if the first is too large, although others fit', () async {
        final (a, sizes) = await withThree();
        expect((await a.sync.uploadFiles(most: sizes[0] - 1)).files, isEmpty);
        await a.sync.haveUploaded(1);
        // The third one would fit, but nobody could read it before the second.
        final most = sizes[2];
        expect((await a.sync.uploadFiles(most: most)).files, isEmpty);
        expect(await SealedChanges.of(a.sync, sealer, most: most), isNull);
        expect(await a.sync.uploads(), [2, 3]);
      });

      test('the rest goes with the next sync', () async {
        final (a, sizes) = await withThree();
        final rest = await SealedChanges.of(a.sync, sealer, most: sizes[0]);
        await rest!.send(a.storage);
        expect(folder.ops, hasLength(1));
        final b = device();
        await b.run();
        expect(await b.shown(), ['Title: one']);
        expect(await a.run(), isEmpty);
        expect(folder.ops, hasLength(3));
        await settle([a, b]);
        expect(await b.shown(), hasLength(3));
      });
    });

    test('a device that was put back takes no number twice', () async {
      final a = device();
      final b = device();
      await a.write('one');
      await a.run();
      final old = await a.copy();
      await old.write('from before');
      old.storage.before = (request) {
        if (request.startsWith('write ops.')) {
          throw const StorageException(StorageProblem.offline);
        }
      };
      await expectLater(old.run(), _fails(StorageProblem.offline));
      old.storage.before = null;
      for (final text in ['two', 'three']) {
        await a.write(text);
        await a.run();
      }
      await b.run();
      folder.files.clear();
      await b.run();
      // Only the snapshot of B says that there have been three files of A.
      expect(folder.ops, isEmpty);
      await old.run();
      await settle([b, old]);
      expect(await b.shown(), [
        'Title: from before',
        'Title: one',
        'Title: three',
        'Title: two',
      ]);
    });

    test('nor if it is the first one to come back', () async {
      final a = device();
      final b = device();
      await a.write('one');
      await a.run();
      final old = await a.copy();
      for (final text in ['two', 'three']) {
        await a.write(text);
        await a.run();
      }
      await b.run();
      folder.files.clear();
      // Nothing in there says that B has read three files by its name.
      await old.write('from before');
      await old.run();
      await settle([b, old]);
      expect(await b.shown(), [
        'Title: from before',
        'Title: one',
        'Title: three',
        'Title: two',
      ]);
    });

    test('each device is only there once', () async {
      final a = device();
      final b = device();
      await a.write('one');
      await b.write('two');
      await settle([a, b]);
      folder.files.clear();
      await settle([a, b]);
      final ids = {await a.sync.deviceId(), await b.sync.deviceId()};
      expect(ids, hasLength(2));
      expect(folder.names.where((name) => name.startsWith('device.')).toSet(), {
        for (final id in ids) SyncFileName.device(id),
      });
      for (final each in [a, b]) {
        expect((await each.sync.devices()).keys.toSet(), ids);
      }
    });

    group('a new folder is not taken for one that was deleted,', () {
      late SyncDevice a, b;
      late String next;

      setUp(() async {
        a = device();
        b = device();
        final trips = await a.journal.createFolder(name: 'Trips', color: 1);
        await a.write('one', folderId: trips);
        await settle([a, b]);
        await a.journal.deleteFolder(trips);
        await a.run();
        // B hasn't heard of that, and now there is no file any more to say so.
        folder.files.clear();
        folder.pass(const Duration(minutes: 1));
        next = await a.journal.createFolder(name: 'Trips', color: 2);
        await a.write('two', folderId: next);
      });

      Future<void> expectOnlyNext() async {
        await b.run();
        await settle([a, b]);
        for (final each in [a, b]) {
          final [only] = await each.journal.watchFolders().first;
          expect((only.folder.id, only.entryCount), (next, 1));
        }
      }

      test('by someone who has all of it', () async {
        await a.run();
        await expectOnlyNext();
      });

      test('nor by someone who has come back before', () async {
        await b.run();
        await a.run();
        await expectOnlyNext();
      });

      test('nor if only a part of it has arrived', () async {
        a.storage.after = (request) {
          if (request.contains(RegExp('^write (ops|snap)'))) {
            throw const StorageException(StorageProblem.offline);
          }
        };
        await expectLater(a.run(), _fails(StorageProblem.offline));
        a.storage.after = null;
        await expectOnlyNext();
      });

      test('nor when it was sent on leaving', () async {
        await a.engine(isLeaving: true).sync();
        await expectOnlyNext();
      });
    });

    test('that is so for someone who is leaving too, later', () async {
      final a = device();
      await a.write('one');
      await a.run();
      folder.files.clear();
      await a.engine(isLeaving: true).sync();
      await a.run();
      final b = device();
      expect(await b.run(), isEmpty);
      expect(await b.shown(), ['Title: one']);
    });
  });

  group('copies of a device:', () {
    test('one that was put back to before goes on as a new one', () async {
      final a = device();
      final b = device();
      await a.write('one');
      await a.run();
      final old = await a.copy();
      await a.write('two');
      await a.run();
      final before = await a.sync.deviceId();

      expect(await old.run(), isEmpty);
      expect(await old.sync.deviceId(), isNot(before));
      expect(await old.shown(), ['Title: one', 'Title: two']);
      await old.write('three');
      await old.run();
      await a.write('four');
      await settle([a, b, old]);
      expect(await b.shown(), hasLength(4));
    });

    test('also if only a snapshot tells of the other one', () async {
      final a = device();
      await a.write('one');
      await a.run();
      final old = await a.copy();
      await a.write('two');
      await a.run();
      folder.pass(const Duration(days: 31));
      await a.write('three');
      await a.run();
      expect(folder.snapshots, hasLength(1));
      // It can take a while until a file is listed.
      folder.hidden.addAll(folder.ops.skip(1));

      await old.write('four');
      expect(await old.run(), isEmpty);
      final id = await old.sync.deviceId();
      expect(id, isNot(await a.sync.deviceId()));
      expect(folder.names, contains('device.$id.enc'));
      folder.hidden.clear();
      await settle([a, old]);
      expect(await old.sync.deviceId(), id);
      expect(await a.shown(), hasLength(4));
    });

    test('even if both have a file by the same number', () async {
      final a = device();
      await a.write('one');
      await a.run();
      final twin = await a.copy();
      await a.write('from A');
      await a.run();
      await twin.write('from its twin');
      await twin.run();
      final b = device();
      await settle([a, twin, b]);
      expect(await b.shown(), hasLength(3));
    });

    test('and if that had sealed it already', () async {
      final a = device();
      await a.write('one');
      await a.run();
      final twin = await a.copy();
      await twin.write('from its twin');
      twin.storage.before = (request) {
        if (request.startsWith('write ops.')) {
          throw const StorageException(StorageProblem.offline);
        }
      };
      await expectLater(twin.run(), _fails(StorageProblem.offline));
      twin.storage.before = null;
      await a.write('from A');
      await a.run();
      final b = device();
      await settle([a, twin, b]);
      expect(await b.shown(), [
        'Title: from A',
        'Title: from its twin',
        'Title: one',
      ]);
    });
  });

  group('a copy of a device that changes the same entry', () {
    /// A device whose clock was two hours ahead until now, a copy of it, and the
    /// entry that both have.
    Future<(SyncDevice, SyncDevice, String)> twins({
      bool asVersion100 = false,
    }) async {
      final a = asVersion100
          ? await SyncDevice.asVersion100(sealer, folder)
          : device();
      a.ahead = const Duration(hours: 2);
      final id = await a.write('original');
      await a.run();
      final twin = await a.copy(writerId: asVersion100 ? a.writerId : null);
      a.ahead = Duration.zero;
      return (a, twin, id);
    }

    Future<String> stampOf(SyncDevice device, String id) async {
      final entries = device.database.select(device.database.entries);
      final row = await (entries..where((row) => row.id.equals(id)))
          .getSingle();
      return row.updatedHlc;
    }

    Matcher hasBoth(String one, String other) => unorderedEquals([
      anyOf('Title: $one', 'Title: $other'),
      anyOf('Title (conflict copy): $one', 'Title (conflict copy): $other'),
    ]);

    // Until this version, both changes got the same stamp.
    for (final asVersion100 in [false, true]) {
      for (final isSealed in [false, true]) {
        final how = [
          if (asVersion100) 'with the same stamp',
          if (isSealed) 'sealed before it syncs',
        ].join(', ');
        test('keeps both texts once${how.isEmpty ? '' : ', $how'}', () async {
          final (a, twin, id) = await twins(asVersion100: asVersion100);
          await a.write('first', id: id);
          await a.run();
          await twin.write('second', id: id);
          expect(await stampOf(a, id) == await stampOf(twin, id), asVersion100);
          if (isSealed) {
            expect(await SealedChanges.of(twin.sync, sealer), isNotNull);
            expect(await twin.sync.uploads(), hasLength(1));
          }
          final c = device();
          await settle([twin, a, c]);
          for (final each in [a, twin, c]) {
            final shown = await each.shown();
            expect(shown, hasLength(2));
            expect(shown, hasBoth('first', 'second'));
          }
          // One that comes later gets the same from the same files.
          final late = device();
          await late.run();
          expect(await late.everything(), await a.everything());
        });
      }
    }

    test('loses nothing to what the other one writes after that', () async {
      final (a, twin, id) = await twins(asVersion100: true);
      await a.write('first', id: id);
      await a.run();
      await a.write('first, and more', id: id);
      await a.run();
      await twin.write('second', id: id);
      final c = device();
      await settle([twin, a, c]);
      final shown = [for (final entry in await c.shown()) entry.split(': ')[1]];
      expect(shown, containsAll(['first, and more', 'second']));
    });
  });

  test('a device that was put back leaves no copies of what it knew', () async {
    final a = device();
    final b = device();
    final id = await a.write('one');
    await settle([a, b]);
    final old = await a.copy();
    old.storage.before = (request) {
      if (request.startsWith('write ops.')) {
        throw const StorageException(StorageProblem.offline);
      }
    };
    // Two files that never arrive, and one that isn't sealed yet.
    for (final text in ['two', 'three']) {
      await old.write(text, id: id);
      await expectLater(old.run(), _fails(StorageProblem.offline));
    }
    await old.write('four', id: id);
    old.storage.before = null;
    await a.write('something else');
    await a.run();
    // Its numbers are taken by now, so it goes on as a new device.
    await old.run();
    await settle([a, b, old]);
    expect(await b.shown(), ['Title: four', 'Title: something else']);
  });

  group('clocks:', () {
    test('one that is far ahead gives a warning, and still counts', () async {
      final a = device();
      final b = device()..ahead = const Duration(hours: 2);
      await a.run();
      await b.write('from the future');
      await b.run();
      final [problem] = await a.run();
      expect(problem, isA<WrongClock>());
      expect(problem.deviceId, await b.sync.deviceId());
      final ahead = (problem as WrongClock).ahead;
      expect(ahead.inMinutes, inInclusiveRange(118, 120));
      expect(await a.shown(), ['Title: from the future']);

      // Later changes here still come after it.
      final version = await a.write('later');
      await a.run();
      expect(await b.run(), isEmpty);
      final row = await (b.database.select(
        b.database.entries,
      )..where((row) => row.id.equals(version))).getSingle();
      expect(Hlc.parse(row.updatedHlc).aheadOf(a.now()).inHours, 1);
      // Nobody blames A for that.
      final c = device();
      final problems = await c.run();
      expect(
        [for (final problem in problems) problem.deviceId],
        [await b.sync.deviceId()],
      );
    });

    test('a few minutes are nothing', () async {
      final a = device();
      final b = device()..ahead = const Duration(minutes: 5);
      await b.write('soon');
      await b.run();
      expect(await a.run(), isEmpty);
    });
  });

  group('keyring:', () {
    test('what another device has changed in it is taken over', () async {
      final a = device();
      final b = device();
      await a.run();
      await b.run();
      a.keyring.shared = utf8.encode('a new password');
      // The one from the folder would win over it with this simple one.
      folder['keyring.enc'].bytes = a.keyring.shared;
      await b.run();
      expect(utf8.decode(b.keyring.shared), 'a new password');
    });

    test('a damaged one is replaced', () async {
      final a = device();
      final b = device();
      await a.write('one');
      await a.run();
      final mine = folder.names.singleWhere((name) => name.contains('device.'));
      for (final damagesAll in [false, true]) {
        folder['keyring.enc'].bytes = utf8.encode('damaged');
        if (damagesAll) folder[mine].bytes = utf8.encode('damaged');
        await b.run();
        expect(utf8.decode(folder['keyring.enc'].bytes), 'the keyring');
        expect(await b.shown(), ['Title: one']);
      }
    });

    test('but not that of another journal', () async {
      final a = device();
      await a.write('one');
      await a.run();
      folder['keyring.enc'].bytes = utf8.encode('damaged');
      final before = folder.names;
      final other = SyncDevice(
        sealerFor(await VaultCrypto.load(), keyId: 2),
        folder,
      );
      await other.write('two');
      await expectLater(other.run(), throwsA(isA<KeyringUnreadable>()));
      expect(folder.names, before);
      expect(utf8.decode(folder['keyring.enc'].bytes), 'damaged');
    });

    group('a missing one', () {
      late SyncDevice a;

      setUp(() async {
        a = device();
        await a.write('one');
        await a.run();
        folder.pass(const Duration(days: 31));
        await a.write('two');
        await a.run();
        expect(folder.snapshots, hasLength(1));
        folder.remove('keyring.enc');
      });

      void keepOnly(String start) =>
          folder.files.removeWhere((file) => !file.name.startsWith(start));

      Future<void> expectStop(SyncDevice device) async {
        List<(String, String)> all() => [
          for (final file in folder.files)
            (file.name, latin1.decode(file.bytes)),
        ];
        final before = all();
        await device.write('two');
        await expectLater(device.run(), throwsA(isA<KeyringUnreadable>()));
        expect(all(), before);
      }

      // Whatever is left of it.
      for (final start in ['', 'device.', 'ops.', 'snap.']) {
        test('is only put back by its own journal ($start*)', () async {
          keepOnly(start);
          final other = SyncDevice(
            sealerFor(await VaultCrypto.load(), keyId: 2),
            folder,
          );
          await expectStop(other);
          expect(await a.run(), isEmpty);
          expect(utf8.decode(folder['keyring.enc'].bytes), 'the keyring');
        });
      }

      test('is put back by a device that is new there', () async {
        final b = device();
        expect(await b.run(), isEmpty);
        expect(folder.names, contains('keyring.enc'));
        expect(await b.shown(), hasLength(2));
      });

      test('stays missing if nothing says whose the rest is', () async {
        for (final file in folder.files) {
          file.bytes = utf8.encode('damaged');
        }
        await expectStop(a);
      });
    });

    test('two at once: the first one counts', () async {
      final a = device();
      final b = device()..keyring.shared = utf8.encode('another');
      b.storage.after = (request) async {
        if (request != 'list') return;
        b.storage.after = null;
        folder.files.add(
          MemoryFile('keyring.enc', a.keyring.shared, folder.now),
        );
      };
      await b.run();
      expect(utf8.decode(b.keyring.shared), 'the keyring');
    });
  });

  group('a new version of the app:', () {
    late SyncDevice mac, phone;

    setUp(() async {
      mac = device();
      phone = device();
      await mac.write('one');
      await mac.run();
    });

    test('is found before anything else is done', () async {
      final note = folder.putUpdate(sealer);
      final found = <KnownUpdate?>[];
      late List<String> requests;
      final problems = await phone
          .engine(
            onUpdate: (update) {
              found.add(update);
              requests = [...phone.storage.requests];
            },
          )
          .sync();
      expect(problems, isEmpty);
      expect(found.single!.note, note);
      expect(requests, ['list', 'read update.enc']);
      expect(await phone.sync.update(), found.single);
      expect(await phone.shown(), ['Title: one']);
    });

    test('is found if only that one can read the keyring', () async {
      await phone.run();
      final note = folder.putUpdate(sealer);
      folder['keyring.enc'].bytes = utf8.encode('newer');
      await expectLater(
        phone.run(),
        throwsA(
          isA<KeyringUnreadable>().having((it) => it.isNewer, 'newer', isTrue),
        ),
      );
      expect((await phone.sync.update())!.note, note);
    });

    test('is found if only that one can read the changes', () async {
      await phone.run();
      await mac.write('two');
      await mac.run();
      folder[folder.ops.last].bytes[4] = 2;
      final note = folder.putUpdate(sealer);
      final [problem] = await phone.run();
      expect(
        (problem as UnreadableChanges).reason,
        SealedFileProblem.newerVersion,
      );
      expect((await phone.sync.update())!.note, note);
    });

    test('its note is read once', () async {
      final note = folder.putUpdate(sealer);
      await phone.run();
      phone.storage.requests.clear();
      final found = <KnownUpdate?>[];
      await phone.engine(onUpdate: found.add).sync();
      expect(phone.storage.requests, ['list']);
      expect(found, isEmpty);
      expect((await phone.sync.update())!.note, note);

      final next = folder.putUpdate(sealer, version: '1.3.0', build: 6);
      await phone.engine(onUpdate: found.add).sync();
      expect(found.single!.note, next);
      expect((await phone.sync.update())!.note, next);
    });

    test('is forgotten when it is gone', () async {
      folder.putUpdate(sealer);
      await phone.run();
      folder.removeUpdates();
      final found = <KnownUpdate?>[];
      for (var times = 0; times < 2; times++) {
        await phone.engine(onUpdate: found.add).sync();
      }
      expect(found, [null]);
      expect(await phone.sync.update(), isNull);
    });

    test('holds nothing up if its note is damaged', () async {
      folder.putUpdate(sealer);
      folder['update.enc'].bytes[100] ^= 1;
      await phone.write('two');
      expect(await phone.run(), isEmpty);
      expect(await phone.shown(), ['Title: one', 'Title: two']);
      expect(await mac.run(), isEmpty);
      expect(await mac.shown(), ['Title: one', 'Title: two']);

      expect((await phone.sync.update())!.note, isNull);
      phone.storage.requests.clear();
      await phone.run();
      expect(phone.storage.requests, ['list']);
      // It only has to be sent again.
      final note = folder.putUpdate(sealer);
      await phone.run();
      expect((await phone.sync.update())!.note, note);
    });

    test('has to be sent again if another journal has replaced it', () async {
      folder.putUpdate(sealerFor(await VaultCrypto.load(), keyId: 2));
      expect(await phone.run(), isEmpty);
      expect(await phone.shown(), ['Title: one']);
      expect(await phone.sync.update(), isNotNull);
      expect((await phone.sync.update())!.note, isNull);
    });

    test('is none if another journal has the folder', () async {
      folder.putUpdate(sealer);
      await phone.run();
      folder.empty();
      final other = sealerFor(await VaultCrypto.load(), keyId: 2);
      final its = SyncDevice(other, folder);
      its.keyring.shared = utf8.encode('of another journal');
      await its.write('two');
      await its.run();
      folder.putUpdate(other, version: '1.3.0', build: 6);

      final found = <KnownUpdate?>[];
      for (var times = 0; times < 2; times++) {
        await expectLater(
          phone.engine(onUpdate: found.add).sync(),
          throwsA(isA<OtherJournal>()),
        );
      }
      expect(found, [null]);
      expect(await phone.sync.update(), isNull);
    });

    test('nor if its note can not be fetched', () async {
      final note = folder.putUpdate(sealer);
      for (final problem in [StorageProblem.refused, StorageProblem.missing]) {
        phone.storage.before = (request) {
          if (request == 'read update.enc') throw StorageException(problem);
        };
        final text = await phone.write(problem.name);
        expect(await phone.run(), isEmpty);
        expect(await phone.shown(), contains('Title: ${problem.name}'));
        expect(await phone.sync.update(), isNull);
        await phone.delete(text);
      }
      // The next sync tries again.
      phone.storage.before = null;
      await phone.run();
      expect((await phone.sync.update())!.note, note);
    });

    test('nor if someone is leaving', () async {
      final note = folder.putUpdate(sealer);
      phone.storage.requests.clear();
      await phone.engine(isLeaving: true).sync();
      expect(phone.storage.requests, isNot(contains('read update.enc')));
      expect(await phone.sync.update(), isNull);
      await phone.run();
      expect((await phone.sync.update())!.note, note);
    });

    test('a sync can still be stopped there', () async {
      folder.putUpdate(sealer);
      final engine = phone.engine();
      phone.storage
        ..requests.clear()
        ..after = (request) {
          if (request == 'read update.enc') engine.stop();
        };
      await expectLater(engine.sync(), throwsA(isA<SyncStopped>()));
      expect(phone.storage.requests, ['list', 'read update.enc']);
      expect(await phone.sync.update(), isNull);
    });

    test('says nothing about whose folder it is', () async {
      await phone.run();
      folder.putUpdate(sealer);
      // Google has deleted everything, and then an update was sent.
      folder.files.removeWhere((file) => !file.name.startsWith('update.'));
      folder['update.enc'].bytes[100] ^= 1;
      expect(await phone.run(), isEmpty);
      expect(folder.names, containsAll(['keyring.enc', 'update.enc']));
      final other = device();
      expect(await other.run(), isEmpty);
      expect(await other.shown(), ['Title: one']);
    });

    test('is left alone by everything else', () async {
      folder.putUpdate(sealer);
      final before = {
        for (final file in folder.files)
          if (file.name.startsWith('update.')) file.name: [...file.bytes],
      };
      folder.pass(const Duration(days: 31));
      await phone.write('two');
      await settle([mac, phone]);
      await phone.engine(sendsAll: true).sync();
      expect(before, hasLength(2));
      expect({
        for (final file in folder.files)
          if (file.name.startsWith('update.')) file.name: file.bytes,
      }, before);
    });
  });

  group('a conflict copy can be used before it is sent:', () {
    late SyncDevice a, b;
    late String id;
    late String copy;

    setUp(() async {
      a = device();
      b = device();
      id = await a.write('one');
      await settle([a, b]);
      final page = (await a.journal.readEntry(id))!;
      await b.write('from B', id: id);
      await b.run();
      await a.run();
      // Someone was writing in it on A when that came in.
      folder.pass(const Duration(minutes: 1));
      await a.journal.saveEntry(
        id,
        page.content.copyWith(body: EntryBody.plain('from A')),
        madeFrom: page.stamp,
      );
      expect(await a.shown(), [
        'Title (conflict copy): from B',
        'Title: from A',
      ]);
      copy = (await a.database.select(a.database.entries).get())
          .singleWhere((row) => row.id != id)
          .id;
    });

    test('it stays deleted', () async {
      await a.delete(copy);
      await settle([a, b]);
      expect(await b.shown(), ['Title: from A']);
    });

    test('it stays changed', () async {
      await a.write('more', id: copy, title: 'Mine');
      await a.write('even more', id: copy, title: 'Mine');
      await settle([a, b]);
      expect(await b.shown(), ['Mine: even more', 'Title: from A']);
    });

    test('it stays as it is', () async {
      await settle([a, b]);
      expect(await b.shown(), await a.shown());
      expect(await b.shown(), hasLength(2));
    });
  });

  group('imports on two devices:', () {
    late SyncDevice a, b;
    setUp(() {
      a = device();
      b = device();
    });

    ImportedJournal from(String ref) => ImportedJournal(
      source: EntrySource.diaro,
      entries: [
        ImportedEntry(
          ref: ref,
          day: const Day(2025, 6, 8),
          time: const ClockTime(21, 0),
          title: 'A walk',
          text: 'By the river.',
          folder: 'Walks',
          tags: const ['river'],
        ),
      ],
    );

    Future<int> import(SyncDevice device, String ref) {
      folder.pass(const Duration(minutes: 1));
      return addNew(device.journal, from(ref));
    }

    test('the same file is there once', () async {
      expect(await import(a, 'a'), 1);
      expect(await import(b, 'a'), 1);
      await settle([a, b]);
      expect(await a.shown(), ['A walk: By the river.']);
      expect(await a.journal.watchFolders().first, hasLength(1));
      expect(await a.journal.watchTags().first, hasLength(1));
      // Nor does it come back with the next import.
      expect(await import(b, 'a'), 0);
    });

    test('what somebody has written in one of them is kept', () async {
      await import(a, 'a');
      final id = (await a.database.select(a.database.entries).getSingle()).id;
      await a.write('By the sea.', id: id, title: 'A run');
      await import(b, 'a');
      await settle([a, b]);
      expect(await a.shown(), [
        'A run (conflict copy): By the sea.',
        'A walk: By the river.',
      ]);
    });

    // The first device has the entry from a CSV file already, so it only notes
    // that the backup has it too. That must not delete it for the other one.
    for (final skipsFirst in [true, false]) {
      final order = skipsFirst ? 'first' : 'last';
      test('one that is skipped here stays there, synced $order', () async {
        await import(a, 'csv:1');
        expect(await import(a, 'a'), 0);
        expect(await import(b, 'a'), 1);
        await (skipsFirst ? a : b).run();
        await settle([a, b]);
        expect(await a.shown(), hasLength(2));

        // Whoever deletes it means it.
        final id = (await b.database.select(b.database.entries).get())
            .firstWhere((row) => row.sourceRef == 'a')
            .id;
        await b.delete(id);
        await settle([a, b]);
        expect(await a.shown(), ['A walk: By the river.']);
        expect(await import(a, 'a'), 0);
      });
    }
  });

  test('a short note and a long entry look the same', () async {
    final a = device();
    await a.journal.saveEntry(
      'note',
      const EntryContent(
        kind: EntryKind.quickNote,
        day: Day(2026, 12, 28),
        title: 'ten chars.',
      ),
    );
    await a.run();
    await a.write('x' * 1000);
    await a.run();
    final [note, entry] = folder.ops;
    expect(folder[note].bytes.length, folder[entry].bytes.length);
  });

  test('nothing in the folder can be read without the key', () async {
    final a = device();
    await a.journal.tagNamed('secrettag');
    await a.write('secrettext', title: 'secrettitle');
    await a.run();
    await a.write('secrettext again');
    folder.pass(const Duration(days: 31));
    await a.run();
    expect(folder.snapshots, isNotEmpty);
    for (final file in folder.files) {
      final text = latin1.decode(file.bytes);
      expect('${file.name} $text', isNot(contains('secret')));
      expect('${file.name} $text', isNot(contains('${Day.of(folder.now)}')));
    }
  });
}
