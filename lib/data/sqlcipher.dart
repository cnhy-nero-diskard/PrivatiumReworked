import 'dart:ffi' show AllocatorAlloc, Uint8, Uint8Pointer, nullptr;
import 'dart:typed_data';

import 'package:drift/native.dart' show DatabaseSetup;
import 'package:ffi/ffi.dart' show malloc;
import 'package:sqlite3/sqlite3.dart' show Database, SqlError;
import 'package:sqlite3/unstable/ffi_bindings.dart' show sqlite3_exec;

/// Gives SQLCipher a 256-bit [key], before anything else uses the file.
///
/// Drift runs this on the database's own isolate, which gets its own copy of
/// [key]. That copy is wiped here.
DatabaseSetup useKey(Uint8List key) => (database) {
  // Plain SQLite would ignore the key and write the journal unencrypted.
  if (database.select('PRAGMA cipher_version').isEmpty) {
    throw StateError('This build has no SQLCipher.');
  }
  // Drift tries again after a failure, and SQLCipher would take the zeros of a
  // wiped key for a real one.
  if (key.every((byte) => byte == 0)) {
    throw StateError('The key has been wiped.');
  }
  try {
    _setKey(database, key);
  } finally {
    key.fillRange(0, key.length, 0);
  }
};

/// Opens the file with [key], as [useKey] does, and encrypts all of it again with
/// [newKey]. From then on, only that one opens it.
DatabaseSetup changeKey(Uint8List key, Uint8List newKey) => (database) {
  useKey(key)(database);
  try {
    // SQLCipher only looks at the old key when something is read.
    database.select('SELECT count(*) FROM sqlite_master');
    _setKey(database, newKey, pragma: 'rekey');
  } finally {
    newKey.fillRange(0, newKey.length, 0);
  }
};

/// SQLCipher only takes a raw key as text, inside a statement. A Dart string
/// can't be wiped and could stay in memory long after the journal is locked, so
/// this writes the statement in memory that can.
void _setKey(Database database, Uint8List key, {String pragma = 'key'}) {
  // The x'...' form is a raw key: SQLCipher uses it as it is, without its own
  // slow step for turning a password into one.
  final start = 'PRAGMA $pragma = "x\'';
  const end = '\'"\x00';
  const digits = '0123456789abcdef';

  final length = start.length + key.length * 2 + end.length;
  final statement = malloc<Uint8>(length);
  final text = statement.asTypedList(length);
  try {
    var at = 0;
    void add(int character) => text[at++] = character;
    start.codeUnits.forEach(add);
    for (final byte in key) {
      add(digits.codeUnitAt(byte >> 4));
      add(digits.codeUnitAt(byte & 0xf));
    }
    end.codeUnits.forEach(add);

    final result = sqlite3_exec(
      database.handle.cast(),
      statement.cast(),
      nullptr,
      nullptr,
      nullptr,
    );
    if (result != SqlError.SQLITE_OK) {
      throw StateError('SQLCipher refused the key ($result).');
    }
  } finally {
    text.fillRange(0, length, 0);
    malloc.free(statement);
  }
}
