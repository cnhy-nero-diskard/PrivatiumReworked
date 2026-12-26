import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/isolate.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/common.dart' show SqlError;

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
/// Drift keeps the schema version in the file itself. Entries, folders and
/// tags arrive with M2.
@DriftDatabase(tables: [Meta])
class JournalDatabase extends _$JournalDatabase {
  JournalDatabase(super.executor);

  /// Opens [file] with a 256-bit [key], creating it if it isn't there.
  ///
  /// Throws [JournalUnreadable] if the key is wrong or the file is damaged, and
  /// [JournalUnavailable] if the file can't be used right now.
  static Future<JournalDatabase> open(
    File file, {
    required Uint8List key,
  }) async {
    final database = JournalDatabase(
      NativeDatabase.createInBackground(file, setup: useKey(key)),
    );
    try {
      // The file is only opened, and the key only tried, by the first query.
      await _explained(
        database.customSelect('SELECT count(*) FROM sqlite_master').get(),
      );
    } catch (_) {
      await database.close();
      rethrow;
    }
    return database;
  }

  @override
  int get schemaVersion => 1;

  Future<String?> readMeta(String key) async {
    final row = await _explained(
      (select(meta)..where((row) => row.key.equals(key))).getSingleOrNull(),
    );
    return row?.value;
  }

  Future<void> writeMeta(String key, String value) => _explained(
    into(meta).insertOnConflictUpdate(MetaRow(key: key, value: value)),
  );
}

/// The journal's file doesn't open with this key, or is damaged.
final class JournalUnreadable implements Exception {
  const JournalUnreadable(this.code);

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

/// Waits for [work], and turns SQLite's errors into what they mean for the
/// journal.
Future<T> _explained<T>(Future<T> work) async {
  try {
    return await work;
  } on DriftRemoteException catch (error) {
    final cause = error.remoteCause;
    if (cause is! SqliteException) rethrow;
    throw switch (cause.resultCode) {
      SqlError.SQLITE_NOTADB ||
      SqlError.SQLITE_CORRUPT => JournalUnreadable(cause.resultCode),
      final code => JournalUnavailable(code),
    };
  }
}
