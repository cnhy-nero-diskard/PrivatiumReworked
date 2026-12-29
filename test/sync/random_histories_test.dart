import 'dart:math';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/ids.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/data/records.dart';
import 'package:privatium/sync/journal_sync.dart';
import 'package:privatium/sync/sealed_changes.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/sync/sync_engine.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/memory_storage.dart';
import '../support/sync_device.dart';

/// How many made-up histories to go through. More of them take
/// `--dart-define=histories=2000`, and the first is
/// `--dart-define=first_history=100`.
const _histories = int.fromEnvironment('histories', defaultValue: 60);
const _first = int.fromEnvironment('first_history');

/// Every name that somebody gave to a folder or tag, with the versions of all
/// the others that they knew about.
final class _GivenNames {
  final _all = <({NameRecord name, Map<String, String> known})>[];
  final _noted = <String>{};

  static Future<List<List<NameRecord>>> _in(JournalDatabase database) async => [
    [
      for (final row in await database.select(database.folders).get())
        FolderRecord(row),
    ],
    [
      for (final row in await database.select(database.tags).get())
        TagRecord(row),
    ],
  ];

  /// Notes what somebody has just changed in [database].
  Future<void> note(JournalDatabase database) async {
    for (final names in await _in(database)) {
      final known = {for (final name in names) name.id: name.hlc};
      for (final name in names) {
        if (name.isDeleted || !_noted.add('${name.id} ${name.hlc}')) continue;
        _all.add((name: name, known: known));
      }
    }
  }

  /// Whether two of them had the same name, and neither device could know.
  bool _wereTheSame(String one, String other) => _all.any(
    (a) =>
        a.name.id == one &&
        _all.any(
          (b) =>
              b.name.id == other &&
              a.name.nameKey == b.name.nameKey &&
              (a.known[other] ?? '').compareTo(b.name.hlc) < 0 &&
              (b.known[one] ?? '').compareTo(a.name.hlc) < 0,
        ),
  );

  /// Checks that only those have become one in [database] that were the same.
  Future<void> check(JournalDatabase database) async {
    for (final names in await _in(database)) {
      for (final name in names) {
        if (name.mergedInto case final other?) {
          expect(_wereTheSame(name.id, other), isTrue, reason: name.type);
        }
      }
      final live = [
        for (final name in names)
          if (!name.isDeleted) name.nameKey,
      ];
      expect(live.toSet(), hasLength(live.length));
    }
  }
}

/// What the users of a journal have in common.
final class _History {
  _History(this.random, {required this.writers});

  final Random random;

  /// For the ids that stamps have, so that a seed is always the same history.
  final Random writers;
  final folder = MemoryFolder();
  final names = _GivenNames();

  /// Every text that somebody wrote and nobody has changed or deleted since,
  /// while seeing it. None of them may get lost, and no other may come back.
  final unreplaced = <String>{};
}

/// A device whose user does something at random.
final class _User {
  _User(this.name, this.device, this._history);

  final String name;
  SyncDevice device;
  final _History _history;

  Random get random => _history.random;
  Set<String> get unreplaced => _history.unreplaced;
  _GivenNames get names => _history.names;

  /// The entry on the screen, as it was when it was opened.
  ({String id, EntryVersion version})? page;

  /// The device as it was some time ago, and what it hadn't sent yet.
  ({SyncDevice device, Set<String> unsent})? backup;

  int _texts = 0;

  JournalDatabase get _database => device.database;
  Journal get _journal => device.journal;

  T? _one<T>(List<T> all) =>
      all.isEmpty ? null : all[random.nextInt(all.length)];

  Future<String?> _liveEntry() async {
    final rows = await _database.select(_database.entries).get();
    final live = [
      for (final row in rows)
        if (row.deletedHlc == null) row,
    ];
    // Only conflict copies have a title here. There aren't many, and all kinds
    // of things can happen to them.
    final copies = [...live.where((row) => row.title.isNotEmpty)];
    return _one(copies.isNotEmpty && random.nextBool() ? copies : live)?.id;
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
        await _named(
          () => _journal.tagNamed(_one(['Work', 'work ', 'home', 'Sun'])!),
        );
      case 14:
        if (await _tag() case final tag?) {
          if (random.nextInt(3) == 0) return _journal.deleteTag(tag);
          await _renameTag(tag, _one(['WORK', 'Home', 'moon'])!);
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
          if (random.nextInt(3) == 0) return _journal.deleteFolder(folder);
          await _renameFolder(
            folder,
            _one(['Trips', 'TRIPS', 'Diary', 'Other'])!,
          );
        }
      case 17:
        await _swapNames();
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
    await names.note(_database);
  }

  Future<void> _renameTag(String tag, String name) =>
      _named(() => _journal.renameTag(tag, name));

  Future<void> _renameFolder(String folder, String name) => _named(
    () => _journal.changeFolder(
      folder,
      name: name,
      color: random.nextInt(0x1000000),
    ),
  );

