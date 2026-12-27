import 'dart:convert';

import 'package:drift/drift.dart';

import '../sync/hlc.dart';
import 'columns.dart';
import 'day.dart';
import 'entry.dart';
import 'entry_filter.dart';
import 'ids.dart';
import 'imported.dart';
import 'journal_database.dart';
import 'known_entries.dart';
import 'records.dart';

/// The entries, folders and tags of an open journal.
///
/// Every change goes through here. Each gets a stamp that is newer than all
/// before it, and a row in the outbox for sync, and is written with both or not
/// at all. Deleting leaves a tombstone, which is how other devices find out.
class Journal {
  Journal(this._database, {this._now = DateTime.now});

  /// The row of meta with the newest stamp so far.
  static const _lastStampRow = 'last_hlc';

  final JournalDatabase _database;
  final DateTime Function() _now;

  /// Makes everything that is being watched read again, as if it had changed.
  void readAgain() => _database.markTablesUpdated(_database.allTables);

  // Entries

  /// The newest entries and quick notes that get through [filter], up to [limit]
  /// of them. If it has words, what they found is marked, as journal.drift says.
  Stream<List<EntryListItem>> watchEntries(
    EntryFilter filter, {
    required int limit,
  }) => explainedStream(
    _database
        .entryList(
          filter.kind?.id,
          filter.folderId,
          filter.firstDay?.toString(),
          filter.lastDay?.toString(),
          filter.moods.length,
          [...filter.moods],
          filter.tagIds.length,
          [...filter.tagIds],
          filter.query,
          limit,
        )
        .watch(),
  );

  /// What there is to edit in an entry, or null if it isn't there any more. A
  /// folder or tag that has been deleted since is left out.
  Future<EntryContent?> readEntry(String id) => explained(
    _database.transaction(() async {
      final row = await _liveEntry(id);
      if (row == null) return null;
      final content = _contentOf(row);
      final folder = switch (content.folderId) {
        final id? => await _liveFolder(id),
        null => null,
      };
      final tags =
          await (_database.select(_database.tags)..where(
                (tag) => tag.deletedHlc.isNull() & tag.id.isIn(row.tagIds),
              ))
              .get();
      final liveTags = {for (final tag in tags) tag.id};
      return content.copyWith(
        folderId: () => folder?.id,
        tagIds: [...content.tagIds.where(liveTags.contains)],
      );
    }),
  );

  /// Writes [content] as the entry called [id], which is a new one if there is
  /// none yet. Does nothing if it says the same already.
  ///
  /// Its tags can be new ones. Then [newTags] has their names, by the id that
  /// each is to get, and they are made together with the entry.
  ///
  /// This also brings back an entry that has been deleted, as the later change
  /// is the one that counts.
  Future<void> saveEntry(
    String id,
    EntryContent content, {
    Map<String, String> newTags = const {},
  }) => _database.change(() async {
    final old = await _liveEntry(id);
    final tagIds = await _madeTags(content.tagIds, newTags);
    if (old != null && _contentOf(old) == content.copyWith(tagIds: tagIds)) {
      return;
    }
    final changed = EntriesCompanion(
      kind: Value(content.kind),
      entryDate: Value(content.day),
      entryTime: Value(content.time),
      title: Value(content.title),
      bodyDelta: Value(content.body.delta),
      bodyText: Value(content.body.text),
      mood: Value(content.mood),
      folderId: Value(content.folderId),
      tagIds: Value(tagIds),
      updatedHlc: Value(await _stamp()),
      deletedHlc: const Value(null),
    );
    final row = await _database
        .into(_database.entries)
        .insertReturning(
          // The rest is only written once, and never changes.
          changed.copyWith(
            id: Value(id),
            createdAt: Value(_now()),
            source: const Value(EntrySource.app),
            extras: const Value('{}'),
          ),
          onConflict: DoUpdate((_) => changed, target: [_database.entries.id]),
        );
    await _queueEntry(row);
  });

