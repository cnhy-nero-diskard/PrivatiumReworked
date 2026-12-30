import 'dart:convert';

import 'package:drift/drift.dart';

import '../sync/hlc.dart';
import 'changes.dart';
import 'columns.dart';
import 'day.dart';
import 'entry.dart';
import 'entry_filter.dart';
import 'ids.dart';
import 'imported.dart';
import 'journal_database.dart';
import 'known_entries.dart';
import 'merge.dart';
import 'records.dart';

/// What an entry says, and the stamp of the version that says it.
typedef EntryVersion = ({EntryContent content, String stamp});

/// The entries, folders and tags of an open journal.
///
/// Every change goes through here. Each gets a stamp that is newer than all
/// before it, and a row in the outbox for sync, and is written with both or not
/// at all. Deleting leaves a tombstone, which is how other devices find out.
class Journal {
  Journal(this._database, {this._now = DateTime.now});

  final JournalDatabase _database;
  final DateTime Function() _now;
  late final _changes = Changes(_database, _now);
  late final _merge = Merge(_database, _changes);

  /// By the id of each entry that was saved from here: the stamp of the version
  /// that someone was changing, and the last one that came of it. The id of the
  /// device in there doesn't say that, as a copy of this one can have the same.
  final _saves = <String, ({String from, String to})>{};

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

  /// How many entries and quick notes get through [filter] on each day from
  /// [first] to [last]. A day without any isn't in there.
  Stream<Map<Day, int>> watchDays(
    EntryFilter filter, {
    required Day first,
    required Day last,
  }) => explainedStream(
    _database
        .matchingDays(
          first,
          last,
          filter.kind?.id,
          filter.folderId,
          filter.firstDay?.toString(),
          filter.lastDay?.toString(),
          filter.moods.length,
          [...filter.moods],
          filter.tagIds.length,
          [...filter.tagIds],
          filter.query,
        )
        .watch()
        .map(
          (days) => {
            for (final DayWithCount(:entryDate, :entryCount) in days)
              entryDate: entryCount,
          },
        ),
  );

  /// What there is to edit in an entry, or null if it isn't there any more. A
  /// folder or tag that has been deleted since is left out, and one that another
  /// took the place of is that one.
  Future<EntryVersion?> readEntry(String id) => _database.read(() async {
    final row = await _entryRow(id);
    if (row == null || row.deletedHlc != null) return null;
    return (content: await _shown(row), stamp: row.updatedHlc);
  });

  /// The stamp of the newest version of an entry, whenever that changes. Null if
  /// the entry isn't there, or not any more.
  Stream<String?> watchStamp(String id) {
    final entries = _database.entries;
    final query = _database.selectOnly(entries)
      ..addColumns([entries.updatedHlc])
      ..where(entries.id.equals(id) & entries.deletedHlc.isNull());
    return explainedStream(
      query
          .watchSingleOrNull()
          .map((row) => row?.read(entries.updatedHlc))
          .distinct(),
    );
  }

  /// Writes [content] as the entry called [id], which is a new one if there is
  /// none yet. Does nothing if it says the same already. Returns the stamp of
  /// the version that the journal has now.
  ///
  /// Its tags can be new ones. Then [newTags] has their names, by the id that
  /// each is to get, and they are made together with the entry.
  ///
  /// [madeFrom] is the stamp of the version that someone has been changing. If
  /// another device has changed the entry since that was read, the words from
  /// there are kept as a copy.
  ///
  /// This also brings back an entry that has been deleted, as the later change
  /// is the one that counts.
  Future<String> saveEntry(
    String id,
    EntryContent content, {
    Map<String, String> newTags = const {},
    String? madeFrom,
  }) => _database.change(() async {
    final old = await _entryRow(id);
    final tagIds = await _madeTags(content.tagIds, newTags);
    final wanted = content.copyWith(tagIds: tagIds);
    if (old != null && old.deletedHlc == null && await _shown(old) == wanted) {
      return old.updatedHlc;
    }
    final stamp = await _changes.stamp();
    await _writeEntry(
      EntryRow(
        localId: 0, // The table gives it one.
        id: id,
        kind: wanted.kind,
        entryDate: wanted.day,
        entryTime: wanted.time,
        title: wanted.title,
        bodyDelta: wanted.body.delta,
        bodyText: wanted.body.text,
        mood: wanted.mood,
        folderId: wanted.folderId,
        tagIds: tagIds,
        updatedHlc: stamp,
        // The rest is only written once, and never changes.
        createdAt: old?.createdAt ?? _now(),
        source: old?.source ?? EntrySource.app,
        sourceRef: old?.sourceRef,
        extras: old?.extras ?? '{}',
        madeFrom: const [],
      ),
      old: old,
      madeFrom: madeFrom,
    );
    return stamp;
  });

