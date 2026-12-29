import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/vault/journal_copy.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/vault/vault_crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/fake_biometric_seal.dart';
import '../support/old_journal.dart';
import '../support/test_vault.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late VaultCrypto crypto;
  late Directory folder;
  late DateTime now;

  setUpAll(() async => crypto = await VaultCrypto.load());
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('privatium_copy_');
    now = DateTime(2026, 12, 29, 21);
  });
  tearDown(() => folder.delete(recursive: true));

  Future<Vault> start() async {
    final vault = await Vault.open(
      folder: folder,
      crypto: crypto,
      biometrics: FakeBiometricSeal(),
      settings: quickArgon2,
      now: () => now,
    );
    addTearDown(vault.lock);
    return vault;
  }

  /// Makes a journal from before, and starts the app that will upgrade it.
  Future<(OldJournal, Vault)> withOldJournal({int tables = 3}) async {
    final old = await OldJournal.make(folder, crypto, tables: tables);
    return (old, await start());
  }

  for (final tables in OldJournal.versions) {
    test('a journal with version $tables of the tables is copied', () async {
      final (old, vault) = await withOldJournal(tables: tables);
      final before = old.file.readAsBytesSync();
      final contents = old.read(old.file);
      expect(contents.version, tables);
      expect(contents.rows['entries']?.length, tables > 1 ? 50 : null);

      await vault.unlockWithPassword(testPassword);
      final MapEntry(key: name, value: copy) = old.copies.entries.single;
      expect(name, 'journal.v$tables.2026-12-29.db');
      expect(copy.readAsBytesSync(), before);
      // It opens with the same key, and has all that was in there.
      final copied = old.read(copy);
      expect(copied.version, tables);
      expect(copied.rows, contents.rows);
      // And the journal itself has today's tables.
      expect(old.read(old.file).version, vault.database.schemaVersion);
      expect(vault.autoLockAfter, const Duration(minutes: 15));
    });
  }

  test('the copy takes the key too', () async {
    final (old, vault) = await withOldJournal();
    await vault.unlockWithPassword(testPassword);
    final copy = sqlite3.open(old.copies.values.single.path);
    addTearDown(copy.close);
    expect(
      () => copy.select('SELECT * FROM entries'),
      throwsA(isA<SqliteException>()),
    );
  });

  test('there is none without an upgrade', () async {
    final (old, vault) = await withOldJournal();
    await vault.unlockWithPassword(testPassword);
    old.copies.values.single.deleteSync();
    for (var time = 0; time < 2; time++) {
      await vault.lock();
      await vault.unlockWithPassword(testPassword);
    }
    expect(old.copies, isEmpty);
  });

  test('nor for a new journal', () async {
    final vault = await start();
    await vault.prepare(testPassword);
    await vault.create();
    final names = [
      for (final file in folder.listSync()) file.uri.pathSegments.last,
    ];
    expect(names, unorderedEquals(['keyring.enc', 'journal.db']));
  });

  test('without a copy, nothing is changed', () async {
    final (old, vault) = await withOldJournal();
    final before = old.file.readAsBytesSync();
    // In the way of what it writes first.
    final obstacle = File('${folder.path}/copying/file')
      ..createSync(recursive: true);

    for (var time = 0; time < 2; time++) {
      await expectLater(
        vault.unlockWithPassword(testPassword),
        throwsA(
          isA<JournalNotCopied>().having((e) => e.isFull, 'isFull', isFalse),
        ),
      );
      expect(vault.status, VaultStatus.locked);
      expect(old.file.readAsBytesSync(), before);
      expect(old.copies, isEmpty);
    }

    // It works once there is room for it.
    obstacle.parent.deleteSync(recursive: true);
    await vault.unlockWithPassword(testPassword);
    expect(vault.status, VaultStatus.unlocked);
    expect(old.copies.values.single.readAsBytesSync(), before);
  });

  test('one that was cut off is not used', () async {
    final old = await OldJournal.make(folder, crypto, tables: 3);
    final before = old.file.readAsBytesSync();
    // What is there if the app was stopped halfway.
    final unfinished = File('${folder.path}/copying')
      ..writeAsBytesSync(before.sublist(0, before.length ~/ 2));
    final vault = await start();
    expect(old.copies, isEmpty);

    await vault.unlockWithPassword(testPassword);
    expect(old.copies.values.single.readAsBytesSync(), before);
    expect(unfinished.existsSync(), isFalse);
  });

  test('it is there even if the upgrade fails after that', () async {
    final (old, vault) = await withOldJournal();
    final before = old.read(old.file);
    // This is in the way of a column that the upgrade adds.
    old.change('ALTER TABLE folders ADD COLUMN merged_into TEXT');
    await expectLater(
      vault.unlockWithPassword(testPassword),
      throwsA(isA<JournalUnavailable>()),
    );
    expect(vault.status, VaultStatus.locked);
    expect(old.read(old.file).version, 3);
    expect(old.copies, hasLength(1));

    // Another try copies it again.
    old.change('ALTER TABLE folders DROP COLUMN merged_into');
    await vault.unlockWithPassword(testPassword);
    final copied = old.read(old.copies.values.single);
    expect(copied.version, 3);
    expect(copied.rows, before.rows);
  });
}