  /// Leaves a tombstone without what the entry said. It does keep where the
  /// entry came from, so that importing it again won't bring it back. If that was
  /// a row of a CSV file, it is a hash of the words.
  Future<void> deleteEntry(String id) => _database.change(() async {
    if (await _liveEntry(id) == null) return;
    final stamp = await _stamp();
    final rows =
        await (_database.update(
          _database.entries,
        )..where((entry) => entry.id.equals(id))).writeReturning(
          EntriesCompanion(
            entryTime: const Value(null),
            title: const Value(''),
            bodyDelta: Value(EntryBody.empty.delta),
            bodyText: const Value(''),
            mood: const Value(null),
            folderId: const Value(null),
            tagIds: const Value([]),
            updatedHlc: Value(stamp),
            deletedHlc: Value(stamp),
            extras: const Value('{}'),
          ),
        );
    await _queueEntry(rows.single);
  });

  Future<EntryRow?> _liveEntry(String id) =>
      (_database.select(_database.entries)
            ..where((row) => row.id.equals(id) & row.deletedHlc.isNull()))
          .getSingleOrNull();

  EntryContent _contentOf(EntryRow row) => EntryContent(
    kind: row.kind,
    day: row.entryDate,
    time: row.entryTime,
    title: row.title,
    body: EntryBody(delta: row.bodyDelta, text: row.bodyText),
    mood: row.mood,
    folderId: row.folderId,
    tagIds: row.tagIds,
  );

  Future<void> _queueEntry(EntryRow row) =>
      _queue(RecordType.entry, row.id, entryRecord(row));

  // Folders

  /// Every folder with how many entries it has, in the order they were made.
  Stream<List<FolderWithCount>> watchFolders() =>
      explainedStream(_database.folderList().watch());

  /// Returns the new folder's id. Throws [NameTaken] if there is one by that
  /// name.
  Future<String> createFolder({required String name, required int color}) =>
      _database.change(() async {
        final folders = await _liveFolders();
        _checkName(name, taken: folders.map((folder) => folder.name));
        final made = await _addFolder(
          name,
          newId: newRecordId(now: _now()),
          color: color,
          after: folders,
        );
        return made.id;
      });

  Future<FolderRow> _addFolder(
    String name, {
    required String newId,
    required int color,
    required List<FolderRow> after,
  }) async {
    final row = await _database
        .into(_database.folders)
        .insertReturning(
          FoldersCompanion.insert(
            id: newId,
            name: name.trim(),
            color: color,
            sortOrder: after.fold(0, (last, folder) {
              return folder.sortOrder >= last ? folder.sortOrder + 1 : last;
            }),
            createdAt: _now(),
            updatedHlc: await _stamp(),
          ),
        );
    await _queueFolder(row);
    return row;
  }

  /// Throws [NameTaken] if another folder has that name.
  Future<void> changeFolder(
    String id, {
    required String name,
    required int color,
  }) => _database.change(() async {
    final folders = await _liveFolders();
    final old = folders.where((folder) => folder.id == id).firstOrNull;
    if (old == null) return;
    if (old.name == name.trim() && old.color == color) return;
    _checkName(
      name,
      taken: [
        for (final folder in folders)
          if (folder.id != id) folder.name,
      ],
    );
    await _writeFolder(
      id,
      FoldersCompanion(
        name: Value(name.trim()),
        color: Value(color),
        updatedHlc: Value(await _stamp()),
      ),
    );
  });

  /// Leaves a tombstone. The entries in the folder stay as they are, and read
  /// as being in none. Changing them too would let this win over what another
  /// device has written in them in the meantime.
  Future<void> deleteFolder(String id) => _database.change(() async {
    if (await _liveFolder(id) == null) return;
    final stamp = await _stamp();
    await _writeFolder(
      id,
      FoldersCompanion(
        name: const Value(''),
        updatedHlc: Value(stamp),
        deletedHlc: Value(stamp),
      ),
    );
  });

  Future<List<FolderRow>> _liveFolders() => (_database.select(
    _database.folders,
  )..where((folder) => folder.deletedHlc.isNull())).get();

