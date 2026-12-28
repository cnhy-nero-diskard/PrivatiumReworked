import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../data/changes.dart';
import '../data/ids.dart';
import '../data/journal_database.dart';
import '../data/merge.dart';
import '../data/records.dart';
import 'hlc.dart';
import 'sealed_file.dart';
import 'sync_files.dart';

/// What sync reads from the journal and writes in it.
final class JournalSync {
  JournalSync(this._database, {this._now = DateTime.now});

  final JournalDatabase _database;
  final DateTime Function() _now;
  late final _changes = Changes(_database, _now);
  late final _merge = Merge(_database, _changes);

  /// What the other devices know this one by.
  Future<String> deviceId() => explained(_changes.deviceId());

  /// The number of the last file of each device whose changes are in the
  /// journal. For this device, it is the last one that was sealed.
  Future<Map<String, int>> cursors() => explained(_cursors());

  Future<Map<String, int>> _cursors() async => {
    for (final row in await _database.select(_database.syncCursor).get())
      row.deviceId: row.lastSeqApplied,
  };

  Future<void> _setCursor(String deviceId, int seq) => _database
      .into(_database.syncCursor)
      .insertOnConflictUpdate(
        SyncCursorRow(deviceId: deviceId, lastSeqApplied: seq),
      );

  // From this device

  /// The number of the last change that is waiting to be sealed, or null if
  /// there is none.
  Future<int?> lastWaiting() async {
    final last = _database.outbox.seq.max();
    final row = await explained(
      (_database.selectOnly(_database.outbox)..addColumns([last])).getSingle(),
    );
    return row.read(last);
  }

  /// Whether anything still has to be uploaded.
  Future<bool> hasChanges() async =>
      await lastWaiting() != null || (await uploads()).isNotEmpty;

  /// How many changes up to number [last] are waiting to be sealed.
  Future<int> countWaiting(int last) async {
    final count = _database.outbox.seq.count();
    final row = await explained(
      (_database.selectOnly(_database.outbox)
            ..addColumns([count])
            ..where(_database.outbox.seq.isSmallerOrEqualValue(last)))
          .getSingle(),
    );
    return row.read(count)!;
  }

  /// Seals the next file with changes, if there are any up to number [last]. It
  /// has as many as fit into [FileSealer.largestBucket].
  ///
  /// From then on, the changes are in that file and not in the outbox. The file
  /// stays the same until it has arrived, so nothing is uploaded in two ways.
  Future<bool> sealNext(FileSealer sealer, {required int last}) =>
      _database.change(() async {
        final waiting =
            await (_database.select(_database.outbox)
                  ..where((row) => row.seq.isSmallerOrEqualValue(last))
                  ..orderBy([(row) => OrderingTerm.asc(row.seq)])
                  ..limit(1000))
                .get();
        if (waiting.isEmpty) return false;
        final records = EncodedRecords();
        var done = 0;
        for (final row in waiting) {
          final fits = records.add(
            row.recordType,
            jsonDecode(row.payload) as Map<String, Object?>,
            // One that is too long for that gets a longer file, by itself.
            mostBytes: records.isEmpty ? null : FileSealer.mostText,
          );
          if (!fits) break;
          done = row.seq;
        }

        final deviceId = await _changes.deviceId();
        final seq = ((await _cursors())[deviceId] ?? 0) + 1;
        final file = OpsBatch.seal(
          sealer,
          deviceId: deviceId,
          seq: seq,
          records: records,
        );
        await _database
            .into(_database.uploads)
            .insert(UploadRow(seq: seq, file: file));
        await _setCursor(deviceId, seq);
        await (_database.delete(
          _database.outbox,
        )..where((row) => row.seq.isSmallerOrEqualValue(done))).go();
        return true;
      });

  /// The numbers of the files that may not have arrived yet, in their order.
  Future<List<int>> uploads() => explained(_uploadNumbers());

  Future<Uint8List> uploadFile(int seq) => explained(_uploadFile(seq));

  Future<Uint8List> _uploadFile(int seq) async {
    final row = await (_database.select(
      _database.uploads,
    )..where((row) => row.seq.equals(seq))).getSingle();
    return row.file;
  }

  Future<List<int>> _uploadNumbers() async {
    final uploads = _database.uploads;
    final rows =
        await (_database.selectOnly(uploads)
              ..addColumns([uploads.seq])
              ..orderBy([OrderingTerm.asc(uploads.seq)]))
            .get();
    return [for (final row in rows) row.read(uploads.seq)!];
  }

  /// Forgets the file with number [seq], which has arrived.
  Future<void> haveUploaded(int seq) => _database.change(
    () => (_database.delete(
      _database.uploads,
    )..where((row) => row.seq.equals(seq))).go(),
  );

