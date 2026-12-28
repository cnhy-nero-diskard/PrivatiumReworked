import 'package:drift/drift.dart';

import '../sync/hlc.dart';
import 'changes.dart';
import 'columns.dart';
import 'entry.dart';
import 'ids.dart';
import 'journal_database.dart';
import 'records.dart';

/// Brings versions of records together, by the plan's Merge rule. Devices that
/// have seen the same versions have the same journal, whichever came first.
///
/// All of it belongs in one [JournalDatabase.change].
final class Merge {
  Merge(this._database, this._changes);

  final JournalDatabase _database;
  final Changes _changes;

  /// Adds a version that another device has made, or that a page here has made
  /// from an older one than there is by now.
  ///
  /// [knowsOurs] says that whoever sent it has seen all that this device had
  /// uploaded. Then it can't be in conflict with that, even if it is several
  /// versions further on.
  Future<void> add(SyncRecord incoming, {bool knowsOurs = false}) =>
      switch (incoming) {
        EntryRecord(:final row) => _addEntry(row, knowsOurs: knowsOurs),
        NameRecord() => _addName(incoming),
      };

  // Entries

  Future<void> _addEntry(EntryRow incoming, {required bool knowsOurs}) async {
    final here = await _entry(incoming.id);
    if (here == null) return putEntry(incoming);
    if (incoming.updatedHlc == here.updatedHlc) {
      // Another device has made the same, such as the copy below. Now that it is
      // in a file, this one doesn't have to upload it.
      return _changes.unqueue(RecordType.entry, incoming.id);
    }
    // What is here was made from it.
    if (here.baseHlc == incoming.updatedHlc) return;
    if (incoming.baseHlc == here.updatedHlc) {
      await putEntry(incoming);
      return _dropCopy(incoming);
    }
    final wins = incoming.updatedHlc.compareTo(here.updatedHlc) > 0;
    if (knowsOurs && !await _changes.isWaiting(RecordType.entry, here.id)) {
      return wins ? putEntry(incoming) : null;
    }

    // Neither device knew what the other had written.
    if (wins) await putEntry(incoming);
    final (winner, loser) = wins ? (incoming, here) : (here, incoming);
    if (_hasOtherWords(loser, winner)) await _keepCopy(loser);
    await _dropCopy(incoming);
    // Some other device may have a copy of what the loser was made from.
    await _dropCopy(loser, inAdvance: loser.baseHlc != winner.baseHlc);
  }

  /// Whether something would be lost with [loser] that a person has written.
  static bool _hasOtherWords(EntryRow loser, EntryRow winner) {
    (String, String) words(EntryRow row) =>
        (row.title.trim(), row.bodyText.trim());
    return loser.deletedHlc == null &&
        words(loser) != ('', '') &&
        words(loser) != words(winner);
  }

  /// Keeps a version that lost as an entry of its own.
  ///
  /// Its id and its stamp come from that version, so that every device that
  /// finds the conflict makes the same copy.
  Future<void> _keepCopy(EntryRow version) async {
    final id = _copyId(version.id, version.updatedHlc);
    if (await _entry(id) != null) return;
    const ending = '(conflict copy)';
    final title = version.title.trimRight();
    await _putAndQueue(
      version.copyWith(
        id: id,
        title: title.endsWith(ending) ? title : '$title $ending'.trim(),
        source: EntrySource.app,
        sourceRef: const Value(null),
        baseHlc: const Value(null),
      ),
    );
  }

  /// Takes the copy away of what [version] was made from. Someone has gone on
  /// writing from there, so nothing in it is lost.
  ///
  /// With [inAdvance], this also sees to it if there is no copy here, because
  /// another device may have one.
  Future<void> _dropCopy(EntryRow version, {bool inAdvance = false}) async {
    final base = version.baseHlc;
    if (base == null) return;
    final id = _copyId(version.id, base);
    final copy = await _entry(id);
    // One that somebody has changed is an entry like any other.
    final isUntouched = copy?.updatedHlc == base && copy?.deletedHlc == null;
    if (copy == null ? !inAdvance : !isUntouched) return;
    await _putAndQueue(
      EntryRow(
        localId: 0,
        id: id,
        kind: EntryKind.entry,
        entryDate: version.entryDate,
        title: '',
        bodyDelta: EntryBody.empty.delta,
        bodyText: '',
        tagIds: const [],
        createdAt: version.createdAt,
        updatedHlc: version.updatedHlc,
        deletedHlc: version.updatedHlc,
        source: EntrySource.app,
        extras: '{}',
        baseHlc: base,
      ),
    );
  }