  Future<FolderRow?> _liveFolder(String id) =>
      (_database.select(_database.folders)
            ..where((row) => row.id.equals(id) & row.deletedHlc.isNull()))
          .getSingleOrNull();

  /// Also if it is a tombstone.
  Future<FolderRow?> _folderRow(String id) => (_database.select(
    _database.folders,
  )..where((row) => row.id.equals(id))).getSingleOrNull();

  Future<void> _writeFolder(String id, FoldersCompanion changed) async {
    final rows = await (_database.update(
      _database.folders,
    )..where((folder) => folder.id.equals(id))).writeReturning(changed);
    await _queueFolder(rows.single);
  }

  Future<void> _queueFolder(FolderRow row) =>
      _queue(RecordType.folder, row.id, folderRecord(row));

  // Tags

  /// Every tag with how many entries have it, by name.
  Stream<List<TagWithCount>> watchTags() =>
      explainedStream(_database.tagList().watch());

  /// Returns the id of the tag called [name], which is a new one if there is
  /// none yet.
  Future<String> tagNamed(String name) =>
      _database.change(() => _tagNamed(name, newId: newRecordId(now: _now())));

  Future<String> _tagNamed(String name, {required String newId}) async {
    if (await _tagWithKey(_nameKey(name)) case final tag?) return tag.id;
    _checkName(name, taken: const []);
    final row = await _database
        .into(_database.tags)
        .insertReturning(
          TagsCompanion.insert(
            id: newId,
            name: name.trim(),
            nameKey: _nameKey(name),
            createdAt: _now(),
            updatedHlc: await _stamp(),
          ),
        );
    await _queueTag(row);
    return row.id;
  }

  /// Makes those of the tags [ids] that have a name in [names], unless they are
  /// there already or were deleted since. If there is another tag by that name,
  /// it takes the new one's place.
  Future<List<String>> _madeTags(
    List<String> ids,
    Map<String, String> names,
  ) async {
    final made = <String>{};
    for (final id in ids) {
      final isNew = names.containsKey(id) && await _tagRow(id) == null;
      made.add(isNew ? await _tagNamed(names[id]!, newId: id) : id);
    }
    return [...made];
  }

  /// Throws [NameTaken] if another tag has that name.
  Future<void> renameTag(String id, String name) => _database.change(() async {
    final old = await _liveTag(id);
    if (old == null || old.name == name.trim()) return;
    final other = await _tagWithKey(_nameKey(name));
    _checkName(name, taken: [if (other != null && other.id != id) other.name]);
    await _writeTag(
      id,
      TagsCompanion(
        name: Value(name.trim()),
        nameKey: Value(_nameKey(name)),
        updatedHlc: Value(await _stamp()),
      ),
    );
  });

  /// Leaves a tombstone. The entries that had the tag stay as they are, as in
  /// [deleteFolder], and read as not having it.
  Future<void> deleteTag(String id) => _database.change(() async {
    if (await _liveTag(id) == null) return;
    final stamp = await _stamp();
    await _writeTag(
      id,
      TagsCompanion(
        name: const Value(''),
        nameKey: const Value(''),
        updatedHlc: Value(stamp),
        deletedHlc: Value(stamp),
      ),
    );
  });

  Future<TagRow?> _liveTag(String id) =>
      (_database.select(_database.tags)
            ..where((row) => row.id.equals(id) & row.deletedHlc.isNull()))
          .getSingleOrNull();

  /// Also if it is a tombstone.
  Future<TagRow?> _tagRow(String id) => (_database.select(
    _database.tags,
  )..where((row) => row.id.equals(id))).getSingleOrNull();

  Future<TagRow?> _tagWithKey(String key) =>
      (_database.select(_database.tags)
            ..where((tag) => tag.nameKey.equals(key) & tag.deletedHlc.isNull()))
          .getSingleOrNull();

