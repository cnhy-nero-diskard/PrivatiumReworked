import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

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
  /// Throws [JournalUnreadable] if the key is wrong or the file is damaged.
  static Future<JournalDatabase> open(
    File file, {
    required Uint8List key,
  }) async {
    final database = JournalDatabase(
      NativeDatabase.createInBackground(file, setup: _unlock(key)),
    );
    try {
      // The file is only opened, and the key only tried, by the first query.
      await database.customSelect('SELECT count(*) FROM sqlite_master').get();
    } catch (error) {
      await database.close();
      throw JournalUnreadable(error);
    }
    return database;
  }

  @override
  int get schemaVersion => 1;

  Future<String?> readMeta(String key) async {
    final row = await (select(
      meta,
    )..where((row) => row.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> writeMeta(String key, String value) =>
      into(meta).insertOnConflictUpdate(MetaRow(key: key, value: value));
}

/// The journal's file doesn't open with this key, or is damaged.
final class JournalUnreadable implements Exception {
  const JournalUnreadable(this.cause);

  final Object cause;

  @override
  String toString() => 'JournalUnreadable: $cause';
}

/// Runs on the database's own isolate, before anything else uses the file.
///
/// The key becomes a string only there. A string can't be wiped, but that
/// isolate and its memory are gone once the database is closed.
DatabaseSetup _unlock(Uint8List key) => (database) {
  // Plain SQLite would ignore the key and write the journal unencrypted.
  if (database.select('PRAGMA cipher_version').isEmpty) {
    throw StateError('This build has no SQLCipher.');
  }
  // The x'...' form is a raw key: SQLCipher uses it as it is, without its own
  // slow step for turning a password into one.
  try {
    database.execute('PRAGMA key = "x\'${_hex(key)}\'"');
  } on SqliteException catch (error) {
    // Its message quotes the statement, and with it the key.
    throw StateError('SQLCipher refused the key (${error.resultCode}).');
  }
};

String _hex(Uint8List bytes) =>
    [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();