  static String _copyId(String id, String hlc) =>
      importedRecordId('conflict $id $hlc');

  Future<EntryRow?> _entry(String id) => (_database.select(
    _database.entries,
  )..where((row) => row.id.equals(id))).getSingleOrNull();

  Future<void> _putAndQueue(EntryRow row) async {
    await putEntry(row);
    await _changes.queue(RecordType.entry, row.id, entryRecord(row));
  }

  /// Writes [row] in place of whatever there is of that entry. If that was still
  /// in the outbox, it isn't any more.
  Future<void> putEntry(EntryRow row) async {
    final columns = row
        .toCompanion(false)
        .copyWith(localId: const Value.absent());
    await _database
        .into(_database.entries)
        .insert(
          columns,
          onConflict: DoUpdate((_) => columns, target: [_database.entries.id]),
        );
    await _changes.unqueue(RecordType.entry, row.id);
  }

  // Folders and tags

  /// The newest version of a folder or tag counts, without any copies. If there
  /// is another one by the same name, the one with the lower id takes both
  /// places. Entries go on pointing to the one that went, and replaced_names
  /// says what to read instead.
  Future<void> _addName(NameRecord incoming) async {
    final here = await _nameWithId(incoming);
    if (here != null && !incoming.replaces(here)) {
      if (here.hlc == incoming.hlc && here.mergedInto == incoming.mergedInto) {
        await _changes.unqueue(incoming.type, incoming.id);
      }
      return;
    }
    final other = incoming.isDeleted ? null : await _sameName(incoming);
    if (other == null) return _putName(incoming);

    final incomingStays = incoming.id.compareTo(other.id) < 0;
    final (stays, goes) = incomingStays ? (incoming, other) : (other, incoming);
    // Later than both, but not than what somebody does with it after this. And
    // made of nothing else, so that every device gives it the same.
    final newer = stays.hlc.compareTo(goes.hlc) > 0 ? stays.hlc : goes.hlc;
    final stamp = Hlc.parse(newer).tick;
    await _changes.haveSeen(stamp);
    final gone = goes.replacedBy(stays.id, hlc: '$stamp');
    await _putName(gone);
    await _changes.queue(gone.type, gone.id, gone.record);
    // Only now, as two live tags can't have the same name.
    if (incomingStays) await _putName(incoming);
  }

  Future<NameRecord?> _nameWithId(NameRecord record) async {
    switch (record) {
      case FolderRecord():
        final row = await (_database.select(
          _database.folders,
        )..where((row) => row.id.equals(record.id))).getSingleOrNull();
        return row == null ? null : FolderRecord(row);
      case TagRecord():
        final row = await (_database.select(
          _database.tags,
        )..where((row) => row.id.equals(record.id))).getSingleOrNull();
        return row == null ? null : TagRecord(row);
    }
  }

  /// Another one that has the name of [record], unless it was deleted.
  Future<NameRecord?> _sameName(NameRecord record) async {
    final List<NameRecord> others;
    switch (record) {
      case FolderRecord():
        final rows = await (_database.select(
          _database.folders,
        )..where((row) => row.deletedHlc.isNull())).get();
        others = [for (final row in rows) FolderRecord(row)];
      case TagRecord():
        final rows =
            await (_database.select(_database.tags)..where(
                  (row) =>
                      row.deletedHlc.isNull() &
                      row.nameKey.equals(record.nameKey),
                ))
                .get();
        others = [for (final row in rows) TagRecord(row)];
    }
    return others
        .where(
          (other) => other.id != record.id && other.nameKey == record.nameKey,
        )
        .firstOrNull;
  }

  Future<void> _putName(NameRecord record) async {
    // Without the false, what is null would stay as it was, such as deleted_hlc.
    await switch (record) {
      FolderRecord(:final row) =>
        _database
            .into(_database.folders)
            .insertOnConflictUpdate(row.toCompanion(false)),
      TagRecord(:final row) =>
        _database
            .into(_database.tags)
            .insertOnConflictUpdate(row.toCompanion(false)),
    };
    await _changes.unqueue(record.type, record.id);
  }
}