  Future<void> _writeTag(String id, TagsCompanion changed) async {
    final rows = await (_database.update(
      _database.tags,
    )..where((tag) => tag.id.equals(id))).writeReturning(changed);
    await _queueTag(rows.single);
  }

  Future<void> _queueTag(TagRow row) =>
      _queue(RecordType.tag, row.id, tagRecord(row));

  // Imports

  /// The entries of [imported] that the journal doesn't have yet.
  Future<List<ImportedEntry>> newIn(ImportedJournal imported) => explained(
    _database.transaction(() async => (await _compared(imported)).missing),
  );

  /// Adds the entries of [imported] that the journal doesn't have yet, with the
  /// folders and tags that they need, and returns how many entries that were.
  /// If it fails, nothing is added.
  ///
  /// One that another entry says already leaves a tombstone, as if it had been
  /// imported and deleted. So it stays away when the other one changes.
  ///
  /// A new folder that had no color gets the next one of [colors].
  Future<int> addImported(
    ImportedJournal imported, {
    required List<int> colors,
  }) => _database.change(() async {
    final (missing: entries, :same) = await _compared(imported);
    if (entries.isEmpty && same.isEmpty) return 0;
    final folderIds = await _importedFolders(
      {for (final entry in entries) ?entry.folder},
      known: imported.folderColors,
      colors: colors,
    );
    final tagIds = {
      for (final name in {for (final entry in entries) ...entry.tags})
        name: await _tagNamed(
          name,
          newId: await _importedNameId(RecordType.tag, name),
        ),
    };
    final stamps = await _stamps(entries.length);
    // The lowest there is. Where the entry was imported after all, such as on
    // another device, it wins over its tombstone.
    final lowest = '${Hlc(0, 0, await _deviceId())}';
    final rows = [
      for (final (at, entry) in entries.indexed)
        EntryRow(
          localId: 0, // The table gives it one.
          id: importedRecordId('${imported.source.id} ${entry.ref}'),
          kind: entry.kind,
          entryDate: entry.day,
          entryTime: entry.time,
          title: entry.title,
          bodyDelta: EntryBody.plain(entry.text).delta,
          bodyText: entry.text,
          mood: entry.mood,
          folderId: folderIds[entry.folder],
          tagIds: [
            ...{for (final name in entry.tags) tagIds[name]!},
          ],
          createdAt: entry.createdAt ?? _now(),
          updatedHlc: stamps[at],
          source: imported.source,
          sourceRef: entry.ref,
          extras: jsonEncode(entry.extras),
        ),
      for (final entry in same)
        EntryRow(
          localId: 0,
          id: importedRecordId('${imported.source.id} ${entry.ref}'),
          kind: entry.kind,
          entryDate: entry.day,
          title: '',
          bodyDelta: EntryBody.empty.delta,
          bodyText: '',
          tagIds: const [],
          createdAt: entry.createdAt ?? _now(),
          updatedHlc: lowest,
          deletedHlc: lowest,
          source: imported.source,
          sourceRef: entry.ref,
          extras: '{}',
        ),
    ];
    // A few at a time, as all of them are copied to the database's isolate.
    for (var done = 0; done < rows.length; done += 200) {
      final some = rows.skip(done).take(200);
      await _database.batch(
        (batch) => batch
          ..insertAll(_database.entries, [
            for (final row in some)
              row.toCompanion(false).copyWith(localId: const Value.absent()),
          ])
          ..insertAll(_database.outbox, [
            for (final row in some)
              _outboxRow(RecordType.entry, row.id, entryRecord(row)),
          ]),
      );
    }
    return entries.length;
  });