  /// Leaves a tombstone without what the entry said. It does keep where the
  /// entry came from, so that importing it again won't bring it back. If that was
  /// a row of a CSV file, it is a hash of the words.
  ///
  /// For [madeFrom], see [saveEntry]. Returns the stamp of the tombstone, or null
  /// if there is no such entry.
  Future<String?> deleteEntry(String id, {String? madeFrom}) =>
      _database.change(() async {
        final old = await _entryRow(id);
        if (old == null) return null;
        // Another device can have been first. Then there may still be a copy of
        // what is deleted here.
        final isCopied = madeFrom != null && madeFrom != old.updatedHlc;
        if (old.deletedHlc != null && !isCopied) return old.updatedHlc;
        final stamp = await _changes.stamp();
        await _writeEntry(
          EntryRow(
            localId: 0,
            id: id,
            kind: old.kind,
            entryDate: old.entryDate,
            title: '',
            bodyDelta: EntryBody.empty.delta,
            bodyText: '',
            tagIds: const [],
            createdAt: old.createdAt,
            updatedHlc: stamp,
            deletedHlc: stamp,
            source: old.source,
            sourceRef: old.sourceRef,
            extras: '{}',
            madeFrom: const [],
          ),
          old: old,
          madeFrom: madeFrom,
        );
        return stamp;
      });

  /// Writes [row] in place of [old], and puts it in the outbox.
  Future<void> _writeEntry(
    EntryRow row, {
    required EntryRow? old,
    required String? madeFrom,
  }) async {
    // A page can save twice at once. Then it doesn't know yet, the second time,
    // what has become of the version that it was changing.
    final last = _saves[row.id];
    final known = madeFrom == last?.from ? last?.to : madeFrom;
    if (madeFrom != null) {
      _saves[row.id] = (from: madeFrom, to: row.updatedHlc);
    }

    final EntryRow version;
    if (known != null &&
        old != null &&
        old.updatedHlc != known &&
        old.updatedHlc != madeFrom) {
      // Whoever has made the one here has seen to all that it was made from.
      version = row.copyWith(
        madeFrom: Merge.lastStamps({known, ...old.madeFrom}),
      );
      await _merge.addEntry(version);
    } else if (old != null) {
      // What no other device has seen can't be what they know this by. Unless it
      // is the first version: others can have made the same conflict copy.
      final isKnown =
          old.madeFrom.isEmpty ||
          !await _changes.isWaiting(RecordType.entry, row.id);
      version = row.copyWith(
        madeFrom: Merge.lastStamps([
          if (isKnown) old.updatedHlc,
          ...old.madeFrom,
        ]),
      );
      await _merge.putEntry(version);
    } else {
      version = row;
      await _merge.putEntry(version);
    }
    await _changes.queue(RecordType.entry, row.id, entryRecord(version));
  }

  /// Also if it is a tombstone.
  Future<EntryRow?> _entryRow(String id) => (_database.select(
    _database.entries,
  )..where((row) => row.id.equals(id))).getSingleOrNull();