  /// Gives this copy of the journal a new name for the other devices. That is
  /// for when another copy has gone on under the old one, such as after a Mac was
  /// put back to how it was a week ago. What that copy has done since is then
  /// from another device, and is read like that.
  Future<void> becomeNewDevice(FileSealer sealer) => _database.change(() async {
    final old = await _changes.deviceId();
    final numbers = await _uploadNumbers();
    for (final seq in numbers) {
      final batch = OpsBatch.open(
        sealer,
        await _uploadFile(seq),
        deviceId: old,
        seq: seq,
      );
      for (final SyncRecord(:type, :id) in batch.records) {
        if (await _changes.isWaiting(type, id)) continue;
        await _changes.queue(type, id, await _record(type, id));
      }
    }
    if (numbers.isNotEmpty) {
      await _setCursor(old, numbers.first - 1);
      await _database.delete(_database.uploads).go();
    }
    await _database.writeMeta(JournalDatabase.deviceIdRow, newDeviceId());
  });

  /// Forgets all that sync has done, as if no other device had seen any of this
  /// journal, and puts everything in the outbox. That is for when it becomes part
  /// of another journal.
  Future<void> startOver() => _database.change(() async {
    for (final table in <TableInfo<Table, Object?>>[
      _database.outbox,
      _database.uploads,
      _database.syncCursor,
    ]) {
      await _database.delete(table).go();
    }
    await (_database.delete(
      _database.meta,
    )..where((row) => row.key.like('$_rows%'))).go();
    await _database.writeMeta(JournalDatabase.deviceIdRow, newDeviceId());
    await _database
        .update(_database.entries)
        .write(const EntriesCompanion(baseHlc: Value(null)));

    Future<void> queueAll(
      String type,
      Iterable<Map<String, Object?>> records,
    ) => _database.batch(
      (batch) => batch.insertAll(_database.outbox, [
        for (final record in records)
          _changes.outboxRow(type, record['id']! as String, record),
      ]),
    );
    final folders = await _database.select(_database.folders).get();
    await queueAll(RecordType.folder, folders.map(folderRecord));
    final tags = await _database.select(_database.tags).get();
    await queueAll(RecordType.tag, tags.map(tagRecord));
    await _eachFewEntries(
      (some) => queueAll(RecordType.entry, some.map(entryRecord)),
    );
  });

  /// Calls [use] with every entry, a few at a time, so that the app can draw in
  /// between.
  Future<void> _eachFewEntries(
    FutureOr<void> Function(List<EntryRow> some) use,
  ) async {
    for (var last = 0; ;) {
      final some =
          await (_database.select(_database.entries)
                ..where((row) => row.localId.isBiggerThanValue(last))
                ..orderBy([(row) => OrderingTerm.asc(row.localId)])
                ..limit(100))
              .get();
      if (some.isEmpty) return;
      await use(some);
      last = some.last.localId;
    }
  }

  /// A record as it is now.
  Future<Map<String, Object?>> _record(String type, String id) async {
    switch (type) {
      case RecordType.entry:
        final entries = _database.select(_database.entries)
          ..where((row) => row.id.equals(id));
        return entryRecord(await entries.getSingle());
      case RecordType.folder:
        final folders = _database.select(_database.folders)
          ..where((row) => row.id.equals(id));
        return folderRecord(await folders.getSingle());
      default:
        final tags = _database.select(_database.tags)
          ..where((row) => row.id.equals(id));
        return tagRecord(await tags.getSingle());
    }
  }

  // From other devices

  /// Adds what is in the next file of another device, all of it or nothing.
  /// Returns the newest stamp in it that is straight from that device's clock.
  Future<Hlc?> addOps(OpsBatch batch) => _database.change(() async {
    final last = (await _cursors())[batch.deviceId] ?? 0;
    if (batch.seq != last + 1) throw StateError('That is not the next file.');
    await _haveSeen(batch.records);
    for (final record in batch.records) {
      await _merge.add(record);
    }
    await _setCursor(batch.deviceId, batch.seq);
    return _newestFromClock(batch.records);
  });

  /// Adds what is in a snapshot, and goes on from there.
  ///
  /// It can be long, so it is written in parts, and someone can go on writing in
  /// the meantime. If it is cut off, it starts over the next time, which changes
  /// nothing about what is there already. Returns the same as [addOps].
  Future<Hlc?> addSnapshot(Snapshot snapshot) async {
    final Snapshot(:covers, :records) = snapshot;
    final before = await cursors();
    final knowsOurs = before.entries.every(
      (device) => (covers[device.key] ?? 0) >= device.value,
    );
    await _database.change(() => _haveSeen(records));
    for (var done = 0; done < records.length; done += 200) {
      await _database.change(() async {
        for (final record in records.skip(done).take(200)) {
          await _merge.add(record, knowsOurs: knowsOurs);
        }
      });
    }
    await _database.change(() async {
      final cursors = await _cursors();
      for (final MapEntry(key: device, value: seq) in covers.entries) {
        if (seq > (cursors[device] ?? 0)) await _setCursor(device, seq);
      }
    });
    return _newestFromClock(records);
  }

