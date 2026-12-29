import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:privatium/data/ids.dart';
import 'package:privatium/data/sqlcipher.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/recovery_code.dart';
import 'package:privatium/vault/vault_crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import '../drift/journal/generated/schema.dart';
import 'big_journal.dart';
import 'hex.dart';
import 'test_vault.dart';

/// The copies of the journal in [folder], by their names. While something is
/// written in the journal itself, SQLite has a journal.db-journal next to it.
Map<String, File> copiesIn(Directory folder) => {
  for (final file in folder.listSync().whereType<File>())
    if (file.uri.pathSegments.last case final name
        when name.startsWith('journal.') && !name.startsWith('journal.db'))
      name: file,
};

/// What an older version of the app has left on a device: a journal with its
/// tables, and the keyring for that. The password is [testPassword].
final class OldJournal {
  OldJournal._(this.folder, this._key);

  /// Every version of the tables that isn't today's.
  static final versions = GeneratedHelper.versions.take(
    GeneratedHelper.versions.length - 1,
  );

  /// Makes one in [folder], with version [tables] of the tables.
  static Future<OldJournal> make(
    Directory folder,
    VaultCrypto crypto, {
    required int tables,
  }) async {
    final dataKey = crypto.newKey();
    final keyring = await Keyring.create(
      crypto,
      dataKey: dataKey,
      password: testPassword,
      recoveryCode: RecoveryCode(crypto.randomBytes(RecoveryCode.entropyBytes)),
      settings: quickArgon2,
    );
    await KeyringFile(folder).write(keyring);
    final key = dataKey.runUnlockedSync(
      (bytes) => crypto.deriveKey(bytes, purpose: 'privatium-sqlcipher-v1'),
    );
    final old = OldJournal._(folder, key.extractBytes());

    // The tables as they were made then, from their snapshot.
    final database = GeneratedHelper().databaseForVersion(
      NativeDatabase(old.file, setup: useKey(Uint8List.fromList(old._key))),
      tables,
    );
    await database.customStatement(
      "INSERT INTO meta VALUES ('auto_lock_minutes', '15')",
    );
    // Version 1 had no more than that.
    if (tables > 1) {
      await fillJournal(database, count: 50);
      await database.customStatement(
        "INSERT INTO meta VALUES ('device_id', ?)",
        [newDeviceId()],
      );
    }
    await database.close();
    return old;
  }

  final Directory folder;
  final Uint8List _key;

  File get file => File('${folder.path}/journal.db');

  Map<String, File> get copies => copiesIn(folder);

  Database _open(File file, OpenMode mode) =>
      sqlite3.open(file.path, mode: mode)
        ..execute('PRAGMA key = "x\'${toHex(_key)}\'"');

  /// Changes the journal behind the app's back.
  void change(String statement) => _open(file, OpenMode.readWrite)
    ..execute(statement)
    ..close();

  /// Everything in [file], read without the app's code.
  ({int version, Map<String, List<Map<String, Object?>>> rows}) read(
    File file,
  ) {
    final database = _open(file, OpenMode.readOnly);
    try {
      final tables = database.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
      );
      return (
        version: database.userVersion,
        rows: {
          for (final {'name': name as String} in tables)
            name: [
              for (final row in database.select('SELECT * FROM "$name"'))
                {...row},
            ],
        },
      );
    } finally {
      database.close();
    }
  }
}
