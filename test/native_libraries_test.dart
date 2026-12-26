import 'package:flutter_test/flutter_test.dart';
import 'package:sodium/sodium_sumo.dart';
import 'package:sqlite3/sqlite3.dart';

/// Checks that the native libraries bundled with the app are the ones the plan
/// relies on. Dart can silently fall back to the system's plain SQLite, which
/// would leave the journal unencrypted, so this must fail loudly.
void main() {
  group('the bundled SQLite', () {
    late Database db;

    setUp(() => db = sqlite3.openInMemory());
    tearDown(() => db.close());

    test('is SQLCipher 4', () {
      final rows = db.select('PRAGMA cipher_version');

      expect(rows, isNotEmpty, reason: 'plain SQLite returns no row here');
      expect(rows.single.values.single, startsWith('4.'));
    });

    test('keeps temporary tables in memory, as they are not encrypted', () {
      final options = db
          .select('PRAGMA compile_options')
          .map((row) => row.values.single);

      // 2 means memory unless told otherwise, 3 means always.
      expect(options, contains(matches(r'^TEMP_STORE=[23]$')));
      expect(db.select('PRAGMA temp_store').single.values.single, isNot(1));
    });

    test('has FTS5 for search', () {
      db
        ..execute('CREATE VIRTUAL TABLE notes USING fts5(title, body)')
        ..execute("INSERT INTO notes VALUES ('Monday', 'rain all day')");

      expect(db.select("SELECT title FROM notes WHERE notes MATCH 'rain'"), [
        {'title': 'Monday'},
      ]);
    });
  });

  group('the bundled libsodium', () {
    late SodiumSumo sodium;

    setUpAll(() async => sodium = await SodiumSumoInit.init());

    test('has XChaCha20-Poly1305 with the sizes in the file format', () {
      final aead = sodium.crypto.aeadXChaCha20Poly1305IETF;

      expect(aead.keyBytes, 32);
      expect(aead.nonceBytes, 24);
      expect(aead.aBytes, 16);
    });

    test('has Argon2id with a 16-byte salt and the planned settings', () {
      final pwhash = sodium.crypto.pwhash;

      expect(
        CryptoPwhashAlgorithm.values,
        contains(CryptoPwhashAlgorithm.argon2id13),
      );
      expect(pwhash.saltBytes, 16);
      expect(pwhash.memLimitMin, lessThanOrEqualTo(64 * 1024 * 1024));
      expect(pwhash.opsLimitMin, lessThanOrEqualTo(3));
    });

    test('has HKDF-SHA256 for a 256-bit key', () {
      final hkdf = sodium.crypto.kdfHkdfSha256;

      expect(hkdf.bytesMin, lessThanOrEqualTo(32));
      expect(hkdf.bytesMax, greaterThanOrEqualTo(32));
    });
  });
}