  Future<void> _haveSeen(List<SyncRecord> records) async {
    final newest = _newest(records.map((record) => Hlc.parse(record.hlc)));
    if (newest != null) await _changes.haveSeen(newest);
  }

  /// Only a stamp with 0 for a counter is straight from a clock. The others go
  /// on from an earlier one, even after that clock has been put right.
  static Hlc? _newestFromClock(List<SyncRecord> records) => _newest(
    records
        .map((record) => Hlc.parse(record.hlc))
        .where((stamp) => stamp.counter == 0),
  );

  static Hlc? _newest(Iterable<Hlc> stamps) => stamps.fold(
    null,
    (newest, stamp) =>
        newest == null || stamp.compareTo(newest) > 0 ? stamp : newest,
  );

  /// Everything there is, sealed as a snapshot.
  ///
  /// It is read a bit at a time, as nothing can be saved meanwhile. So there can
  /// be changes in it that came after what it covers. Whoever gets them early
  /// has them already when their file comes.
  Future<({String name, Uint8List file, Map<String, int> covers})> sealSnapshot(
    FileSealer sealer,
  ) => explained(
    Future(() async {
      final covers = await _cursors();
      final records = EncodedRecords();
      for (final row in await _database.select(_database.folders).get()) {
        records.add(RecordType.folder, folderRecord(row));
      }
      for (final row in await _database.select(_database.tags).get()) {
        records.add(RecordType.tag, tagRecord(row));
      }
      await _eachFewEntries((some) {
        for (final row in some) {
          records.add(RecordType.entry, entryRecord(row));
        }
      });
      // A stamp of its own, so that no two have the same name.
      final stamp = Hlc.parse(await _database.change(_changes.stamp));
      final name = SyncFileName.snapshot(stamp.deviceId, stamp);
      final file = Snapshot.seal(
        sealer,
        name,
        deviceId: stamp.deviceId,
        covers: covers,
        records: records,
      );
      return (name: name, file: file, covers: covers);
    }),
  );

  // What is worth remembering, in rows of the meta table

  static const _rows = 'sync.';
  static const _snapshotRow = '${_rows}snapshot';
  static const _deviceRow = '${_rows}device.';
  static const _signInRow = '${_rows}sign_in';
  static const _lastRow = '${_rows}last';
  static const _clocksRow = '${_rows}clocks';

  /// What the snapshot called [name] covers, if it is the last one that was read
  /// or written here.
  Future<Map<String, int>?> coversOf(String name) async {
    final known = await _database.readMeta(_snapshotRow);
    if (known == null) return null;
    final json = jsonDecode(known) as Map<String, Object?>;
    if (json['name'] != name) return null;
    return (json['covers']! as Map<String, Object?>).cast();
  }

  Future<void> rememberSnapshot(String name, Map<String, int> covers) =>
      _database.writeMeta(
        _snapshotRow,
        jsonEncode({'name': name, 'covers': covers}),
      );

  /// What the devices call themselves, by their ids, as far as this one knows.
  Future<Map<String, DeviceInfo>> devices() async {
    final rows = await explained(
      (_database.select(
        _database.meta,
      )..where((row) => row.key.like('$_deviceRow%'))).get(),
    );
    return {
      for (final row in rows)
        row.key.substring(_deviceRow.length): DeviceInfo.fromJson(
          jsonDecode(row.value) as Map<String, Object?>,
        ),
    };
  }

  Future<void> rememberDevice(String id, DeviceInfo device) =>
      _database.writeMeta('$_deviceRow$id', jsonEncode(device.toJson()));

  /// What gets into the shared folder without asking anyone. Null while sync is
  /// off.
  Future<String?> signIn() => _database.readMeta(_signInRow);

  Future<void> rememberSignIn(String? signIn) => signIn == null
      ? _database.deleteMeta(_signInRow)
      : _database.writeMeta(_signInRow, signIn);

  /// When the last sync was done, or null if there never was one.
  Future<DateTime?> lastDone() async =>
      switch (await _database.readMeta(_lastRow)) {
        null => null,
        final time => DateTime.parse(time),
      };

  Future<void> rememberDone(DateTime time) =>
      _database.writeMeta(_lastRow, time.toUtc().toIso8601String());

  /// The devices whose clock was wrong, and by how much, until someone has seen
  /// that.
  Future<Map<String, Duration>> wrongClocks() async => {
    if (await _database.readMeta(_clocksRow) case final known?)
      for (final MapEntry(:key, :value)
          in (jsonDecode(known) as Map<String, Object?>).entries)
        key: Duration(milliseconds: value! as int),
  };

  Future<void> rememberWrongClocks(Map<String, Duration> clocks) =>
      _database.writeMeta(
        _clocksRow,
        jsonEncode({
          for (final MapEntry(:key, :value) in clocks.entries)
            key: value.inMilliseconds,
        }),
      );
}
