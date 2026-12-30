import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/vault/journal_copy.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/vault/vault_crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/fake_biometric_seal.dart';
import '../support/installed_app.dart';
import '../support/memory_storage.dart';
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

  test('it is deleted at the first unlock after 30 days', () async {
    final (old, vault) = await withOldJournal();
    await vault.unlockWithPassword(testPassword);
    final other = File('${folder.path}/journal.v3.2026-13-32.db')..createSync();
    Future<void> unlockOn(DateTime time) async {
      await vault.lock();
      now = time;
      await vault.unlockWithPassword(testPassword);
    }

    // With a clock that was put back too.
    for (final time in [DateTime(2026, 12), DateTime(2027, 1, 28, 23, 59)]) {
      await unlockOn(time);
      expect(old.copies, hasLength(2), reason: '$time');
    }
    await unlockOn(DateTime(2027, 1, 29));
    // The app hasn't made this one, as there is no such day.
    expect(old.copies.values.single.path, other.path);
    expect(vault.status, VaultStatus.unlocked);
  });

  test('it goes after 30 days although the clock was ahead', () async {
    now = DateTime(2030);
    final (old, vault) = await withOldJournal();
    await vault.unlockWithPassword(testPassword);
    // The clock is put right, and then more than 30 days go by.
    for (final time in [DateTime(2026, 12, 30), DateTime(2027, 2)]) {
      await vault.lock();
      now = time;
      await vault.unlockWithPassword(testPassword);
    }
    expect(old.copies, isEmpty);
  });

  test('but not before that, and its name says both days', () async {
    now = DateTime(2030);
    final (old, vault) = await withOldJournal();
    await vault.unlockWithPassword(testPassword);
    final before = old.copies.values.single.readAsBytesSync();
    for (final time in [
      DateTime(2026, 12, 30),
      DateTime(2027, 1, 29, 23, 59),
    ]) {
      await vault.lock();
      now = time;
      await vault.unlockWithPassword(testPassword);
      expect(old.copies.keys, ['journal.v3.2030-01-01.2026-12-30.db']);
      expect(old.copies.values.single.readAsBytesSync(), before);
    }
    await vault.lock();
    now = DateTime(2027, 1, 30);
    await vault.unlockWithPassword(testPassword);
    expect(old.copies, isEmpty);
  });

  // From when the tables had changed the last time.
  for (final last in [
    'journal.v2.2026-12-20.db',
    'journal.v2.2030-01-01.2026-12-20.db',
  ]) {
    test('another upgrade puts a new one in the place of $last', () async {
      final old = await OldJournal.make(folder, crypto, tables: 3);
      final before = old.file.readAsBytesSync();
      File('${folder.path}/$last').writeAsBytesSync([1, 2, 3]);
      final obstacle = Directory('${folder.path}/copying')..createSync();
      final vault = await start();

      // Not before the new one is complete.
      await expectLater(
        vault.unlockWithPassword(testPassword),
        throwsA(isA<JournalNotCopied>()),
      );
      expect(old.copies.keys, [last]);

      obstacle.deleteSync();
      await vault.unlockWithPassword(testPassword);
      expect(old.copies.keys, ['journal.v3.2026-12-29.db']);
      expect(old.copies.values.single.readAsBytesSync(), before);
    });
  }

  test('it is deleted when the journal joins another', () async {
    final shared = MemoryFolder();
    await InstalledApp.withJournal('Mac', shared);
    final app = await InstalledApp.on('Phone', shared);
    final old = await OldJournal.make(app.folder, crypto, tables: 3);
    await app.vault.reload();
    await app.vault.unlockWithPassword(testPassword);
    expect(old.copies, hasLength(1));

    final found = await app.sync.connect();
    // Not yet, as nothing has happened to the journal.
    await expectLater(
      app.sync.joinWithPassword(found!, testPassword, ownPassword: 'a guess'),
      throwsA(isA<WrongOwnPassword>()),
    );
    expect(old.copies, hasLength(1));
    await app.sync.joinWithPassword(
      found,
      testPassword,
      ownPassword: testPassword,
    );
    await app.synced();
    expect(old.copies, isEmpty);
    expect(await app.shown(), hasLength(50));
  });

  test('it is never sent anywhere', () async {
    final shared = MemoryFolder();
    final app = await InstalledApp.on('Phone', shared);
    final old = await OldJournal.make(app.folder, crypto, tables: 3);
    await app.vault.reload();
    await app.vault.unlockWithPassword(testPassword);
    final copy = old.copies.values.single;
    final bytes = copy.readAsBytesSync();
    expect(await app.sync.connect(), isNull);
    await app.synced();
    await app.sync.sendEverything();

    expect(shared.snapshots, isNotEmpty);
    for (final file in shared.files) {
      expect(file.name, matches(RegExp(r'^(keyring|device|ops|snap)\.')));
      expect(file.bytes, isNot(bytes));
    }
    expect(copy.readAsBytesSync(), bytes);
  });

  group('in the place of the journal', () {
    /// Does what the README says under "Go back to the copy of your journal".
    Future<void> goBack(InstalledApp app) async {
      // 1. Quit Privatium.
      await app.vault.lock();
      // 3. Move the journal out of its folder.
      final elsewhere = await Directory.systemTemp.createTemp('privatium_bad_');
      addTearDown(() => elsewhere.delete(recursive: true));
      for (final name in ['journal.db', 'journal.db-journal']) {
        final file = File('${app.folder.path}/$name');
        if (file.existsSync()) file.renameSync('${elsewhere.path}/$name');
      }
      // 4. Give its name to the copy.
      final copy = copiesIn(app.folder).values.single;
      copy.renameSync('${app.folder.path}/journal.db');
      // 5. Open Privatium, and unlock it with the password.
      await app.kill();
      await app.vault.unlockWithPassword(testPassword);
    }

    test('it opens, and has everything from before the upgrade', () async {
      final app = await InstalledApp.on('Mac', MemoryFolder());
      final old = await OldJournal.make(app.folder, crypto, tables: 3);
      final before = {
        for (final row in old.read(old.file).rows['entries']!)
          row['id']: row['body_text'],
      };
      await app.vault.reload();
      await app.vault.unlockWithPassword(testPassword);
      await app.write('After the upgrade');
      await app.write('Not what it said', id: 'entry1');
      await app.delete('entry2');

      await goBack(app);
      final entries = app.database.select(app.database.entries);
      expect({
        for (final row in await entries.get()) row.id: row.bodyText,
      }, before);
      expect(await app.shown(), hasLength(50));
      // This version has changed the tables once more, and copied it before.
      expect(copiesIn(app.folder), hasLength(1));
    });

    test('it gets back what was synced since', () async {
      final shared = MemoryFolder();
      final mac = await InstalledApp.withJournal('Mac', shared);
      final phone = await InstalledApp.joined('Phone', shared);
      final changed = await mac.write('before');
      final gone = await mac.write('deleted later');
      await mac.write('the same');
      await mac.syncNow();
      await phone.syncNow();

      // As a version with other tables does before it changes them.
      final tables = mac.database.schemaVersion;
      await mac.vault.lock();
      final journal = File('${mac.folder.path}/journal.db');
      await JournalCopy(mac.folder, now: mac.now).make(journal, tables: tables);
      await mac.unlock();
      await mac.write('after', id: changed);
      await mac.write('new on the Mac');
      await mac.delete(gone);
      await mac.syncNow();
      await phone.syncNow();
      await phone.write('new on the phone');
      await phone.syncNow();

      await goBack(mac);
      await mac.synced();
      expect(await mac.shown(), [
        'Title: after',
        'Title: new on the Mac',
        'Title: new on the phone',
        'Title: the same',
      ]);
      // And they go on together from there.
      await mac.write('one more');
      await mac.syncNow();
      await phone.syncNow();
      expect(await phone.shown(), contains('Title: one more'));
      expect(await mac.everything(), await phone.everything());
    });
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
