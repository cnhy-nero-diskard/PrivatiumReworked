import 'dart:convert';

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

  /// Adds versions that another device has sent at one time.
  Future<void> addAll(Iterable<SyncRecord> incoming) async {
    await _addNames([...incoming.whereType<NameRecord>()]);
    for (final EntryRecord(:row) in incoming.whereType<EntryRecord>()) {
      await addEntry(row);
    }
  }

  // Entries

  /// Adds a version of an entry that another device has made, or that a page here
  /// has made from an older one than there is by now.
  Future<void> addEntry(EntryRow incoming) async {
    final here = await _entry(incoming.id);
    if (here != null && here.updatedHlc == incoming.updatedHlc) {
      if (_saysOf(here) != _saysOf(incoming)) return _addTwin(here, incoming);
      // Another device has made the same, such as the copy below. Now that it is
      // in a file, this one doesn't have to upload it.
      return _changes.unqueue(RecordType.entry, incoming.id);
    }
    await _dropCopies(incoming, incoming.madeFrom);
    if (here == null) return putEntry(incoming);
    // What is here was made from it.
    if (here.madeFrom.contains(incoming.updatedHlc)) return;
    if (incoming.madeFrom.contains(here.updatedHlc)) return putEntry(incoming);

    // Neither device knew what the other had written.
    final wins = incoming.updatedHlc.compareTo(here.updatedHlc) > 0;
    if (wins) await putEntry(incoming);
    final (winner, loser) = wins ? (incoming, here) : (here, incoming);
    if (_hasOtherWords(loser, winner)) await _keepCopy(loser);
    // Some other device may have copies of these, and never get the loser.
    await _dropCopies(
      loser,
      loser.madeFrom.where((stamp) => !winner.madeFrom.contains(stamp)),
      inAdvance: true,
    );
  }

  /// Brings together two versions that have the same stamp, and don't say the
  /// same.
  ///
  /// With version 1.0.0 of the app, two copies of a device could make those, and
  /// they can still be on their way: see [Hlc.next]. What was made from one of
  /// them says so by that stamp, which doesn't tell which one it was. So neither
  /// can keep it. They become a new version that was made from both, and a copy
  /// of the one that lost, which are the same on every device that finds them.
  Future<void> _addTwin(EntryRow here, EntryRow incoming) async {
    final (winner, loser) = _comesBefore(here, incoming)
        ? (here, incoming)
        : (incoming, here);
    final old = Hlc.parse(winner.updatedHlc);
    final names = '${winner.id} $old ${_saysOf(winner)} ${_saysOf(loser)}';
    // Later than both, like the one of a name in [_addName]. But one of the
    // devices can have gone on by one tick too, so this has an id of its own.
    final Hlc(:milliseconds, :counter) = old.tick;
    final stamp = Hlc(milliseconds, counter, importedRecordId('twin $names'));
    await _changes.haveSeen(stamp);
    final madeFrom = {'$old', ...winner.madeFrom, ...loser.madeFrom};
    final both = winner.copyWith(
      updatedHlc: '$stamp',
      deletedHlc: Value(winner.deletedHlc == null ? null : '$stamp'),
      madeFrom: lastStamps([...madeFrom]..sort((a, b) => b.compareTo(a))),
    );
    await _putAndQueue(both);
    if (_hasOtherWords(loser, winner)) {
      // Under a name that only this one has. Nothing that was made from the
      // other one may take it away.
      await _keepCopy(
        loser,
        id: importedRecordId('conflict ${loser.id} $old ${_saysOf(loser)}'),
      );
    }
    await _dropCopies(both, madeFrom);
  }

  /// Which of two with the same stamp counts. Any order would do that is the same
  /// everywhere, but a deletion never wins, as nothing else has the words then.
  static bool _comesBefore(EntryRow one, EntryRow other) {
    if ((one.deletedHlc == null) != (other.deletedHlc == null)) {
      return one.deletedHlc == null;
    }
    return _saysOf(one).compareTo(_saysOf(other)) > 0;
  }

  /// All that a version says. What it was made from is no part of that.
  static String _saysOf(EntryRow row) =>
      jsonEncode(entryRecord(row)..remove('made_from'));

  /// As many as a version says that it was made from, out of [stamps]. If a
  /// device has missed even more of them, it keeps a copy that isn't needed, but
  /// loses nothing.
  static List<String> lastStamps(Iterable<String> stamps) => [
    ...stamps.take(20),
  ];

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
  Future<void> _keepCopy(EntryRow version, {String? id}) async {
    const ending = '(conflict copy)';
    final title = version.title.trimRight();
    final copy = version.copyWith(
      id: id ?? _copyId(version.id, version.updatedHlc),
      title: title.endsWith(ending) ? title : '$title $ending'.trim(),
      source: EntrySource.app,
      sourceRef: const Value(null),
      madeFrom: const [],
    );
    final there = await _entry(copy.id);
    if (there == null) return _putAndQueue(copy);
    // That is of another version with the same stamp.
    if (there.updatedHlc == copy.updatedHlc &&
        _saysOf(there) != _saysOf(copy)) {
      await _addTwin(there, copy);
    }
  }

  /// Takes away the copies of the versions with [stamps]. Someone has gone on
  /// writing from there, which led to [version], so nothing in them is lost.
  ///
  /// With [inAdvance], this also sees to those that there is no copy of here,
  /// because another device may have one.
  Future<void> _dropCopies(
    EntryRow version,
    Iterable<String> stamps, {
    bool inAdvance = false,
  }) async {
    final ids = {for (final stamp in stamps) _copyId(version.id, stamp): stamp};
    if (ids.isEmpty) return;
    final rows = await (_database.select(
      _database.entries,
    )..where((row) => row.id.isIn(ids.keys))).get();
    final copies = {for (final row in rows) row.id: row};
    for (final MapEntry(key: id, value: stamp) in ids.entries) {
      final copy = copies[id];
      // One that somebody has changed is an entry like any other.
      final isUntouched = copy?.updatedHlc == stamp && copy?.deletedHlc == null;
      if (copy == null ? !inAdvance : !isUntouched) continue;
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
          madeFrom: [stamp],
        ),
      );
    }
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

  /// The newest version of a folder or tag counts, without any copies.
  Future<void> _addNames(List<NameRecord> incoming) async {
    final news = <NameRecord>[];
    for (final name in incoming) {
      final here = await _nameWithId(name);
      if (here == null || name.replaces(here)) {
        news.add(name);
      } else if (here.isSameAs(name)) {
        await _changes.unqueue(name.type, name.id);
      }
    }
    // All that they replace goes first. One of them can have the name that
    // another one had until now, and that doesn't make them the same.
    for (final name in news) {
      await _removeName(name);
    }
    for (final name in news) {
      await _addName(name);
    }
  }

  /// If there is another one by the same name, the one with the lower id takes
  /// both places. Entries go on pointing to the one that went, and
  /// replaced_names says what to read instead.
  Future<void> _addName(NameRecord incoming) async {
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

  Future<void> _removeName(NameRecord record) => switch (record) {
    FolderRecord(:final id) => (_database.delete(
      _database.folders,
    )..where((row) => row.id.equals(id))).go(),
    TagRecord(:final id) => (_database.delete(
      _database.tags,
    )..where((row) => row.id.equals(id))).go(),
  };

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