  /// Lets two of them change names with each other, or almost. There can be a
  /// sync in between, unless this [isDuring] one.
  Future<void> _swapNames({bool isDuring = false}) async {
    final (all, rename) = random.nextBool()
        ? (
            [
              for (final item in await _journal.watchTags().first)
                (item.tag.id, item.tag.name),
            ],
            _renameTag,
          )
        : (
            [
              for (final item in await _journal.watchFolders().first)
                (item.folder.id, item.folder.name),
            ],
            _renameFolder,
          );
    if (all.length < 2) return;
    all.shuffle(random);
    final [(one, itsName), (other, otherName), ...] = all;
    Future<void> maybeSync() async {
      if (!isDuring && random.nextInt(4) == 0) await sync(careless: true);
    }

    await rename(one, 'for now');
    await maybeSync();
    await rename(other, itsName);
    await maybeSync();
    if (random.nextInt(4) > 0) await rename(one, otherName);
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
      final stamp = await _journal.deleteEntry(id, madeFrom: version.stamp);
      unreplaced.remove(version.content.body.text);
      // Someone can go on writing after they have emptied a new entry.
      final goesOn = random.nextInt(4) == 0;
      page = goesOn
          ? (id: id, version: (content: version.content, stamp: stamp!))
          : null;
    }
  }

  /// With [careless], the user goes on writing meanwhile, or locks the journal.
  /// And the connection is lost now and then, before or after something is done.
  Future<void> sync({bool careless = false, bool sendsAll = false}) async {
    final storage = device.storage;
    final folder = _history.folder;
    var writing = Future<void>.value();
    void disturb(String _) {
      if (random.nextInt(8) == 0) {
        final savesPage = random.nextInt(3) > 0;
        writing = writing.then(
          (_) => savesPage ? _save() : _swapNames(isDuring: true),
        );
      }
      if (random.nextInt(1000) == 0) folder.empty();
      if (random.nextInt(12) == 0) {
        throw const StorageException(StorageProblem.offline);
      }
    }

    storage
      ..before = careless ? disturb : null
      ..after = careless ? disturb : null;
    try {
      if (careless && random.nextInt(6) == 0) {
        final rest = await SealedChanges.of(device.sync, device.sealer);
        await rest?.send(storage);
      } else {
        problems = await device.engine(sendsAll: sendsAll).sync();
      }
    } on StorageException {
      expect(careless, isTrue);
    }
    await writing;
  }

  Future<void> backUp() async {
    final JournalSync(:hasChanges, :uploadFiles) = device.sync;
    final (:deviceId, :files) = await uploadFiles(most: 1 << 30);
    backup = (
      device: await device.copy(writerId: newDeviceId(random: _history.writers))
        ..ahead = device.ahead,
      unsent: {
        if (await hasChanges()) ...await _shownTexts(),
        // They are older, if someone has gone on writing since.
        for (final MapEntry(key: seq, value: file) in files.entries)
          for (final record in OpsBatch.open(
            device.sealer,
            file,
            deviceId: deviceId,
            seq: seq,
          ).records)
            if (record case EntryRecord(:final row)) row.bodyText,
      },
    );
  }

  /// Whether no other device goes by the same name, and nothing by that name is
  /// newer than this one. Until then, a copy of a device finds out by what is
  /// listed.
  Future<bool> hasOwnName(Iterable<_User> all) async {
    final id = await device.sync.deviceId();
    for (final other in all) {
      if (other == this) continue;
      if (await other.device.sync.deviceId() == id) return false;
    }
    final folder = _history.folder;
    final last = (await device.sync.cursors())[id] ?? 0;
    if (folder.names.contains(SyncFileName.ops(id, last + 1))) return false;
    // It can have sealed something by a number that is taken.
    for (final seq in await device.sync.uploads()) {
      final name = SyncFileName.ops(id, seq);
      final mine = await device.sync.uploadFile(seq);
      if (folder.names.contains(name) &&
          !listEquals(folder[name].bytes, mine)) {
        return false;
      }
    }
    return true;
  }

  Future<List<String>> _shownTexts() async => [
    for (final entry in await device.shown())
      entry.substring(entry.indexOf(': ') + 2),
  ];

  /// What was wrong the last time.
  List<SyncProblem> problems = const [];
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  for (var seed = _first; seed < _first + _histories; seed++) {
    test('history $seed', () async {
      final random = Random(seed);
      final sealer = sealerFor(await VaultCrypto.load());
      final history = _History(random, writers: Random(seed ^ 0x2545f491));
      final _History(:folder, :names, :unreplaced) = history;
      final users = [
        for (var at = 0; at < 2 + seed % 2; at++)
          _User(
            'ABC'[at],
            SyncDevice(
              sealer,
              folder,
              database: JournalDatabase(
                NativeDatabase.memory(),
                writerId: newDeviceId(random: history.writers),
              ),
            ),
            history,
          ),
      ];
      for (final user in users) {
        // Of two stamps at the same time, it decides which one is higher.
        await user.device.database.writeMeta(
          JournalDatabase.deviceIdRow,
          newDeviceId(random: random),
        );
      }
      // One of them may be a little slow, or quick. And it may be a new one, to
      // which nothing happens before there is a lot already.
      users.last.device.ahead = Duration(seconds: random.nextInt(400) - 200);
      // In others, a clock is hours ahead for a while. After that, the device
      // and its copies go on from the same stamp. This has numbers of its own
      // too, like the damage below.
      final clocks = Random(seed ^ 0x5bd1e995);
      final hasWrongClock = clocks.nextInt(3) == 0;
      final startsAt = random.nextInt(3) == 0 ? random.nextInt(60) : 0;
      var wasHidden = false;
      // In some of them, snapshots get damaged. This has numbers of its own, so
      // that the others are the same as without it.
      final damage = Random(~seed);
      final getsDamaged = damage.nextInt(3) == 0;
      final damaged = <String>{};
      // What someone has replaced, but a copy of the device still had to send.
      final old = <String>{};
      final last = 60 + random.nextInt(60);
      for (var step = 0; step < last; step++) {
        final user = users[random.nextInt(users.length)];
        if (user == users[seed % 2 + 1] && step < startsAt) continue;
        await user.doSomething();
        // After that, some changes are only back once the device that made them
        // has synced to the end.
        expect(
          [
            for (final problem in user.problems)
              if (problem is! WrongClock &&
                  (problem is! UnreadableChanges || !problem.isSnapshot))
                problem,
          ],
          folder.wasEmptied || wasHidden || damaged.isNotEmpty
              ? everyElement(isA<MissingChanges>())
              : isEmpty,
        );
        if (damaged.isEmpty) {
          expect(user.problems, everyElement(isNot(isA<UnreadableChanges>())));
        }
        if (hasWrongClock && clocks.nextInt(6) == 0) {
          final device = users[clocks.nextInt(users.length)].device;
          device.ahead = clocks.nextBool()
              ? Duration.zero
              : Duration(hours: 1 + clocks.nextInt(3));
        }
        if (hasWrongClock && clocks.nextInt(12) == 0) {
          if (folder.snapshots.lastOrNull case final late?) {
            folder.hidden.add(late);
          }
        }
        if (getsDamaged && damage.nextInt(8) == 0) {
          if (folder.snapshots.lastOrNull case final newest?
              when damaged.add(newest)) {
            folder[newest].bytes[100] ^= 1;
          }
        }
        switch (random.nextInt(150)) {
          case 0:
            folder.empty();
          case < 4:
            // The next change brings a snapshot.
            folder.pass(const Duration(days: 31));
          case < 10 when folder.ops.isNotEmpty:
            // It can take a while until a file is listed.
            final late = folder.ops.reversed.take(3).toList()..shuffle(random);
            var haveOwnNames = true;
            for (final user in users) {
              haveOwnNames = haveOwnNames && await user.hasOwnName(users);
            }
            if (haveOwnNames) {
              folder.hidden.add(late.first);
              wasHidden = true;
            }
          case < 30:
            folder.hidden.clear();
          case < 34:
            await user.backUp();
          case < 40:
            if (user.backup case (:final device, :final unsent)?) {
              user.backup = null;
              old.addAll(unsent);
              folder.hidden.clear();
              // With damage, nobody else may have what only this device had.
              if (random.nextInt(3) == 0 || damaged.isNotEmpty) {
                // Both go on, such as on an old and a new Mac.
                users.add(_User('${user.name}$step', device, history));
              } else {
                // What only this device had would be gone.
                for (final user in [...users, ...users]) {
                  await user.sync();
                }
                user
                  ..device = device
                  ..page = null;
              }
            }
        }
      }

      folder.hidden.clear();
      if (damaged.isNotEmpty) {
        for (final user in users) {
          await user.sync(sendsAll: true);
        }
      }
      for (var round = 0; round < 4; round++) {
        for (final user in users) {
          await user.sync();
        }
      }
      await names.check(users.first.device.database);
      final everything = {...await users.first.device.everything()};
      for (final user in users) {
        expect(user.problems, isEmpty);
        final others = {...await user.device.everything()};
        final onlyHere = everything.difference(others);
        final onlyThere = others.difference(everything);
        expect([...onlyHere, '---', ...onlyThere], ['---']);
        final texts = await user._shownTexts();
        expect(texts, containsAll(unreplaced));
        expect(texts.toSet(), hasLength(texts.length), reason: 'none is twice');
        expect({...unreplaced, ...old}, containsAll(texts));
        // It has nothing more to say.
        user.device.storage.requests.clear();
        await user.sync();
        expect(user.device.storage.requests, ['list']);
      }
    });
  }
}
