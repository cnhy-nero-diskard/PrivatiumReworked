import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/isolate.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/common.dart' show SqlError;

import 'columns.dart';
import 'day.dart';
import 'ids.dart';
import 'journal_database.steps.dart';
import 'sqlcipher.dart';

part 'journal_database.g.dart';

/// Facts about this copy of the journal, one per row.
@DataClassName('MetaRow')
class Meta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// The journal on this device: one SQLCipher file, encrypted as a whole.
///
/// Its tables are in journal.drift. Drift keeps the schema version in the file
/// itself, and the steps from one version to the next are in [migration].
@DriftDatabase(tables: [Meta], include: {'journal.drift'})
class JournalDatabase extends _$JournalDatabase {
  JournalDatabase(super.executor, {String? writerId, this._beforeUpgrade})
    : writerId = writerId ?? newDeviceId();

  /// An id for the time that the file is open now. It isn't written down, so no
  /// copy of the file can go by the same one. Hlc.next says what it is for.
  final String writerId;

  final Future<void> Function(int tables)? _beforeUpgrade;

  /// Opens [file] with a 256-bit [key], creating it if it isn't there. A file
  /// from an older version of the app gets today's tables.
  ///
  /// Before those are changed, this waits for [beforeUpgrade], which gets the
  /// version of the ones in the file. If that fails, nothing is changed.
  ///
  /// Throws [JournalUnreadable] if the key is wrong or the file is damaged,
  /// [JournalUnavailable] if the file can't be used right now, and
  /// [JournalTooNew] if a newer version of the app has changed its tables.
  static Future<JournalDatabase> open(
    File file, {
    required Uint8List key,
    Future<void> Function(int tables)? beforeUpgrade,
  }) => _open(file, useKey(key), beforeUpgrade: beforeUpgrade);

  /// Like [open], and encrypts all of [file] again with [newKey]. If that is cut
  /// off, it still has the old key.
  static Future<JournalDatabase> openWithNewKey(
    File file, {
    required Uint8List key,
    required Uint8List newKey,
  }) => _open(file, changeKey(key, newKey));

  static Future<JournalDatabase> _open(
    File file,
    DatabaseSetup setup, {
    Future<void> Function(int tables)? beforeUpgrade,
  }) async {
    final database = JournalDatabase(
      NativeDatabase.createInBackground(file, setup: setup),
      beforeUpgrade: beforeUpgrade,
    );
    try {
      // The file is only opened, and the key only tried, by the first query.
      await explained(
        database.customSelect('SELECT count(*) FROM sqlite_master').get(),
      );
    } catch (_) {
      await database.close();
      rethrow;
    }
    return database;
  }