  Future<EntryContent> _shown(EntryRow row) async {
    final replaced = {
      for (final name in await _database.select(_database.replacedNames).get())
        name.id: name.target,
    };
    final folder = switch (row.folderId) {
      final id? => await _liveFolder(replaced[id] ?? id),
      null => null,
    };
    // Two tags of an entry can have become one.
    final tagIds = {for (final id in row.tagIds) replaced[id] ?? id};
    final tags = await (_database.select(
      _database.tags,
    )..where((tag) => tag.deletedHlc.isNull() & tag.id.isIn(tagIds))).get();
    final liveTags = {for (final tag in tags) tag.id};
    return EntryContent(
      kind: row.kind,
      day: row.entryDate,
      time: row.entryTime,
      title: row.title,
      body: EntryBody(delta: row.bodyDelta, text: row.bodyText),
      mood: row.mood,
      folderId: folder?.id,
      tagIds: [...tagIds.where(liveTags.contains)],
    );
  }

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
            updatedHlc: await _changes.stamp(),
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
        updatedHlc: Value(await _changes.stamp()),
      ),
    );
  });

  /// Leaves a tombstone. The entries in the folder stay as they are, and read
  /// as being in none. Changing them too would let this win over what another
  /// device has written in them in the meantime.
  Future<void> deleteFolder(String id) => _database.change(() async {
    if (await _liveFolder(id) == null) return;
    final stamp = await _changes.stamp();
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
      _changes.queue(RecordType.folder, row.id, folderRecord(row));

  // Tags

  /// Every tag with how many entries have it, by name.
  Stream<List<TagWithCount>> watchTags() =>
      explainedStream(_database.tagList().watch());

  /// Returns the id of the tag called [name], which is a new one if there is
  /// none yet.
  Future<String> tagNamed(String name) =>
      _database.change(() => _tagNamed(name, newId: newRecordId(now: _now())));

  Future<String> _tagNamed(String name, {required String newId}) async {
    if (await _tagWithKey(keyOfName(name)) case final tag?) return tag.id;
    _checkName(name, taken: const []);
    final row = await _database
        .into(_database.tags)
        .insertReturning(
          TagsCompanion.insert(
            id: newId,
            name: name.trim(),
            nameKey: keyOfName(name),
            createdAt: _now(),
            updatedHlc: await _changes.stamp(),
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
    final other = await _tagWithKey(keyOfName(name));
    _checkName(name, taken: [if (other != null && other.id != id) other.name]);
    await _writeTag(
      id,
      TagsCompanion(
        name: Value(name.trim()),
        nameKey: Value(keyOfName(name)),
        updatedHlc: Value(await _changes.stamp()),
      ),
    );
  });

  /// Leaves a tombstone. The entries that had the tag stay as they are, as in
  /// [deleteFolder], and read as not having it.
  Future<void> deleteTag(String id) => _database.change(() async {
    if (await _liveTag(id) == null) return;
    final stamp = await _changes.stamp();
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
      _changes.queue(RecordType.tag, row.id, tagRecord(row));

  // Imports

  /// What [addImported] would do with [imported] now.
  Future<ImportPlan> planImport(ImportedJournal imported) =>
      _database.read(() => _planOf(imported));

  /// Adds the entries of [imported] that the journal doesn't have yet, with the
  /// folders and tags that they need. If it fails, nothing is added.
  ///
  /// It only does what someone has [agreed] to. If the journal has changed since,
  /// so that there is something else to ask, it does nothing. Of those that it is
  /// unsure about, it adds the [chosen] ones.
  ///
  /// One that another entry says already leaves a tombstone, as if it had been
  /// imported and deleted. So it stays away when the other one changes.
  ///
  /// A new folder that had no color gets the next one of [colors].
  Future<ImportResult> addImported(
    ImportedJournal imported, {
    required ImportPlan agreed,
    Set<ImportedEntry> chosen = const {},
    required List<int> colors,
  }) => _database.change(() async {
    final plan = await _planOf(imported);
    if (!plan.asksLike(agreed)) return (plan: plan, added: null);
    final entries = [
      ...plan.missing,
      for (final (:entry, reason: _) in plan.unsure)
        if (chosen.contains(entry)) entry,
    ];
    final same = plan.same;
    if (entries.isEmpty && same.isEmpty) return (plan: plan, added: entries);
    String idOf(ImportedEntry entry) =>
        importedRecordId('${imported.source.id} ${plan.refOf(entry)}');

    // Only one that was chosen can have a tombstone.
    final skipped = <String, String>{};
    for (final entry in chosen) {
      final id = idOf(entry);
      if (await _entryRow(id) case final old?) {
        skipped[id] = old.updatedHlc;
        await _changes.unqueue(RecordType.entry, id);
        await (_database.delete(
          _database.entries,
        )..where((row) => row.id.equals(id))).go();
      }
    }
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
    final stamps = await _changes.stamps(entries.length);
    // The lowest there is. Where the entry was imported after all, such as on
    // another device, it wins over its tombstone.
    final lowest = '${Hlc(0, 0, await _changes.deviceId())}';
    final rows = [
      for (final (at, entry) in entries.indexed)
        EntryRow(
          localId: 0, // The table gives it one.
          id: idOf(entry),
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
          sourceRef: plan.refOf(entry),
          extras: jsonEncode(entry.extras),
          madeFrom: [?skipped[idOf(entry)]],
        ),
      for (final entry in same)
        EntryRow(
          localId: 0,
          id: idOf(entry),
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
          sourceRef: plan.refOf(entry),
          extras: '{}',
          madeFrom: const [],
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
              _changes.outboxRow(RecordType.entry, row.id, entryRecord(row)),
          ]),
      );
    }
    return (plan: plan, added: entries);
  });

  Future<ImportPlan> _planOf(ImportedJournal imported) async {
    final entries = _database.entries;
    final rows =
        await (_database.selectOnly(entries)..addColumns([
              entries.entryDate,
              entries.entryTime,
              entries.title,
              entries.bodyText,
              entries.folderId,
              entries.tagIds,
              entries.createdAt,
              entries.updatedHlc,
              entries.deletedHlc,
              entries.source,
              entries.sourceRef,
              entries.extras,
            ]))
            .get();
    final folderNames = {
      for (final folder in await _liveFolders()) folder.id: folder.name,
    };
    final tagNames = {
      for (final tag in await (_database.select(
        _database.tags,
      )..where((tag) => tag.deletedHlc.isNull())).get())
        tag.id: tag.name,
    };
    final known = KnownEntries(imported.source);
    for (final row in rows) {
      final isDeleted = row.read(entries.deletedHlc) != null;
      known.add(
        KnownEntry(
          source: row.readWithConverter(entries.source)!,
          ref: row.read(entries.sourceRef),
          day: row.readWithConverter(entries.entryDate)!,
          time: row.readWithConverter<ClockTime?, String>(entries.entryTime),
          title: row.read(entries.title)!,
          text: row.read(entries.bodyText)!,
          createdAt: row.readWithConverter(entries.createdAt)!,
          isDeleted: isDeleted,
          // See addImported.
          wasSkipped:
              isDeleted &&
              Hlc.parse(row.read(entries.updatedHlc)!).milliseconds == 0,
          details: () => (
            folder: folderNames[row.read(entries.folderId)],
            tags: [
              for (final id in row.readWithConverter(entries.tagIds)!)
                ?tagNames[id],
            ],
            extras: row.read(entries.extras)!,
          ),
        ),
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
          .where((folder) => keyOfName(folder.name) == keyOfName(name))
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
    final id = importedRecordId('$type ${keyOfName(name)}');
    final used = switch (type) {
      RecordType.folder => await _folderRow(id),
      _ => await _tagRow(id),
    };
    return used == null ? id : newRecordId(now: _now());
  }

  // For every kind of record

  void _checkName(String name, {required Iterable<String> taken}) {
    if (name.trim().isEmpty) throw ArgumentError('A name is needed.');
    if (taken.map(keyOfName).contains(keyOfName(name))) throw const NameTaken();
  }
}

/// There is already a folder or tag by that name.
final class NameTaken implements Exception {
  const NameTaken();

  @override
  String toString() => 'NameTaken';
}
