import 'dart:math';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/ids.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/sync/sync_engine.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/memory_storage.dart';
import '../support/sync_device.dart';

/// How many made-up histories to go through. More of them take
/// `--dart-define=histories=2000`, and the first is
/// `--dart-define=first_history=100`.
const _histories = int.fromEnvironment('histories', defaultValue: 60);
const _first = int.fromEnvironment('first_history');

/// A device whose user does something at random.
final class _User {
  _User(this.name, this.device, this.random, this.unreplaced);

  final String name;
  final SyncDevice device;
  final Random random;

  /// Every text that somebody wrote and nobody has changed or deleted since,
  /// while seeing it. None of them may get lost.
  final Set<String> unreplaced;

  /// The entry on the screen, as it was when it was opened.
  ({String id, EntryVersion version})? page;

  int _texts = 0;

  JournalDatabase get _database => device.database;
  Journal get _journal => device.journal;

  T? _one<T>(List<T> all) =>
      all.isEmpty ? null : all[random.nextInt(all.length)];

  Future<String?> _liveEntry() async {
    final rows = await _database.select(_database.entries).get();
    return _one([
      for (final row in rows)
        if (row.deletedHlc == null) row.id,
    ]);
  }

  Future<String?> _tag() async =>
      _one([for (final tag in await _journal.watchTags().first) tag.tag.id]);

  Future<String?> _folder() async => _one([
    for (final folder in await _journal.watchFolders().first) folder.folder.id,
  ]);

  Future<void> doSomething() async {
    device.storage.folder.pass(Duration(seconds: random.nextInt(100)));
    switch (random.nextInt(20)) {
      case < 3:
        await _write();
      case < 8:
        await _open();
      case < 12:
        await _save();
      case 12:
        await _delete();
      case 13:
        await _journal.tagNamed(_one(['Work', 'work ', 'home', 'Sun'])!);
      case 14:
        if (await _tag() case final tag?) {
          if (random.nextBool()) return _journal.deleteTag(tag);
          await _named(
            () => _journal.renameTag(tag, _one(['WORK', 'Home', 'moon'])!),
          );
        }
      case 15:
        await _named(
          () => _journal.createFolder(
            name: _one(['Trips', 'trips', 'Diary'])!,
            color: random.nextInt(0x1000000),
          ),
        );
      case 16:
        if (await _folder() case final folder?) {
          if (random.nextBool()) return _journal.deleteFolder(folder);
          await _named(
            () => _journal.changeFolder(
              folder,
              name: _one(['Trips', 'TRIPS', 'Diary', 'Other'])!,
              color: random.nextInt(0x1000000),
            ),
          );
        }
      default:
        await sync(careless: true);
    }
  }

  Future<void> _named(Future<void> Function() change) async {
    try {
      await change();
    } on NameTaken {
      // Then not.
    }
  }

  Future<EntryContent> _changed(EntryContent content) async {
    final text = 'text ${_texts++} of $name';
    unreplaced.add(text);
    final tag = await _tag();
    final folder = await _folder();
    return content.copyWith(
      body: EntryBody.plain(text),
      tagIds: random.nextBool() ? null : [?tag],
      folderId: random.nextBool() ? null : () => folder,
    );
  }

  Future<void> _write() async {
    final id = await device.write('', title: '');
    final version = (await _journal.readEntry(id))!;
    await _journal.saveEntry(id, await _changed(version.content));
  }

  Future<void> _open() async {
    page = null;
    if (await _liveEntry() case final id?) {
      page = (id: id, version: (await _journal.readEntry(id))!);
    }
  }

  /// Someone may have been writing for a while, with a sync in between.
  Future<void> _save() async {
    if (page case (:final id, :final version)?) {
      final content = await _changed(version.content);
      final stamp = await _journal.saveEntry(
        id,
        content,
        madeFrom: version.stamp,
      );
      unreplaced.remove(version.content.body.text);
      page = (id: id, version: (content: content, stamp: stamp));
    }
  }

  Future<void> _delete() async {
    if (page case (:final id, :final version)?) {
      await _journal.deleteEntry(id, madeFrom: version.stamp);
      unreplaced.remove(version.content.body.text);
      page = null;
    }
  }

  /// With [careless], the connection is lost now and then, before or after
  /// something is done.
  Future<void> sync({bool careless = false}) async {
    final storage = device.storage;
    void maybeFail(String _) {
      if (random.nextInt(12) == 0) {
        throw const StorageException(StorageProblem.offline);
      }
    }

    storage
      ..before = careless ? maybeFail : null
      ..after = careless ? maybeFail : null;
    try {
      problems = await device.run();
    } on StorageException {
      expect(careless, isTrue);
    }
  }

  /// What was wrong the last time.
  List<SyncProblem> problems = const [];
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  for (var seed = _first; seed < _first + _histories; seed++) {
    test('history $seed', () async {
      final random = Random(seed);
      final sealer = sealerFor(await VaultCrypto.load());
      final folder = MemoryFolder();
      final unreplaced = <String>{};
      final users = [
        for (var at = 0; at < 2 + seed % 2; at++)
          _User('ABC'[at], SyncDevice(sealer, folder), random, unreplaced),
      ];
      for (final user in users) {
        // Of two stamps at the same time, it decides which one is higher.
        await user.device.database.writeMeta(
          JournalDatabase.deviceIdRow,
          newDeviceId(random: random),
        );
      }
      // One of them may be a little slow, or quick.
      users.last.device.ahead = Duration(seconds: random.nextInt(400) - 200);
      var wasEmptied = false;
      for (var steps = 60 + random.nextInt(60); steps > 0; steps--) {
        final user = users[random.nextInt(users.length)];
        await user.doSomething();
        // After that, some changes are only back once the device that made them
        // has synced to the end.
        expect(
          user.problems,
          wasEmptied ? everyElement(isA<MissingChanges>()) : isEmpty,
        );
        // Now and then, Privatium is removed from the Drive.
        if (random.nextInt(150) == 0) {
          folder.files.clear();
          wasEmptied = true;
        }
      }

      for (var round = 0; round < 4; round++) {
        for (final user in users) {
          await user.sync();
        }
      }
      final everything = await users.first.device.everything();
      for (final user in users) {
        expect(user.problems, isEmpty);
        final others = await user.device.everything();
        final onlyHere = {...everything}.difference({...others});
        final onlyThere = {...others}.difference({...everything});
        expect([...onlyHere, '---', ...onlyThere], ['---']);
        final texts = [
          for (final entry in await user.device.shown())
            entry.substring(entry.indexOf(': ') + 2),
        ];
        expect(texts, containsAll(unreplaced));
        expect(texts.toSet(), hasLength(texts.length), reason: 'none is twice');
        // It has nothing more to say.
        user.device.storage.requests.clear();
        await user.sync();
        expect(user.device.storage.requests, ['list']);
      }
    });
  }
}