  /// The row of [meta] with this copy's id, which other devices know it by.
  static const deviceIdRow = 'device_id';

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => _migrated(() async {
      await migrator.createAll();
      await _addDeviceId();
    }),
    onUpgrade: (migrator, from, to) async {
      if (from > to) throw JournalTooNew(from);
      // Nothing has been written since the file was opened.
      await _beforeUpgrade?.call(from);
      await _migrated(() => _steps(migrator, from, to));
    },
  );

  /// From each version to the next. A step that has been released never
  /// changes, as there are journals that have already taken it.
  late final OnUpgrade _steps = stepByStep(
    from1To2: (migrator, schema) async {
      // All that version 2 has. M1's journals only had meta, which stays.
      await migrator.createAll();
      await _addDeviceId();
    },
    from2To3: (migrator, schema) async {
      await migrator.createIndex(schema.entriesByDay);
      // The search index keeps the start of every word now. What it keeps can't
      // be changed, so it is made again, out of the entries.
      await migrator.drop(schema.entriesFts);
      await migrator.createTable(schema.entriesFts);
      await customStatement(
        "INSERT INTO entries_fts (entries_fts) VALUES ('rebuild')",
      );
    },
    from3To4: (migrator, schema) async {
      await migrator.addColumn(schema.entries, schema.entries.madeFrom);
      await migrator.addColumn(schema.folders, schema.folders.mergedInto);
      await migrator.create(schema.replacedNames);
      await migrator.createTable(schema.uploads);
    },
  );

  /// Does all of [work] or nothing, the version number included. Drift writes
  /// that number only afterwards, so if the app were stopped just before, the
  /// next start would do the same work again and fail.
  Future<void> _migrated(Future<void> Function() work) => transaction(() async {
    await work();
    await customStatement('PRAGMA user_version = $schemaVersion');
  });

  Future<void> _addDeviceId() => customStatement(
    'INSERT INTO meta (key, value) VALUES (?, ?)',
    [deviceIdRow, newDeviceId()],
  );

  /// Does all of [work] or nothing.
  Future<T> change<T>(Future<T> Function() work) =>
      _beforeClosing(() => transaction(work));

  /// Lets [work] read several things as they are at one moment.
  Future<T> read<T>(Future<T> Function() work) =>
      _beforeClosing(() => transaction(work));

  final _going = <Future<void>>{};
  bool _isClosing = false;

  /// Does [work], which [close] waits for. If the file is being closed already,
  /// nothing is started, as it would only be cut off.
  Future<T> _beforeClosing<T>(Future<T> Function() work) {
    if (_isClosing) return Future.error(StateError('The journal is closed.'));
    final result = explained(work());
    final done = result.then<void>((_) {}, onError: (_) {});
    _going.add(done);
    done.whenComplete(() => _going.remove(done));
    return result;
  }

  /// Looks for damage in the whole file. Throws a [JournalUnreadable] if there is
  /// any.
  Future<void> check() async {
    for (final pragma in ['cipher_integrity_check', 'integrity_check']) {
      final found = await explained(customSelect('PRAGMA $pragma').get());
      // SQLCipher says nothing if all is well, and SQLite says "ok".
      if (found.any((row) => row.data.values.single != 'ok')) {
        throw const JournalUnreadable.value();
      }
    }
  }

  final _closed = Completer<void>();

  /// Done when [close] is, even if that failed.
  Future<void> get closed => _closed.future;

  /// Closes the file, once everything that was started is written. Drift would
  /// cut that off, and what someone typed last would be gone.
  @override
  Future<void> close() async {
    try {
      while (_going.isNotEmpty) {
        await Future.wait(_going);
      }
      _isClosing = true;
      await super.close();
    } finally {
      if (!_closed.isCompleted) _closed.complete();
    }
  }

  Future<String?> readMeta(String key) async {
    final row = await explained(
      (select(meta)..where((row) => row.key.equals(key))).getSingleOrNull(),
    );
    return row?.value;
  }

  Future<void> writeMeta(String key, String value) => _beforeClosing(
    () => into(meta).insertOnConflictUpdate(MetaRow(key: key, value: value)),
  );

  Future<void> deleteMeta(String key) => _beforeClosing(
    () => (delete(meta)..where((row) => row.key.equals(key))).go(),
  );
}

/// The journal's file doesn't open with this key, or is damaged.
final class JournalUnreadable implements Exception {
  const JournalUnreadable(this.code);

  /// For a value in it that no version of the app would write.
  const JournalUnreadable.value() : this(SqlError.SQLITE_CORRUPT);

  /// SQLite's number for what went wrong. Its message is left out, as that can
  /// quote what was being written.
  final int code;

  @override
  String toString() => 'JournalUnreadable: SQLite error $code';
}

/// The journal's file can't be used right now, such as when the disk is full or
/// another program has it open. That says nothing bad about what is in it.
final class JournalUnavailable implements Exception {
  const JournalUnavailable(this.code);

  /// See [JournalUnreadable.code].
  final int code;

  @override
  String toString() => 'JournalUnavailable: SQLite error $code';
}

/// A newer version of the app has changed the journal's tables, in a way that
/// this one doesn't know.
final class JournalTooNew implements Exception {
  const JournalTooNew(this.version);

  /// The version of the tables.
  final int version;

  @override
  String toString() => 'JournalTooNew: version $version';
}

/// The journal's file is gone, or there is nothing in it.
final class JournalMissing implements Exception {
  const JournalMissing();

  @override
  String toString() => 'JournalMissing';
}

/// Waits for [work] on the journal, and turns SQLite's errors into what they
/// mean for it: a [JournalUnreadable] or a [JournalUnavailable].
Future<T> explained<T>(Future<T> work) async {
  try {
    return await work;
  } catch (error, stack) {
    Error.throwWithStackTrace(_meaning(error), stack);
  }
}

/// Like [explained], for a query that keeps answering.
Stream<T> explainedStream<T>(Stream<T> answers) => answers.handleError(
  (Object error, StackTrace stack) =>
      Error.throwWithStackTrace(_meaning(error), stack),
);

Object _meaning(Object error) => switch (error) {
  // From the isolate that has the file open.
  DriftRemoteException(:final remoteCause) => _meaning(remoteCause),
  // Drift couldn't undo a change, because SQLite already had. It does that by
  // itself when the disk is full.
  CouldNotRollBackException(:final cause) => _meaning(cause),
  SqliteException(:final resultCode) => switch (resultCode) {
    SqlError.SQLITE_NOTADB ||
    SqlError.SQLITE_CORRUPT => JournalUnreadable(resultCode),
    _ => JournalUnavailable(resultCode),
  },
  // From the converters of the columns.
  FormatException() => const JournalUnreadable.value(),
  _ => error,
};
