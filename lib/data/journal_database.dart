import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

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
  /// Throws [JournalUnreadable] if the key is wrong or the file is damaged.
  static Future<JournalDatabase> open(
    File file, {
    required Uint8List key,
  }) async {
    final database = JournalDatabase(
      NativeDatabase.createInBackground(file, setup: useKey(key)),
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
