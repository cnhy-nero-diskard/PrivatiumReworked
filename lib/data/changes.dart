import 'dart:convert';

import 'package:drift/drift.dart';

import '../sync/hlc.dart';
import 'journal_database.dart';

/// What every change to the journal needs besides the change itself: a stamp
/// that is newer than all before it, and a place in the outbox, for the other
/// devices.
///
/// All of it belongs in the same [JournalDatabase.change] as the change.
final class Changes {
  Changes(this._database, this._now);

  /// The row of meta with the newest stamp so far, whoever made it.
  static const _lastStampRow = 'last_hlc';

  final JournalDatabase _database;
  final DateTime Function() _now;

  /// What the other devices know this one by.
  Future<String> deviceId() async =>
      (await _database.readMeta(JournalDatabase.deviceIdRow))!;

  /// The newest stamp there is in the journal, or null if there is none.
  Future<Hlc?> lastStamp() async {
    final last = await _database.readMeta(_lastStampRow);
    return last == null ? null : Hlc.parse(last);
  }

  /// The stamp for a change that is made now.
  Future<String> stamp() async => (await stamps(1)).single;

  /// One for each of [count] changes that are made now.
  Future<List<String>> stamps(int count) async {
    if (count == 0) return const [];
    var last = await lastStamp();
    final device = await deviceId();
    final stamps = <String>[];
    for (var made = 0; made < count; made++) {
      last = Hlc.next(
        last: last,
        now: _now(),
        deviceId: device,
        writerId: _database.writerId,
      );
      stamps.add('$last');
    }
    await _database.writeMeta(_lastStampRow, '$last');
    return stamps;
  }

  /// Makes sure that changes from now on get later stamps than [stamp], which
  /// another device has made.
  Future<void> haveSeen(Hlc stamp) async {
    final last = await lastStamp();
    if (last == null || stamp.compareTo(last) > 0) {
      await _database.writeMeta(_lastStampRow, '$stamp');
    }
  }

  /// Puts a changed record in the outbox.
  ///
  /// It takes the place of an older version that is still waiting there. Each
  /// is the whole record, so only the last one matters, and someone who is
  /// writing would otherwise leave one behind for every time it was saved.
  Future<void> queue(
    String type,
    String id,
    Map<String, Object?> record,
  ) async {
    await unqueue(type, id);
    await _database.into(_database.outbox).insert(outboxRow(type, id, record));
  }

  /// Takes a record out of the outbox, because the other devices have it.
  Future<void> unqueue(String type, String id) =>
      (_database.delete(_database.outbox)..where(_isFor(type, id))).go();

  /// Whether the last version of a record is still in the outbox. No other
  /// device can have seen it then.
  Future<bool> isWaiting(String type, String id) async {
    final row =
        await (_database.selectOnly(_database.outbox)
              ..addColumns([_database.outbox.seq])
              ..where(_isFor(type, id)(_database.outbox)))
            .getSingleOrNull();
    return row != null;
  }

  OutboxCompanion outboxRow(
    String type,
    String id,
    Map<String, Object?> record,
  ) => OutboxCompanion.insert(
    recordType: type,
    recordId: id,
    payload: jsonEncode(record),
    writtenAt: _now(),
  );

  Expression<bool> Function(Outbox row) _isFor(String type, String id) =>
      (row) => row.recordType.equals(type) & row.recordId.equals(id);
}
