import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../data/changes.dart';
import '../data/ids.dart';
import '../data/journal_database.dart';
import '../data/merge.dart';
import '../data/records.dart';
import '../updates/update_note.dart';
import 'hlc.dart';
import 'sealed_file.dart';
import 'sync_files.dart';

/// What a device has said about itself, and the MD5 of the file that says it. That
/// is null if version 1.0.1 or older has read it, which didn't keep that.
typedef KnownDevice = ({DeviceInfo info, String? md5});

/// What update.enc says, and the MD5 of that file. The note is null if it can't
/// be read, so that it has to be sent again.
typedef KnownUpdate = ({UpdateNote? note, String md5});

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
      _database.change(() => _sealNext(sealer, last: last));

  Future<bool> _sealNext(FileSealer sealer, {required int last}) async {
    final outbox = _database.outbox;
    final isName = outbox.recordType.isIn([RecordType.folder, RecordType.tag]);
    Future<List<OutboxRow>> waiting(Expression<bool> which, {int? limit}) {
      final query = _database.select(outbox)
        ..where((_) => which)
        ..orderBy([(row) => OrderingTerm.asc(row.seq)]);
      if (limit != null) query.limit(limit);
      return query.get();
    }

    // Folders and tags go together, however many and however new. One of them
    // may have the name that another one had before, and whoever gets only the
    // first of these would take them for the same.
    final names = await waiting(isName);
    final entries = await waiting(
      isName.not() & outbox.seq.isSmallerOrEqualValue(last),
      limit: 1000,
    );
    if (entries.isEmpty && names.every((row) => row.seq > last)) return false;

    final records = EncodedRecords();
    bool add(OutboxRow row, {int? mostBytes}) => records.add(
      row.recordType,
      jsonDecode(row.payload) as Map<String, Object?>,
      mostBytes: mostBytes,
    );
    names.forEach(add);
    var done = 0;
    for (final row in entries) {
      // One that is too long for that gets a longer file, by itself.
      if (!add(row, mostBytes: records.isEmpty ? null : FileSealer.mostText)) {
        break;
      }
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
      outbox,
    )..where((row) => isName | row.seq.isSmallerOrEqualValue(done))).go();
    return true;
  }

  /// The numbers of the files that may not have arrived yet, in their order.
  Future<List<int>> uploads() => explained(_uploadNumbers());

  Future<Uint8List> uploadFile(int seq) => explained(_uploadFile(seq));

  Future<Uint8List> _uploadFile(int seq) async {
    final row = await (_database.select(
      _database.uploads,
    )..where((row) => row.seq.equals(seq))).getSingle();
    return row.file;
  }

  /// The files that may not have arrived yet, by their numbers and in their
  /// order, and the device that they are from. Together they never have more than
  /// [most] bytes, so it can be only the first few, or none.
  Future<({String deviceId, Map<int, Uint8List> files})> uploadFiles({
    required int most,
  }) => _database.read(() async {
    final files = <int, Uint8List>{};
    var size = 0;
    // One that is too large isn't left out for the next, as the other devices
    // take them in order. It isn't even read.
    for (final (:seq, :length) in await _uploadSizes()) {
      if ((size += length) > most) break;
      files[seq] = await _uploadFile(seq);
    }
    return (deviceId: await _changes.deviceId(), files: files);
  });

  Future<List<({int seq, int length})>> _uploadSizes() async {
    final uploads = _database.uploads;
    final length = uploads.file.length;
    final rows =
        await (_database.selectOnly(uploads)
              ..addColumns([uploads.seq, length])
              ..orderBy([OrderingTerm.asc(uploads.seq)]))
            .get();
    return [
      for (final row in rows)
        (seq: row.read(uploads.seq)!, length: row.read(length)!),
    ];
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

  /// Forgets the files up to number [seq], which have arrived.
  Future<void> haveUploaded(int seq) => _database.change(
    () => (_database.delete(
      _database.uploads,
    )..where((row) => row.seq.isSmallerOrEqualValue(seq))).go(),
  );

  /// Gives this copy of the journal a new name for the other devices. That is
  /// for when another copy has gone on under the old one, such as after a Mac was
  /// put back to how it was a week ago. What that copy has done since is then
  /// from another device, and is read like that.
  Future<void> becomeNewDevice(FileSealer sealer) => _database.change(() async {
    final old = await _changes.deviceId();
    final id = newDeviceId();
    final numbers = await _uploadNumbers();
    // The files that haven't arrived go out under the new name, each as it is.
    // Any of the versions in there can be in a snapshot too, and whoever has it
    // from that needs to know what came after it.
    for (final (at, seq) in numbers.indexed) {
      final file = OpsBatch.renamed(
        sealer,
        await _uploadFile(seq),
        from: (deviceId: old, seq: seq),
        to: (deviceId: id, seq: at + 1),
      );
      await (_database.update(_database.uploads)
            ..where((row) => row.seq.equals(seq)))
          .write(UploadsCompanion(seq: Value(at + 1), file: Value(file)));
    }
    if (numbers case [final first, ...]) {
      await _setCursor(id, numbers.length);
      if (first > 1) {
        await _setCursor(old, first - 1);
      } else {
        await (_database.delete(
          _database.syncCursor,
        )..where((row) => row.deviceId.equals(old))).go();
      }
    }
    await _database.writeMeta(JournalDatabase.deviceIdRow, id);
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
        .write(const EntriesCompanion(madeFrom: Value([])));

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
    // A few at a time, so that the app can draw in between.
    for (var last = 0; ;) {
      final some = await _entriesAfter(last);
      if (some.isEmpty) break;
      await queueAll(RecordType.entry, some.map(entryRecord));
      last = some.last.localId;
    }
  });

  /// The next few entries, for going through all of them.
  Future<List<EntryRow>> _entriesAfter(int localId) =>
      (_database.select(_database.entries)
            ..where((row) => row.localId.isBiggerThanValue(localId))
            ..orderBy([(row) => OrderingTerm.asc(row.localId)])
            ..limit(100))
          .get();

  // From other devices

  /// Adds what is in the next file of another device, all of it or nothing.
  /// Returns the newest stamp in it that is straight from that device's clock.
  Future<Hlc?> addOps(OpsBatch batch) => _database.change(() async {
    final last = (await _cursors())[batch.deviceId] ?? 0;
    if (batch.seq != last + 1) throw StateError('That is not the next file.');
    await _haveSeen(batch.records);
    await _merge.addAll(batch.records);
    await _setCursor(batch.deviceId, batch.seq);
    return _newestFromClock(batch.records);
  });

  /// Adds what is in a snapshot, and goes on from there.
  ///
  /// It can be long, so it is written in parts, and someone can go on writing in
  /// the meantime. If it is cut off, such as by [checkStopped] before one of the
  /// parts, it starts over the next time, which changes nothing about what is
  /// there already. Returns the same as [addOps].
  Future<Hlc?> addSnapshot(
    Snapshot snapshot, {
    void Function()? checkStopped,
  }) async {
    final Snapshot(:covers, :records) = snapshot;
    await _database.change(() async {
      await _haveSeen(records);
      // These belong together: see [_sealNext].
      await _merge.addAll(records.whereType<NameRecord>());
    });
    final entries = [...records.whereType<EntryRecord>()];
    for (var done = 0; done < entries.length; done += 200) {
      checkStopped?.call();
      final some = entries.skip(done).take(200);
      await _database.change(() => _merge.addAll(some));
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
  /// has them already when their file comes. [checkStopped] is called before
  /// each bit, and can cut it off.
  Future<({String name, Uint8List file, Map<String, int> covers})> sealSnapshot(
    FileSealer sealer, {
    void Function()? checkStopped,
  }) async {
    final records = EncodedRecords();
    // All that is in it is in a file with changes too. No other device can have
    // seen what is still in the outbox, so what someone writes next wouldn't say
    // that it was made from that, and be in conflict with what is in here.
    Future<void> sealRest() async {
      final last = await lastWaiting() ?? 0;
      while (await _sealNext(sealer, last: last)) {}
    }

    final covers = await _database.change(() async {
      final covers = await _cursors();
      await sealRest();
      for (final row in await _database.select(_database.folders).get()) {
        records.add(RecordType.folder, folderRecord(row));
      }
      for (final row in await _database.select(_database.tags).get()) {
        records.add(RecordType.tag, tagRecord(row));
      }
      return covers;
    });
    for (var last = 0; ;) {
      checkStopped?.call();
      final some = await _database.change(() async {
        await sealRest();
        return _entriesAfter(last);
      });
      if (some.isEmpty) break;
      for (final row in some) {
        records.add(RecordType.entry, entryRecord(row));
      }
      last = some.last.localId;
    }
    // A stamp of its own, so that no two have the same name.
    final (deviceId, stamp) = await _database.change(
      () async => (await _changes.deviceId(), await _changes.stamp()),
    );
    final name = SyncFileName.snapshot(deviceId, Hlc.parse(stamp));
    final file = Snapshot.seal(
      sealer,
      name,
      deviceId: deviceId,
      covers: covers,
      records: records,
    );
    return (name: name, file: file, covers: covers);
  }

  // What is worth remembering, in rows of the meta table

  static const _rows = 'sync.';
  static const _snapshotsRow = '${_rows}snapshots';
  static const _deviceRow = '${_rows}device.';
  static const _signInRow = '${_rows}sign_in';
  static const _lastRow = '${_rows}last';
  static const _clocksRow = '${_rows}clocks';
  static const _updateRow = '${_rows}update';

  /// What the snapshots cover that were read or written here, by their names. It
  /// is null for one that is damaged.
  Future<Map<String, Map<String, int>?>> snapshots() async => {
    if (await _database.readMeta(_snapshotsRow) case final known?)
      for (final MapEntry(:key, :value)
          in (jsonDecode(known) as Map<String, Object?>).entries)
        key: (value as Map<String, Object?>?)?.cast(),
  };

  Future<void> rememberSnapshot(String name, Map<String, int>? covers) async =>
      _database.writeMeta(
        _snapshotsRow,
        jsonEncode({...await snapshots(), name: covers}),
      );

  /// Forgets that some snapshots are damaged, as if there were nothing in them.
  Future<void> settleForSnapshots() async => _database.writeMeta(
    _snapshotsRow,
    jsonEncode({
      for (final MapEntry(:key, :value) in (await snapshots()).entries)
        key: value ?? const <String, int>{},
    }),
  );

  /// What the devices say about themselves, by their ids, as far as this one
  /// knows.
  Future<Map<String, DeviceInfo>> devices() async => {
    for (final MapEntry(:key, :value) in (await knownDevices()).entries)
      key: value.info,
  };

  /// The same, with the files that they are from.
  Future<Map<String, KnownDevice>> knownDevices() async {
    final rows = await explained(
      (_database.select(
        _database.meta,
      )..where((row) => row.key.like('$_deviceRow%'))).get(),
    );
    KnownDevice read(String value) {
      final json = jsonDecode(value) as Map<String, Object?>;
      return (info: DeviceInfo.fromJson(json), md5: json['md5'] as String?);
    }

    return {
      for (final row in rows)
        row.key.substring(_deviceRow.length): read(row.value),
    };
  }

  Future<void> rememberDevice(
    String id,
    DeviceInfo info, {
    required String md5,
  }) => _database.writeMeta(
    '$_deviceRow$id',
    jsonEncode({...info.toJson(), 'md5': md5}),
  );

  Future<void> forgetDevice(String id) =>
      _database.deleteMeta('$_deviceRow$id');

  /// What the shared folder said about the newest version of the app when this
  /// has last looked. Null if there was nothing.
  Future<KnownUpdate?> update() async {
    final row = await _database.readMeta(_updateRow);
    if (row == null) return null;
    final json = jsonDecode(row) as Map<String, Object?>;
    return (
      note: switch (json['note']) {
        final Map<String, Object?> note => UpdateNote.fromJson(note),
        _ => null,
      },
      md5: json['md5']! as String,
    );
  }

  Future<void> rememberUpdate(KnownUpdate? update) => update == null
      ? _database.deleteMeta(_updateRow)
      : _database.writeMeta(
          _updateRow,
          jsonEncode({'md5': update.md5, 'note': update.note?.toJson()}),
        );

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
