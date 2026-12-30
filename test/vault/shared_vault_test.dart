import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/data/records.dart';
import 'package:privatium/sync/journal_sync.dart';
import 'package:privatium/sync/sealed_file.dart';
import 'package:privatium/sync/sync_engine.dart' show OtherJournal;
import 'package:privatium/vault/biometric_seal.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/recovery_code.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/fake_biometric_seal.dart';
import '../support/sync_device.dart';
import '../support/test_vault.dart';

/// The vaults of the devices of one journal.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late VaultCrypto crypto;
  setUpAll(() async => crypto = await VaultCrypto.load());

  Future<Directory> newFolder() async {
    final folder = await Directory.systemTemp.createTemp('privatium_shared_');
    addTearDown(() => folder.delete(recursive: true));
    return folder;
  }

  /// What starting the app does.
  Future<Vault> start(Directory folder, {FakeBiometricSeal? biometrics}) async {
    final vault = await Vault.open(
      folder: folder,
      crypto: crypto,
      biometrics: biometrics ?? FakeBiometricSeal(),
      settings: quickArgon2,
    );
    addTearDown(vault.lock);
    return vault;
  }

  Future<(Vault, RecoveryCode)> withJournal(
    Directory folder, {
    String password = testPassword,
    FakeBiometricSeal? biometrics,
  }) async {
    final vault = await start(folder, biometrics: biometrics);
    await vault.prepare(password);
    final code = vault.newJournal!.recoveryCode;
    await vault.create();
    return (vault, code);
  }

  Keyring sharedBy(Vault vault) =>
      Keyring.decode(utf8.decode(vault.sharedKeyring()));

  Future<void> write(Vault vault, String title, {String? tag, String? folder}) {
    final journal = Journal(vault.database);
    return vault.database.change(() async {
      await journal.saveEntry(
        'entry $title',
        EntryContent(
          kind: EntryKind.entry,
          day: const Day(2026, 12, 28),
          title: title,
          body: EntryBody.plain('About $title'),
          tagIds: [if (tag != null) await journal.tagNamed(tag)],
          folderId: folder == null
              ? null
              : await journal.createFolder(name: folder, color: 0x1e88e5),
        ),
      );
    });
  }

  /// All files in [folder], to compare or to put back.
  Map<String, List<int>> filesIn(Directory folder) => {
    for (final file in folder.listSync(recursive: true).whereType<File>())
      file.path.substring(folder.path.length + 1): file.readAsBytesSync(),
  };

  group('keyring.enc', () {
    test('of a vault from before gets a check, and stays as it was', () async {
      final folder = await newFolder();
      final (vault, _) = await withJournal(folder);
      final file = File('${folder.path}/keyring.enc');
      final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      json.remove('check');
      (json['password']! as Map).remove('revision');
      (json['recovery']! as Map).remove('revision');
      await vault.lock();
      file.writeAsStringSync(jsonEncode(json));
      await vault.reload();
      await vault.unlockWithPassword(testPassword);

      final before = file.readAsStringSync();
      final shared = vault.sharedKeyring();
      expect(jsonDecode(utf8.decode(shared)), containsPair('check', isNotNull));
      // The same every time, or each device would upload its own forever.
      expect(vault.sharedKeyring(), shared);
      expect(file.readAsStringSync(), before);
    });

    test('brings a new password to the other device', () async {
      final (a, _) = await withJournal(await newFolder());
      final b = await start(await newFolder());
      await b.joinWithPassword(sharedBy(a), testPassword);
      await a.changePassword(current: testPassword, next: 'the next password');
      await b.mergeKeyring(a.sharedKeyring());

      // B goes on as it is, and needs the new one from the next time.
      expect(b.status, VaultStatus.unlocked);
      expect(b.sharedKeyring(), a.sharedKeyring());
      await b.lock();
      await expectLater(
        b.unlockWithPassword(testPassword),
        throwsA(isA<WrongPassword>()),
      );
      await b.unlockWithPassword('the next password');
      expect(b.status, VaultStatus.unlocked);
    });

    test('does not bring back an old one', () async {
      final (a, _) = await withJournal(await newFolder());
      final old = a.sharedKeyring();
      await a.changePassword(current: testPassword, next: 'the next password');
      final changed = a.sharedKeyring();
      await a.mergeKeyring(old);
      expect(a.sharedKeyring(), changed);
    });

    test('is not taken from someone without the key', () async {
      final folder = await newFolder();
      final (a, _) = await withJournal(folder);
      final before = filesIn(folder);
      final json =
          jsonDecode(utf8.decode(a.sharedKeyring())) as Map<String, Object?>;
      (json['password']! as Map)['revision'] = 7;
      for (final wrong in [
        // Such as one with a password that nobody knows.
        jsonEncode(json),
        jsonEncode({...json}..remove('check')),
      ]) {
        await a.mergeKeyring(utf8.encode(wrong));
      }
      for (final damaged in [
        utf8.encode('not even JSON'),
        Uint8List(0),
        Uint8List.fromList([0xff, 0xfe]),
      ]) {
        await expectLater(
          a.mergeKeyring(damaged),
          throwsA(
            isA<KeyringUnreadable>().having((e) => e.isNewer, 'newer', false),
          ),
        );
      }
      expect(filesIn(folder), before);
    });

    test('of another journal, or a newer version, is left alone', () async {
      final folder = await newFolder();
      final (a, _) = await withJournal(folder);
      final (other, _) = await withJournal(await newFolder());
      final before = filesIn(folder);
      await expectLater(
        a.mergeKeyring(other.sharedKeyring()),
        throwsA(isA<OtherJournal>()),
      );
      await expectLater(
        a.mergeKeyring(utf8.encode('{"format": "privatium-keyring-v2"}')),
        throwsA(
          isA<KeyringUnreadable>().having((e) => e.isNewer, 'newer', true),
        ),
      );
      expect(filesIn(folder), before);
    });

    test('is not there while the journal is locked', () async {
      final (vault, _) = await withJournal(await newFolder());
      final sealer = vault.sealer;
      await vault.lock();
      expect(vault.sharedKeyring, throwsStateError);
      expect(() => vault.sealer, throwsStateError);
      await expectLater(vault.mergeKeyring(Uint8List(0)), throwsStateError);
      // Whoever still holds it can't crash the app with a key that is gone.
      expect(
        () => sealer.openEncoded('name', SealedType.ops, Uint8List(100)),
        throwsStateError,
      );
    });
  });

  group('a device without a journal joins', () {
    test('with the password', () async {
      final (a, _) = await withJournal(await newFolder());
      final folder = await newFolder();
      final b = await start(folder);
      await b.joinWithPassword(sharedBy(a), testPassword);
      expect(b.status, VaultStatus.unlocked);
      expect(b.unlockedWith, UnlockedWith.password);
      expect(b.sharedKeyring(), a.sharedKeyring());
      expect(
        await b.database.readMeta('data_key_id'),
        await a.database.readMeta('data_key_id'),
      );
      expect(
        await b.database.readMeta('device_id'),
        isNot(await a.database.readMeta('device_id')),
      );
      expect(await b.database.select(b.database.outbox).get(), isEmpty);

      await b.lock();
      final again = await start(folder);
      await again.unlockWithPassword(testPassword);
      expect(again.status, VaultStatus.unlocked);
    });

    test('with the recovery code', () async {
      final (a, code) = await withJournal(await newFolder());
      final b = await start(await newFolder());
      await b.joinWithRecoveryCode(sharedBy(a), code);
      expect(b.unlockedWith, UnlockedWith.recoveryCode);
      // So this device can choose a password for all of them.
      await b.replaceForgottenPassword('the next password');
      await a.mergeKeyring(b.sharedKeyring());
      await a.lock();
      await a.unlockWithPassword('the next password');
      expect(a.status, VaultStatus.unlocked);
    });

    test('only with the right one, and leaves nothing otherwise', () async {
      final (a, _) = await withJournal(await newFolder());
      final (_, otherCode) = await withJournal(await newFolder());
      final folder = await newFolder();
      final b = await start(folder);
      await expectLater(
        b.joinWithPassword(sharedBy(a), 'a guess'),
        throwsA(isA<WrongPassword>()),
      );
      await expectLater(
        b.joinWithRecoveryCode(sharedBy(a), otherCode),
        throwsA(isA<WrongRecoveryCode>()),
      );
      final json =
          jsonDecode(utf8.decode(a.sharedKeyring())) as Map<String, Object?>;
      (json['recovery']! as Map)['revision'] = 7;
      await expectLater(
        b.joinWithPassword(Keyring.decode(jsonEncode(json)), testPassword),
        throwsA(isA<KeyringUnreadable>()),
      );
      expect(folder.listSync(), isEmpty);
      expect(b.status, VaultStatus.empty);
    });
  });

  group('a device with a journal of its own joins', () {
    const otherPassword = 'the password of the other one';

    test('and keeps all that is in it', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final folder = await newFolder();
      final (b, code) = await withJournal(folder);
      await write(b, 'Lake', tag: 'Water', folder: 'Trips');
      await write(b, 'Sea', tag: 'Water');
      await write(b, 'Pond');
      await Journal(b.database).deleteEntry('entry Pond');
      await b.setAutoLockAfter(const Duration(minutes: 1));
      // The others know none of the versions that these were made from.
      final before = [
        for (final record in await everythingIn(b.database))
          record.replaceFirst(
            RegExp(r'"made_from":\[[^\]]+\]'),
            '"made_from":[]',
          ),
      ];
      final device = await b.database.readMeta('device_id');
      final seen = <VaultStatus>[];
      b.addListener(() => seen.add(b.status));

      await b.joinWithPassword(
        sharedBy(a),
        otherPassword,
        ownPassword: testPassword,
      );
      expect(seen.first, VaultStatus.joining);
      expect(b.status, VaultStatus.unlocked);
      expect(b.unlockedWith, UnlockedWith.password);
      expect(await everythingIn(b.database), before);
      expect(b.autoLockAfter, const Duration(minutes: 1));
      expect(await b.database.readMeta('device_id'), isNot(device));
      expect(
        await b.database.readMeta('data_key_id'),
        await a.database.readMeta('data_key_id'),
      );
      // The others have none of it, so all of it has to be sent.
      final waiting = await b.database.select(b.database.outbox).get();
      final types = [for (final row in waiting) row.recordType];
      expect(types.where((type) => type == RecordType.entry), hasLength(3));
      expect(types.where((type) => type == RecordType.tag), hasLength(1));
      expect(types.where((type) => type == RecordType.folder), hasLength(1));
      expect(folder.listSync(), hasLength(2));

      await b.lock();
      final again = await start(folder);
      await expectLater(
        again.unlockWithPassword(testPassword),
        throwsA(isA<WrongPassword>()),
      );
      expect(
        () => again.unlockWithRecoveryCode(code),
        throwsA(isA<WrongRecoveryCode>()),
      );
      await again.unlockWithPassword(otherPassword);
      expect(await everythingIn(again.database), before);
    });

    test('as if it had never synced before', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final (b, _) = await withJournal(await newFolder());
      await write(b, 'Lake');
      final sync = JournalSync(b.database);
      await sync.sealNext(b.sealer, last: 1000);
      await sync.haveUploaded(1);
      await write(b, 'Sea');
      await sync.sealNext(b.sealer, last: 1000);
      await sync.rememberSnapshot('a snapshot', {'device': 1});
      await write(b, 'Sea', tag: 'Water');

      await b.joinWithPassword(
        sharedBy(a),
        otherPassword,
        ownPassword: testPassword,
      );
      final again = JournalSync(b.database);
      expect(await again.cursors(), isEmpty);
      expect(await again.uploads(), isEmpty);
      expect(await again.devices(), isEmpty);
      expect(await again.snapshots(), isEmpty);
      expect(await again.countWaiting(1 << 32), 3);
      final entries = await b.database.select(b.database.entries).get();
      expect([for (final row in entries) row.madeFrom], everyElement(isEmpty));
    });

    test('and turns biometric unlock off, which had the old key', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final folder = await newFolder();
      final (b, _) = await withJournal(folder);
      await b.turnOnBiometrics(password: testPassword);
      await b.joinWithPassword(
        sharedBy(a),
        otherPassword,
        ownPassword: testPassword,
      );
      expect(b.biometricsOn, isFalse);
      expect(File('${folder.path}/biometric.key').existsSync(), isFalse);
      expect(await b.shouldOfferBiometrics(), isTrue);
    });

    test('and nothing of the old key opens the new file', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final folder = await newFolder();
      final (b, _) = await withJournal(folder);
      await write(b, 'Lake');
      await b.lock();
      final old = File('${folder.path}/keyring.enc').readAsBytesSync();
      await b.unlockWithPassword(testPassword);
      await b.joinWithPassword(
        sharedBy(a),
        otherPassword,
        ownPassword: testPassword,
      );
      await b.lock();
      File('${folder.path}/keyring.enc').writeAsBytesSync(old);
      final again = await start(folder);
      await expectLater(
        again.unlockWithPassword(testPassword),
        throwsA(isA<JournalUnreadable>()),
      );
    });

    test('only with the right password, and is as before otherwise', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final (b, _) = await withJournal(await newFolder());
      await write(b, 'Lake');
      final database = b.database;
      await expectLater(
        b.joinWithPassword(
          sharedBy(a),
          testPassword,
          ownPassword: testPassword,
        ),
        throwsA(isA<WrongPassword>()),
      );
      expect(b.database, same(database));
      expect(await shownIn(b.database), ['Lake: About Lake']);
    });

    test('only with its own password too', () async {
      final (a, code) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final (b, _) = await withJournal(await newFolder());
      await write(b, 'Lake');
      final before = b.sharedKeyring();
      for (final guess in [null, '', otherPassword]) {
        await expectLater(
          b.joinWithPassword(sharedBy(a), otherPassword, ownPassword: guess),
          throwsA(isA<WrongOwnPassword>()),
        );
        await expectLater(
          b.joinWithRecoveryCode(sharedBy(a), code, ownPassword: guess),
          throwsA(isA<WrongOwnPassword>()),
        );
      }
      expect(b.status, VaultStatus.unlocked);
      expect(b.sharedKeyring(), before);
      expect(await shownIn(b.database), ['Lake: About Lake']);
      await b.joinWithRecoveryCode(
        sharedBy(a),
        code,
        ownPassword: testPassword,
      );
      expect(b.unlockedWith, UnlockedWith.recoveryCode);
      expect(await shownIn(b.database), ['Lake: About Lake']);
    });

    test('but not if it locks while the passwords are looked at', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final (b, _) = await withJournal(await newFolder());
      await write(b, 'Lake');
      final joining = b.joinWithPassword(
        sharedBy(a),
        otherPassword,
        ownPassword: testPassword,
      );
      final failed = expectLater(joining, throwsStateError);
      await b.lock();
      await failed;
      expect(b.status, VaultStatus.locked);
      await b.unlockWithPassword(testPassword);
      expect(await shownIn(b.database), ['Lake: About Lake']);
    });

    test('or goes on as before when it fails', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final folder = await newFolder();
      final biometrics = FakeBiometricSeal();
      final (b, _) = await withJournal(folder, biometrics: biometrics);
      await b.turnOnBiometrics(password: testPassword);
      await write(b, 'Lake');
      final before = await everythingIn(b.database);
      final keyring = b.sharedKeyring();

      // Something is in the way of the copy, as if the disk were full.
      final obstacle = File('${folder.path}/joining')..createSync();
      await expectLater(
        b.joinWithPassword(
          sharedBy(a),
          otherPassword,
          ownPassword: testPassword,
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(b.status, VaultStatus.unlocked);
      expect(b.unlockedWith, UnlockedWith.setup);
      expect(b.biometricsOn, isTrue);
      expect(b.sharedKeyring(), keyring);
      expect(await everythingIn(b.database), before);
      await write(b, 'Sea');

      obstacle.deleteSync();
      await b.joinWithPassword(
        sharedBy(a),
        otherPassword,
        ownPassword: testPassword,
      );
      expect(await shownIn(b.database), hasLength(2));
    });

    test('also when what it had begun can not be taken away', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final folder = await newFolder();
      final (b, _) = await withJournal(folder);
      await b.database.writeMeta('test', 'still there');
      final joining = Directory('${folder.path}/joining')..createSync();
      File('${joining.path}/journal.db').createSync();
      Future<void> allow(String rights) =>
          Process.run('chmod', [rights, joining.path]);
      await allow('500');
      addTearDown(() => allow('700'));
      await expectLater(
        b.joinWithPassword(
          sharedBy(a),
          otherPassword,
          ownPassword: testPassword,
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(b.status, VaultStatus.unlocked);
      expect(await b.database.readMeta('test'), 'still there');
      await allow('700');
      await b.joinWithPassword(
        sharedBy(a),
        otherPassword,
        ownPassword: testPassword,
      );
      expect(await b.database.readMeta('test'), 'still there');
      expect(joining.existsSync(), isFalse);
    });

    test('and is locked if the app locks in the meantime', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final (b, _) = await withJournal(await newFolder());
      await write(b, 'Lake');
      final joining = b.joinWithPassword(
        sharedBy(a),
        otherPassword,
        ownPassword: testPassword,
      );
      while (b.status != VaultStatus.joining) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(b.holdsKey, isTrue);
      await b.lock();
      expect(b.status, VaultStatus.locked);
      await joining;
      expect(b.holdsKey, isFalse);
      await b.unlockWithPassword(otherPassword);
      expect(await shownIn(b.database), ['Lake: About Lake']);
    });

    test('and gets there, wherever the app is stopped', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final folder = await newFolder();
      final (b, _) = await withJournal(folder);
      await write(b, 'Lake');
      final contents = await everythingIn(b.database);
      await b.lock();
      final old = filesIn(folder);
      await b.unlockWithPassword(testPassword);
      await b.joinWithPassword(
        sharedBy(a),
        otherPassword,
        ownPassword: testPassword,
      );
      await b.lock();
      final next = filesIn(folder);

      Future<void> restartWith(
        Map<String, List<int>> files, {
        required String opensWith,
      }) async {
        final folder = await newFolder();
        for (final MapEntry(key: name, value: bytes) in files.entries) {
          final file = File('${folder.path}/$name');
          file.parent.createSync(recursive: true);
          file.writeAsBytesSync(bytes);
        }
        final vault = await start(folder);
        expect(vault.status, VaultStatus.locked);
        await vault.unlockWithPassword(opensWith);
        expect(await everythingIn(vault.database), contents);
        await vault.lock();
        expect(
          filesIn(folder).keys,
          unorderedEquals(['journal.db', 'keyring.enc']),
        );
        expect(folder.listSync(), hasLength(2));
      }

      Map<String, List<int>> inside(String name, List<String> files) => {
        for (final file in files) '$name/$file': next[file]!,
      };
      const journal = 'journal.db';
      const keyring = 'keyring.enc';
      // One from before an upgrade, which opens with the old key. It isn't old
      // enough to go for that reason.
      const copy = {
        'journal.v3.2999-12-31.db': [1, 2, 3],
      };

      // While the new files were being made.
      await restartWith({
        ...old,
        ...inside('joining', [journal]),
      }, opensWith: testPassword);
      await restartWith({
        ...old,
        ...inside('joining', [journal, keyring]),
        'joining/journal.db-journal': [1, 2, 3],
      }, opensWith: testPassword);

      // Once they count, before any of them was in its place.
      await restartWith({
        ...old,
        ...copy,
        'journal.db-journal': [1, 2, 3],
        ...inside('joined', [journal, keyring]),
      }, opensWith: otherPassword);
      // After one of them was, whichever that was.
      await restartWith({
        ...old,
        ...copy,
        journal: next[journal]!,
        ...inside('joined', [keyring]),
      }, opensWith: otherPassword);
      await restartWith({
        ...old,
        ...copy,
        keyring: next[keyring]!,
        ...inside('joined', [journal]),
      }, opensWith: otherPassword);
    });

    test('when it was stopped before the old fingerprint key went', () async {
      final (a, _) = await withJournal(
        await newFolder(),
        password: otherPassword,
      );
      final folder = await newFolder();
      final biometrics = FakeBiometricSeal();
      final (b, _) = await withJournal(folder, biometrics: biometrics);
      await b.turnOnBiometrics(password: testPassword);
      final sealed = File('${folder.path}/biometric.key').readAsBytesSync();
      await b.joinWithPassword(
        sharedBy(a),
        otherPassword,
        ownPassword: testPassword,
      );
      await b.lock();
      // The key in the secure store would be there still, too.
      await biometrics.seal(Uint8List(48));
      File('${folder.path}/biometric.key').writeAsBytesSync(sealed);

      final again = await start(folder, biometrics: biometrics);
      expect(again.biometricsOn, isTrue);
      await expectLater(
        again.unlockWithBiometrics(),
        throwsA(isA<BiometricException>()),
      );
      expect(again.biometricsOn, isFalse);
      await again.unlockWithPassword(otherPassword);
    });
  });
}
