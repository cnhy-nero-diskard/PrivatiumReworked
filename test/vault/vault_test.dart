import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_filter.dart';
import 'package:privatium/data/ids.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/vault/biometric_seal.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/recovery_code.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/vault/vault_crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/fake_biometric_seal.dart';
import '../support/hex.dart';
import '../support/test_vault.dart';

void main() {
  late VaultCrypto crypto;
  late Directory folder;
  late FakeBiometricSeal biometrics;

  setUpAll(() async => crypto = await VaultCrypto.load());
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('privatium_vault_');
    biometrics = FakeBiometricSeal();
  });
  tearDown(() => folder.delete(recursive: true));

  File file(String name) => File('${folder.path}/$name');

  /// What starting the app does.
  Future<Vault> start() async {
    final vault = await Vault.open(
      folder: folder,
      crypto: crypto,
      biometrics: biometrics,
      settings: quickArgon2,
    );
    addTearDown(vault.lock);
    return vault;
  }

  /// Goes through setup, and returns the vault with its recovery code.
  Future<(Vault, RecoveryCode)> setUpJournal() async {
    final vault = await start();
    await vault.prepare(testPassword);
    final code = vault.newJournal!.recoveryCode;
    await vault.create();
    return (vault, code);
  }

  group('first run', () {
    test('starts empty', () async {
      final vault = await start();

      expect(vault.status, VaultStatus.empty);
      expect(() => vault.database, throwsStateError);
    });

    test('writes nothing until the recovery code is confirmed', () async {
      final vault = await start();
      await vault.prepare(testPassword);

      expect(folder.listSync(), isEmpty);
      expect(vault.status, VaultStatus.empty);
      expect((await start()).status, VaultStatus.empty);
    });

    test('drops the new keys when it is locked halfway', () async {
      final vault = await start();
      await vault.prepare(testPassword);
      expect(vault.holdsKey, isTrue);

      await vault.lock();
      expect(vault.newJournal, isNull);
      expect(vault.holdsKey, isFalse);
      expect(vault.setupTimedOut, isTrue);
      await expectLater(vault.create(), throwsStateError);
      expect(folder.listSync(), isEmpty);

      await vault.prepare(testPassword);
      expect(vault.setupTimedOut, isFalse);
      await vault.create();
      expect(vault.status, VaultStatus.unlocked);
    });

    test('is finished before a lock that comes in the middle', () async {
      final vault = await start();
      await vault.prepare(testPassword);
      final creating = vault.create();
      await vault.lock();
      await creating;

      expect(vault.status, VaultStatus.locked);
      expect(vault.setupTimedOut, isFalse);
      await vault.unlockWithPassword(testPassword);
      expect(vault.status, VaultStatus.unlocked);
    });

    test('writes keyring.enc and opens a new journal', () async {
      final (vault, _) = await setUpJournal();

      expect(vault.status, VaultStatus.unlocked);
      expect(vault.unlockedWith, UnlockedWith.setup);
      expect(file('keyring.enc').existsSync(), isTrue);
      expect(file('journal.db').existsSync(), isTrue);

      final keyring = Keyring.decode(file('keyring.enc').readAsStringSync());
      expect(
        await vault.database.readMeta('data_key_id'),
        toHex(keyring.keyId),
      );
    });

    test('never writes the data key where it can be read', () async {
      final (vault, _) = await setUpJournal();
      await vault.turnOnBiometrics(password: testPassword);
      final keyring = Keyring.decode(file('keyring.enc').readAsStringSync());
      final dataKey = (await keyring.openWithPassword(
        crypto,
        testPassword,
      )).extractBytes();

      for (final written in folder.listSync().whereType<File>()) {
        final contents = latin1.decode(written.readAsBytesSync());
        for (final form in [
          latin1.decode(dataKey),
          toHex(dataKey),
          base64Encode(dataKey),
        ]) {
          expect(contents, isNot(contains(form)), reason: written.path);
        }
      }
    });

    test('never replaces a journal that is already there', () async {
      final (vault, _) = await setUpJournal();
      final before = file('keyring.enc').readAsStringSync();

      await vault.prepare('another password');
      await expectLater(vault.create(), throwsStateError);
      await vault.lock();
      await vault.prepare('another password');
      await expectLater(vault.create(), throwsStateError);

      expect(file('keyring.enc').readAsStringSync(), before);
    });

    test('never replaces one that was put there during setup', () async {
      final vault = await start();
      await vault.prepare(testPassword);
      for (final name in ['keyring.enc', 'journal.db']) {
        file(name).writeAsStringSync('from a backup');
        await expectLater(vault.create(), throwsStateError);
        expect(file(name).readAsStringSync(), 'from a backup');
        file(name).deleteSync();
      }
    });

    test('can be tried again when it fails', () async {
      final vault = await start();
      await vault.prepare(testPassword);
      final inTheWay = Directory(file('journal.db').path)..createSync();

      await expectLater(vault.create(), throwsA(isA<JournalUnavailable>()));
      expect(vault.status, VaultStatus.empty);
      expect(file('keyring.enc').existsSync(), isFalse);

      inTheWay.deleteSync();
      await vault.create();
      expect(vault.status, VaultStatus.unlocked);
    });
  });

  group('a journal whose key file is unusable', () {
    test('is damaged, not new, when keyring.enc is missing', () async {
      final (vault, _) = await setUpJournal();
      await vault.lock();
      file('keyring.enc').deleteSync();

      final next = await start();
      expect(next.status, VaultStatus.damaged);
      await next.prepare(testPassword);
      await expectLater(next.create(), throwsStateError);
    });

    test('is damaged when keyring.enc is broken, until it is back', () async {
      final (vault, _) = await setUpJournal();
      await vault.lock();
      final good = file('keyring.enc').readAsStringSync();
      file('keyring.enc').writeAsStringSync(good.substring(9));

      final next = await start();
      expect(next.status, VaultStatus.damaged);

      file('keyring.enc').writeAsStringSync(good);
      await next.reload();
      expect(next.status, VaultStatus.locked);
      await next.unlockWithPassword(testPassword);
      expect(next.status, VaultStatus.unlocked);
    });

    test('says so when the journal itself is damaged, on any page', () async {
      final (vault, _) = await setUpJournal();
      // The last page of the shorter one has all of its plain text.
      final entries = {
        for (final text in ['Green ' * 5000, 'Black ' * 400])
          newRecordId(): EntryContent(
            kind: EntryKind.entry,
            day: const Day(2026, 12, 26),
            title: 'Tea',
            body: EntryBody(delta: '["$text"]', text: text),
          ),
      };
      for (final MapEntry(key: id, value: content) in entries.entries) {
        await Journal(vault.database).saveEntry(id, content);
      }
      await vault.lock();
      final good = file('journal.db').readAsBytesSync();

      var found = 0;
      for (var at = 50; at < good.length; at += 4096) {
        file('journal.db').writeAsBytesSync([...good]..[at] ^= 1);
        final next = await start();
        // What can still be read has to be exactly what was written.
        Future<void> read(Future<void> Function() look) async {
          try {
            await look();
          } on JournalUnreadable {
            found++;
          }
        }

        await read(() => next.unlockWithPassword(testPassword));
        if (next.status == VaultStatus.unlocked) {
          final journal = Journal(next.database);
          for (final MapEntry(key: id, value: content) in entries.entries) {
            await read(
              () async =>
                  expect((await journal.readEntry(id))?.content, content),
            );
          }
          Future<List<String>> excerpts(EntryFilter filter) async => [
            for (final entry
                in await journal.watchEntries(filter, limit: 9).first)
              entry.excerpt,
          ];
          await read(
            () async => expect(
              await excerpts(const EntryFilter()),
              unorderedEquals([
                for (final content in entries.values)
                  content.body.text.substring(0, 200),
              ]),
            ),
          );
          for (final word in ['Green', 'Black']) {
            await read(
              () async => expect(await excerpts(EntryFilter(words: word)), [
                '${List.filled(24, '\x02$word\x03').join(' ')}…',
              ]),
            );
          }
        }
        await next.lock();
      }
      // At least each page that the long text is on, which is there twice.
      expect(found, greaterThan(2 * 5000 * 'Green '.length ~/ 4096));

      file('journal.db').writeAsBytesSync(good);
      await vault.unlockWithPassword(testPassword);
      for (final MapEntry(key: id, value: content) in entries.entries) {
        expect((await Journal(vault.database).readEntry(id))?.content, content);
      }
    });
  });

  group('a journal whose file is gone', () {
    /// A locked journal with something in it.
    Future<Vault> withNote() async {
      final (vault, _) = await setUpJournal();
      await vault.database.writeMeta('note', 'still here');
      await vault.lock();
      return vault;
    }

    /// Takes the file away, or leaves an empty one.
    void lose({required bool isEmpty}) {
      file('journal.db').renameSync(file('moved').path);
      if (isEmpty) file('journal.db').createSync();
    }

    for (final isEmpty in [false, true]) {
      final how = isEmpty ? 'or has nothing in it' : 'or was moved';

      test('is missing, not empty, until it is back, $how', () async {
        await withNote();
        lose(isEmpty: isEmpty);
        final vault = await start();
        expect(vault.status, VaultStatus.missing);
        await vault.reload();
        expect(vault.status, VaultStatus.missing);
        // However someone gets here, nothing is made in its place.
        await vault.unlockWithPassword(testPassword);
        expect(vault.status, VaultStatus.missing);
        expect(file('journal.db').existsSync(), isEmpty);
        if (isEmpty) expect(file('journal.db').lengthSync(), 0);

        file('moved').renameSync(file('journal.db').path);
        await vault.reload();
        expect(vault.status, VaultStatus.locked);
        await vault.unlockWithPassword(testPassword);
        expect(await vault.database.readMeta('note'), 'still here');
      });

      test('is noticed while the app is open, $how', () async {
        final vault = await withNote();
        lose(isEmpty: isEmpty);
        await expectLater(
          vault.unlockWithPassword(testPassword),
          throwsA(isA<JournalMissing>()),
        );
        expect(vault.status, VaultStatus.missing);
        expect(file('journal.db').existsSync(), isEmpty);
      });

      test('can be given up, $how', () async {
        await withNote();
        lose(isEmpty: isEmpty);
        final vault = await start();
        await vault.startEmpty();
        expect(vault.status, VaultStatus.locked);
        // Also after a restart in between.
        final next = await start();
        expect(next.status, VaultStatus.locked);
        await next.unlockWithPassword(testPassword);
        expect(next.status, VaultStatus.unlocked);
        expect(await next.database.readMeta('note'), isNull);
        await next.lock();

        // The next time counts again.
        file('journal.db').deleteSync();
        expect((await start()).status, VaultStatus.missing);
      });
    }

    test('was never there if setup was stopped before it was', () async {
      final (vault, _) = await setUpJournal();
      await vault.lock();
      // As it is between keyring.enc and the first page of the journal.
      for (final isEmpty in [false, true]) {
        file('journal.db').deleteSync();
        if (isEmpty) file('journal.db').createSync();
        file('starting').createSync();
        final next = await start();
        expect(next.status, VaultStatus.locked);
        await next.unlockWithPassword(testPassword);
        expect(next.status, VaultStatus.unlocked);
        expect(file('starting').existsSync(), isFalse);
        await next.lock();
      }
    });
  });

  group('unlocking', () {
    test('takes the password, and keeps what was written', () async {
      final (first, _) = await setUpJournal();
      await first.database.writeMeta('note', 'still here');
      await first.lock();

      final vault = await start();
      expect(vault.status, VaultStatus.locked);
      await vault.unlockWithPassword(testPassword);

      expect(vault.status, VaultStatus.unlocked);
      expect(vault.unlockedWith, UnlockedWith.password);
      expect(await vault.database.readMeta('note'), 'still here');
    });

    test('takes the recovery code', () async {
      final (first, code) = await setUpJournal();
      await first.lock();

      final vault = await start();
      await vault.unlockWithRecoveryCode(
        RecoveryCode.parse(code.words.join(' ')),
      );

      expect(vault.status, VaultStatus.unlocked);
      expect(vault.unlockedWith, UnlockedWith.recoveryCode);
    });

    test('refuses the wrong password and the wrong code', () async {
      final (vault, _) = await setUpJournal();
      await vault.lock();

      await expectLater(
        vault.unlockWithPassword('not the password'),
        throwsA(isA<WrongSecret>()),
      );
      await expectLater(
        vault.unlockWithRecoveryCode(RecoveryCode(crypto.randomBytes(32))),
        throwsA(isA<WrongSecret>()),
      );
      expect(vault.status, VaultStatus.locked);
    });

    test('gives SQLCipher the key that the plan derives', () async {
      // The keyring from keyring_test.dart, made by other tools. Python's hmac
      // module worked out the database key that belongs to its data key.
      file('keyring.enc').writeAsStringSync('''
{"format": "privatium-keyring-v1", "key_id": "EBESExQVFhcYGRobHB0eHw==",
"password": {"kdf": "argon2id", "memory_kib": 65536, "iterations": 3,
"parallelism": 1, "salt": "oKGio6SlpqeoqaqrrK2urw==",
"nonce": "AAECAwQFBgcICQoLDA0ODxAREhMUFRYX",
"wrapped_key": "B5zqUYXYdEtiqYLCeOV68NzN/HzcUFACLK6Wt+P9psao33L3QASCQdJGCcaTGfPR"},
"recovery": {"kdf": "hkdf-sha256", "nonce": "gIGCg4SFhoeIiYqLjI2Oj5CRkpOUlZaX",
"wrapped_key": "rEgYe9+17E9fmNQJn7hNfz70L8Zl9lkfxPXqML55I2e40B/EHJU796kBdY3jKHkR"}}
''');
      final vault = await start();
      await vault.startEmpty();
      await vault.unlockWithPassword('correct horse battery staple ñ');
      await vault.lock();

      final database = sqlite3.open(file('journal.db').path)
        ..execute(
          'PRAGMA key = "x\'0342f3436e6ef7c60d1a66150e79adba'
          '3c6d6f7b07878e57dae3908eef4dd3f6\'"',
        );
      addTearDown(database.close);
      expect(
        database.select('SELECT value FROM meta WHERE key = ?', [
          'data_key_id',
        ]).single['value'],
        '101112131415161718191a1b1c1d1e1f',
      );
    });

    test('copes with two ways in at once', () async {
      final (vault, code) = await setUpJournal();
      await vault.turnOnBiometrics(password: testPassword);
      await vault.lock();

      await Future.wait([
        vault.unlockWithPassword(testPassword),
        vault.unlockWithBiometrics(),
        vault.unlockWithRecoveryCode(code),
      ]);

      expect(vault.status, VaultStatus.unlocked);
      expect(await vault.database.readMeta('data_key_id'), isNotNull);
    });
  });

  group('locking', () {
    test('drops the journal at once and closes the file', () async {
      final (vault, _) = await setUpJournal();
      final database = vault.database;
      final seen = <VaultStatus>[];
      vault.addListener(() => seen.add(vault.status));

      final closed = vault.lock(byHand: true);
      expect(seen, [VaultStatus.locked], reason: 'before the file is closed');
      expect(() => vault.database, throwsStateError);
      expect(vault.unlockedWith, isNull);
      expect(vault.lockedByHand, isTrue);

      await closed;
      await expectLater(database.readMeta('data_key_id'), throwsA(anything));
    });

    test('can be followed by an unlock right away', () async {
      final (vault, _) = await setUpJournal();

      for (var i = 0; i < 3; i++) {
        final closing = vault.lock();
        await vault.unlockWithPassword(testPassword);
        await closing;
        expect(vault.status, VaultStatus.unlocked);
        expect(await vault.database.readMeta('data_key_id'), isNotNull);
      }
    });
  });

  group('changing the password', () {
    test('needs the current one', () async {
      final (vault, _) = await setUpJournal();

      await expectLater(
        vault.changePassword(current: 'a guess', next: 'the next password'),
        throwsA(isA<WrongSecret>()),
      );
      await vault.lock();
      await vault.unlockWithPassword(testPassword);
    });

    test('works from the next start on, and keeps the code', () async {
      final (first, code) = await setUpJournal();
      await first.changePassword(
        current: testPassword,
        next: 'the next password',
      );
      await first.lock();

      final vault = await start();
      await expectLater(
        vault.unlockWithPassword(testPassword),
        throwsA(isA<WrongSecret>()),
      );
      await vault.unlockWithPassword('the next password');
      await vault.lock();
      await vault.unlockWithRecoveryCode(code);
      expect(vault.status, VaultStatus.unlocked);
    });

    test('works without the old one only after the recovery code', () async {
      final (vault, code) = await setUpJournal();
      await expectLater(
        vault.replaceForgottenPassword('the next password'),
        throwsStateError,
      );
      await vault.lock();

      await vault.unlockWithRecoveryCode(code);
      await vault.replaceForgottenPassword('the next password');
      await expectLater(
        vault.replaceForgottenPassword('and another one'),
        throwsStateError,
      );
      await vault.lock();
      await vault.unlockWithPassword('the next password');
      expect(vault.status, VaultStatus.unlocked);
    });
  });

  test('a new recovery code takes over once it is confirmed', () async {
    final (vault, old) = await setUpJournal();
    await expectLater(
      vault.newRecoveryCode(password: 'a guess'),
      throwsA(isA<WrongSecret>()),
    );

    final next = await vault.newRecoveryCode(password: testPassword);
    await vault.lock();
    await vault.unlockWithRecoveryCode(old);

    await vault.useRecoveryCode(next);
    await vault.lock();
    await expectLater(
      vault.unlockWithRecoveryCode(old),
      throwsA(isA<WrongSecret>()),
    );
    await vault.unlockWithRecoveryCode(next);
    expect(vault.status, VaultStatus.unlocked);
  });

  group('biometric unlock', () {
    test('is off until it is turned on, and then survives a restart', () async {
      final (first, _) = await setUpJournal();
      expect(first.biometricsOn, isFalse);
      await first.turnOnBiometrics(password: testPassword);
      await first.lock();

      final vault = await start();
      expect(vault.biometricsOn, isTrue);
      await vault.unlockWithBiometrics();
      expect(vault.status, VaultStatus.unlocked);
      expect(vault.unlockedWith, UnlockedWith.biometrics);
    });

    test('asks again every single time', () async {
      final (vault, _) = await setUpJournal();
      await vault.turnOnBiometrics(password: testPassword);

      for (var time = 1; time <= 3; time++) {
        await vault.lock();
        await vault.unlockWithBiometrics();
        expect(biometrics.prompts, time);
      }
    });

    test('stays on after a cancelled prompt', () async {
      final (vault, _) = await setUpJournal();
      await vault.turnOnBiometrics(password: testPassword);
      await vault.lock();

      for (final problem in [
        BiometricProblem.cancelled,
        BiometricProblem.lockedOut,
        BiometricProblem.unavailable,
      ]) {
        biometrics.problem = problem;
        await expectLater(
          vault.unlockWithBiometrics(),
          throwsA(isA<BiometricException>()),
        );
        expect(vault.status, VaultStatus.locked);
        expect(vault.biometricsOn, isTrue);
      }
    });

    test('turns itself off when the fingerprints have changed', () async {
      final (vault, _) = await setUpJournal();
      await vault.turnOnBiometrics(password: testPassword);
      await vault.lock();
      biometrics.problem = BiometricProblem.invalidated;

      await expectLater(
        vault.unlockWithBiometrics(),
        throwsA(isA<BiometricException>()),
      );
      expect(vault.biometricsOn, isFalse);
      expect(file('biometric.key').existsSync(), isFalse);

      await vault.unlockWithPassword(testPassword);
      expect(vault.status, VaultStatus.unlocked);
    });

    test('turns itself off when its file has gone', () async {
      final (vault, _) = await setUpJournal();
      await vault.turnOnBiometrics(password: testPassword);
      await vault.lock();
      file('biometric.key').deleteSync();

      await expectLater(
        vault.unlockWithBiometrics(),
        throwsA(isA<BiometricException>()),
      );
      expect(vault.biometricsOn, isFalse);
    });

    test('refuses a key that belongs to another journal', () async {
      final (vault, _) = await setUpJournal();
      await vault.turnOnBiometrics(password: testPassword);
      await vault.lock();
      final json = jsonDecode(
        file('keyring.enc').readAsStringSync(),
      ) as Map<String, Object?>;
      json['key_id'] = base64Encode(List.filled(16, 7));
      file('keyring.enc').writeAsStringSync(jsonEncode(json));

      final next = await start();
      await expectLater(
        next.unlockWithBiometrics(),
        throwsA(isA<BiometricException>()),
      );
      expect(next.biometricsOn, isFalse);
    });

    test('can be turned off', () async {
      final (vault, _) = await setUpJournal();
      await vault.turnOnBiometrics(password: testPassword);
      final sealed = file('biometric.key').readAsBytesSync();
      await vault.turnOffBiometrics();

      expect(vault.biometricsOn, isFalse);
      expect(file('biometric.key').existsSync(), isFalse);
      await expectLater(
        biometrics.open(sealed),
        throwsA(isA<BiometricException>()),
        reason: 'a copy of the old file must not open either',
      );
    });

    test('needs the password to be turned on', () async {
      final (vault, _) = await setUpJournal();

      await expectLater(
        vault.turnOnBiometrics(password: 'a guess'),
        throwsA(isA<WrongPassword>()),
      );
      expect(vault.biometricsOn, isFalse);
      expect(folder.listSync(), hasLength(2));
    });

    test('stays off when turning it on is cancelled', () async {
      final (vault, _) = await setUpJournal();
      biometrics.problem = BiometricProblem.cancelled;

      await expectLater(
        vault.turnOnBiometrics(password: testPassword),
        throwsA(isA<BiometricException>()),
      );
      expect(vault.biometricsOn, isFalse);
      expect(file('biometric.key').existsSync(), isFalse);
    });
  });

  test('the auto-lock time starts at 5 minutes and is remembered', () async {
    final (first, _) = await setUpJournal();
    expect(first.autoLockAfter, const Duration(minutes: 5));
    await first.setAutoLockAfter(const Duration(minutes: 1));
    await first.lock();

    final vault = await start();
    await vault.unlockWithPassword(testPassword);
    expect(vault.autoLockAfter, const Duration(minutes: 1));
  });

  test('an auto-lock time that is not written does not count', () async {
    final (vault, _) = await setUpJournal();
    await vault.setAutoLockAfter(const Duration(minutes: 1));
    for (final change in ['INSERT', 'UPDATE']) {
      await vault.database.customStatement(
        'CREATE TRIGGER full_$change BEFORE $change ON meta '
        "BEGIN SELECT RAISE(ABORT, 'full'); END",
      );
    }
    await expectLater(
      vault.setAutoLockAfter(const Duration(minutes: 15)),
      throwsA(isA<JournalUnavailable>()),
    );
    expect(vault.autoLockAfter, const Duration(minutes: 1));
    await vault.lock();
    await vault.unlockWithPassword(testPassword);
    expect(vault.autoLockAfter, const Duration(minutes: 1));
  });

  test('of auto-lock times in a row the last one counts', () async {
    final (vault, _) = await setUpJournal();
    final shown = <int>[];
    vault.addListener(() => shown.add(vault.autoLockAfter.inMinutes));
    await Future.wait([
      for (final choice in [...Vault.autoLockChoices, Vault.autoLockChoices[0]])
        vault.setAutoLockAfter(choice),
    ]);
    final last = Vault.autoLockChoices.first;
    expect(vault.autoLockAfter, last);
    expect(shown.last, last.inMinutes);
    // Even if it locks right after that.
    final writing = vault.setAutoLockAfter(Vault.autoLockChoices.last);
    await vault.lock();
    await writing;
    await vault.unlockWithPassword(testPassword);
    expect(vault.autoLockAfter, Vault.autoLockChoices.last);
  });
}
