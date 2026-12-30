import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/ids.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/data/records.dart';
import 'package:privatium/sync/journal_sync.dart';
import 'package:privatium/sync/sealed_file.dart';
import 'package:privatium/sync/sync_engine.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/vault_crypto.dart';

import 'memory_storage.dart';

/// Keyring for tests that aren't about it: every device has the same.
final class FixedKeyring implements SyncedKeyring {
  Uint8List shared = utf8.encode('the keyring');

  @override
  Uint8List sharedKeyring() => shared;

  @override
  Future<void> mergeKeyring(Uint8List shared) async {
    switch (utf8.decode(shared)) {
      case 'damaged':
        throw const KeyringUnreadable('damaged');
      case 'newer':
        throw const KeyringUnreadable('newer', isNewer: true);
      case 'of another journal':
        throw const OtherJournal();
    }
    this.shared = shared;
  }
}

/// Seals for one made-up journal.
FileSealer sealerFor(VaultCrypto crypto, {int keyId = 1}) => FileSealer(
  crypto,
  crypto.protect(Uint8List.fromList(List.filled(32, 7))),
  Uint8List.fromList(List.filled(16, keyId)),
);

/// A device that syncs, with a journal in memory and without a vault.
final class SyncDevice {
  SyncDevice(this.sealer, MemoryFolder shared, {JournalDatabase? database})
    : storage = MemoryStorage(shared),
      database = database ?? JournalDatabase(NativeDatabase.memory()) {
    addTearDown(this.database.close);
  }

  final FileSealer sealer;
  final MemoryStorage storage;
  final JournalDatabase database;
  final keyring = FixedKeyring();

  /// What it says about itself.
  DeviceInfo info = const DeviceInfo(name: 'Test', platform: 'test');

  /// How far its clock is ahead.
  Duration ahead = Duration.zero;

  DateTime now() => storage.folder.now.add(ahead);
  late final journal = Journal(database, now: now);
  late final sync = JournalSync(database, now: now);

  SyncEngine engine({
    bool isLeaving = false,
    bool sendsAll = false,
    void Function(SyncProgress progress)? onProgress,
    void Function(KnownUpdate? update)? onUpdate,
  }) => SyncEngine(
    journal: sync,
    sealer: sealer,
    storage: storage,
    keyring: keyring,
    device: info,
    isLeaving: isLeaving,
    sendsAll: sendsAll,
    onProgress: onProgress,
    onUpdate: onUpdate,
    now: now,
  );

  /// Syncs, and returns what was wrong.
  Future<List<SyncProblem>> run() => engine().sync();

  /// Writes an entry a minute later, and returns its id.
  Future<String> write(
    String text, {
    String? id,
    String title = 'Title',
    List<String> tagIds = const [],
    String? folderId,
  }) async {
    storage.folder.pass(const Duration(minutes: 1));
    final entry = id ?? newRecordId(now: now());
    await journal.saveEntry(
      entry,
      EntryContent(
        kind: EntryKind.entry,
        day: Day.of(now()),
        title: title,
        body: EntryBody.plain(text),
        tagIds: tagIds,
        folderId: folderId,
      ),
    );
    return entry;
  }

  Future<void> delete(String id) {
    storage.folder.pass(const Duration(minutes: 1));
    return journal.deleteEntry(id);
  }

  /// The entries that can be seen, as "title: text".
  Future<List<String>> shown() => shownIn(database);

  Future<List<String>> everything() => everythingIn(database);

  /// The same device as it is now, put back somewhere later. With [writerId],
  /// both write as version 1.0.0 did if this one has the same: see
  /// [asVersion100].
  Future<SyncDevice> copy({String? writerId}) async {
    final folder = await Directory.systemTemp.createTemp('privatium_copy_');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/journal.db');
    await database.customStatement('VACUUM INTO ?', [file.path]);
    return SyncDevice(
      sealer,
      storage.folder,
      database: JournalDatabase(NativeDatabase(file), writerId: writerId),
    );
  }

  /// A device whose stamps all have the same id, as in version 1.0.0. A copy of
  /// it that has that too can make the same ones.
  static Future<SyncDevice> asVersion100(
    FileSealer sealer,
    MemoryFolder shared,
  ) async {
    final id = newDeviceId();
    final database = JournalDatabase(NativeDatabase.memory(), writerId: id);
    await database.writeMeta(JournalDatabase.deviceIdRow, id);
    return SyncDevice(sealer, shared, database: database);
  }

  /// What the stamps of [asVersion100] have.
  String get writerId => database.writerId;
}

/// The entries of a journal that can be seen, as "title: text".
Future<List<String>> shownIn(JournalDatabase database) async => [
  for (final row in await database.select(database.entries).get())
    if (row.deletedHlc == null) '${row.title}: ${row.bodyText}',
]..sort();

/// All that the devices of a journal should agree on, tombstones included.
Future<List<String>> everythingIn(JournalDatabase database) async => [
  for (final row in await database.select(database.entries).get())
    jsonEncode(entryRecord(row)),
  for (final row in await database.select(database.folders).get())
    jsonEncode(folderRecord(row)),
  for (final row in await database.select(database.tags).get())
    jsonEncode(tagRecord(row)),
  // What drift keeps in step with the entries by itself.
  for (final row in await database.select(database.entryTags).get())
    jsonEncode(row.toJson()),
]..sort();