  Future<({List<ImportedEntry> missing, List<ImportedEntry> same})> _compared(
    ImportedJournal imported,
  ) async {
    final entries = _database.entries;
    final rows =
        await (_database.selectOnly(entries)..addColumns([
              entries.entryDate,
              entries.entryTime,
              entries.title,
              entries.bodyText,
              entries.createdAt,
              entries.deletedHlc,
              entries.source,
              entries.sourceRef,
            ]))
            .get();
    final known = KnownEntries(imported.source);
    for (final row in rows) {
      final source = row.readWithConverter(entries.source)!;
      final ref = row.read(entries.sourceRef);
      if (source == imported.source && ref != null) known.addRef(ref);
      if (row.read(entries.deletedHlc) != null) continue;
      known.addWords(
        source: source,
        day: row.readWithConverter(entries.entryDate)!,
        time: row.readWithConverter<ClockTime?, String>(entries.entryTime),
        title: row.read(entries.title)!,
        text: row.read(entries.bodyText)!,
        createdAt: row.readWithConverter(entries.createdAt)!,
      );
    }
    return known.compare(imported.entries);
  }

  /// The ids of the folders called [names], by name. Makes those that aren't
  /// there yet, in the color from [known] or else in the next one of [colors].
  Future<Map<String, String>> _importedFolders(
    Set<String> names, {
    required Map<String, int> known,
    required List<int> colors,
  }) async {
    final folders = await _liveFolders();
    final ids = <String, String>{};
    for (final name in names) {
      var folder = folders
          .where((folder) => _nameKey(folder.name) == _nameKey(name))
          .firstOrNull;
      if (folder == null) {
        folder = await _addFolder(
          name,
          newId: await _importedNameId(RecordType.folder, name),
          color: known[name] ?? colors[folders.length % colors.length],
          after: folders,
        );
        folders.add(folder);
      }
      ids[name] = folder.id;
    }
    return ids;
  }

  /// The id for a new folder or tag that another device may import as well.
  ///
  /// One that was deleted keeps its id, as there can be entries that still point
  /// to it and would then be in the new one.
  Future<String> _importedNameId(String type, String name) async {
    final id = importedRecordId('$type ${_nameKey(name)}');
    final used = switch (type) {
      RecordType.folder => await _folderRow(id),
      _ => await _tagRow(id),
    };
    return used == null ? id : newRecordId(now: _now());
  }

  // For every kind of record

  void _checkName(String name, {required Iterable<String> taken}) {
    if (name.trim().isEmpty) throw ArgumentError('A name is needed.');
    if (taken.map(_nameKey).contains(_nameKey(name))) throw const NameTaken();
  }

  /// The stamp for a change that is made now.
  Future<String> _stamp() async => (await _stamps(1)).single;

  /// One for each of [count] changes that are made now.
  Future<List<String>> _stamps(int count) async {
    if (count == 0) return const [];
    final last = await _database.readMeta(_lastStampRow);
    final deviceId = await _deviceId();
    var stamp = last == null ? null : Hlc.parse(last);
    final stamps = [
      for (var made = 0; made < count; made++)
        '${stamp = Hlc.next(last: stamp, now: _now(), deviceId: deviceId)}',
    ];
    await _database.writeMeta(_lastStampRow, '$stamp');
    return stamps;
  }

  Future<String> _deviceId() async =>
      (await _database.readMeta(JournalDatabase.deviceIdRow))!;

  /// Puts a changed record in the outbox.
  ///
  /// It takes the place of an older version that is still waiting there. Each
  /// is the whole record, so only the last one matters, and someone who is
  /// writing would otherwise leave one behind for every time it was saved.
  Future<void> _queue(
    String type,
    String id,
    Map<String, Object?> record,
  ) async {
    await (_database.delete(_database.outbox)..where(
          (row) => row.recordType.equals(type) & row.recordId.equals(id),
        ))
        .go();
    await _database.into(_database.outbox).insert(_outboxRow(type, id, record));
  }

  OutboxCompanion _outboxRow(
    String type,
    String id,
    Map<String, Object?> record,
  ) => OutboxCompanion.insert(
    recordType: type,
    recordId: id,
    payload: jsonEncode(record),
    writtenAt: _now(),
  );
}

/// What makes two names the same, however they are typed.
String _nameKey(String name) => name.trim().toLowerCase();

/// There is already a folder or tag by that name.
final class NameTaken implements Exception {
  const NameTaken();

  @override
  String toString() => 'NameTaken';
}
