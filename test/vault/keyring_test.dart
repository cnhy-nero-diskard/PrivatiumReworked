import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/recovery_code.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/hex.dart';

/// The least work Argon2id allows, to keep the tests quick.
const _quick = Argon2Settings(memoryKib: 8, iterations: 1);

/// A keyring made without any of the app's code, to hold the format still and
/// check it against other implementations: Argon2id from argon2-cffi,
/// XChaCha20-Poly1305 from PyCryptodome, HKDF from Python's hmac module.
const _fixedKeyring = '''
{
  "format": "privatium-keyring-v1",
  "key_id": "EBESExQVFhcYGRobHB0eHw==",
  "password": {
    "kdf": "argon2id",
    "memory_kib": 65536,
    "iterations": 3,
    "parallelism": 1,
    "salt": "oKGio6SlpqeoqaqrrK2urw==",
    "nonce": "AAECAwQFBgcICQoLDA0ODxAREhMUFRYX",
    "wrapped_key": "B5zqUYXYdEtiqYLCeOV68NzN/HzcUFACLK6Wt+P9psao33L3QASCQdJGCcaTGfPR"
  },
  "recovery": {
    "kdf": "hkdf-sha256",
    "nonce": "gIGCg4SFhoeIiYqLjI2Oj5CRkpOUlZaX",
    "wrapped_key": "rEgYe9+17E9fmNQJn7hNfz70L8Zl9lkfxPXqML55I2e40B/EHJU796kBdY3jKHkR"
  }
}''';
const _fixedPassword = 'correct horse battery staple ñ';

/// The same keyring as other devices get it, after a few changes. Its check is
/// also from Python's hmac module.
const _sharedKeyring = '''
{
  "format": "privatium-keyring-v1",
  "key_id": "EBESExQVFhcYGRobHB0eHw==",
  "password": {
    "revision": 3,
    "kdf": "argon2id",
    "memory_kib": 65536,
    "iterations": 3,
    "parallelism": 1,
    "salt": "oKGio6SlpqeoqaqrrK2urw==",
    "nonce": "AAECAwQFBgcICQoLDA0ODxAREhMUFRYX",
    "wrapped_key": "B5zqUYXYdEtiqYLCeOV68NzN/HzcUFACLK6Wt+P9psao33L3QASCQdJGCcaTGfPR"
  },
  "recovery": {
    "revision": 2,
    "kdf": "hkdf-sha256",
    "nonce": "gIGCg4SFhoeIiYqLjI2Oj5CRkpOUlZaX",
    "wrapped_key": "rEgYe9+17E9fmNQJn7hNfz70L8Zl9lkfxPXqML55I2e40B/EHJU796kBdY3jKHkR"
  },
  "check": "+fAmsk7dZ/zS9f9CnD8Oxo0NiS7xaLXwb1tGdmRZIMU="
}''';
const _checkOfFixed = 'o+UpncMmHQxQdUjuOXs1kjnZf/WuuPPEYTGbta3Auuw=';
const _fixedCode =
    'hamster diagram private dutch cause delay private meat slide toddler '
    'razor book happy fancy gospel tennis maple dilemma loan word shrug '
    'inflict delay length';
const _fixedDataKey =
    '404142434445464748494a4b4c4d4e4f505152535455565758595a5b5c5d5e5f';

void main() {
  late VaultCrypto crypto;

  setUpAll(() async => crypto = await VaultCrypto.load());

  String hexOf(SecureKey key) => toHex(key.extractBytes());

  group('published vectors', () {
    test('XChaCha20-Poly1305 (draft-irtf-cfrg-xchacha, A.3.1)', () {
      final message = utf8.encode(
        "Ladies and Gentlemen of the class of '99: If I could offer you only "
        'one tip for the future, sunscreen would be it.',
      );
      final key = crypto.protect(
        fromHex(
          '808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f',
        ),
      );
      final nonce = fromHex('404142434445464748494a4b4c4d4e4f5051525354555657');
      final associatedData = fromHex('50515253c0c1c2c3c4c5c6c7');

      final sealed = crypto.seal(
        crypto.protect(Uint8List.fromList(message)),
        key: key,
        nonce: nonce,
        associatedData: associatedData,
      );

      expect(
        toHex(sealed),
        'bd6d179d3e83d43b9576579493c0e939572a1700252bfaccbed2902c21396cbb'
        '731c7f1b0b4aa6440bf3a82f4eda7e39ae64c6708c54c216cb96b72e1213b452'
        '2f8c9ba40db5d945b11b69b982c1bb9e3f3fac2bc369488f76b2383565d3fff9'
        '21f9664c97637da9768812f615c68b13b52e'
        'c0875924c1c7987947deafd8780acf49',
      );
      expect(
        crypto
            .unseal(
              sealed,
              key: key,
              nonce: nonce,
              associatedData: associatedData,
            )!
            .extractBytes(),
        message,
      );
    });

    test('HKDF-SHA256 with no salt (RFC 5869, A.3)', () {
      final key = crypto.deriveKey(fromHex('0b' * 22), purpose: '');

      expect(
        hexOf(key),
        '8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d',
      );
    });
  });

  group('a keyring made by other tools', () {
    final keyring = Keyring.decode(_fixedKeyring);

    test('opens with its password, at the standard settings', () async {
      final key = await keyring.openWithPassword(crypto, _fixedPassword);
      expect(hexOf(key), _fixedDataKey);
    });

    test('opens with its recovery code', () {
      final key = keyring.openWithRecoveryCode(
        crypto,
        RecoveryCode.parse(_fixedCode),
      );
      expect(hexOf(key), _fixedDataKey);
    });

    test('is written back exactly as it was read', () {
      expect(keyring.encode(), _fixedKeyring);
      expect(Keyring.decode(_sharedKeyring).encode(), _sharedKeyring);
    });

    test('gets the check that they compute', () {
      final dataKey = crypto.protect(fromHex(_fixedDataKey));
      expect(keyring.isGenuine(crypto, dataKey), isFalse);
      final signed = keyring.signed(crypto, dataKey);
      expect(signed.isGenuine(crypto, dataKey), isTrue);
      final json = jsonDecode(signed.encode()) as Map<String, Object?>;
      expect(json['check'], _checkOfFixed);
      expect(json..remove('check'), jsonDecode(_fixedKeyring));

      final shared = Keyring.decode(_sharedKeyring);
      expect(shared.isGenuine(crypto, dataKey), isTrue);
      expect(shared.signed(crypto, dataKey).encode(), _sharedKeyring);
    });
  });

  group('a new keyring', () {
    late SecureKey dataKey;
    late RecoveryCode code;
    late Keyring keyring;

    setUp(() async {
      dataKey = crypto.newKey();
      code = RecoveryCode(crypto.randomBytes(RecoveryCode.entropyBytes));
      keyring = await Keyring.create(
        crypto,
        dataKey: dataKey,
        password: 'first password',
        recoveryCode: code,
        settings: _quick,
      );
    });

    test('opens with the password and with the recovery code', () async {
      final reread = Keyring.decode(keyring.encode());

      expect(
        hexOf(await reread.openWithPassword(crypto, 'first password')),
        hexOf(dataKey),
      );
      expect(hexOf(reread.openWithRecoveryCode(crypto, code)), hexOf(dataKey));
    });

    test('stays shut for a wrong password', () async {
      for (final wrong in ['', 'First password', 'first password ']) {
        await expectLater(
          keyring.openWithPassword(crypto, wrong),
          throwsA(isA<WrongSecret>()),
        );
      }
    });

    test('stays shut for a wrong recovery code', () {
      final other = RecoveryCode(crypto.randomBytes(RecoveryCode.entropyBytes));

      expect(
        () => keyring.openWithRecoveryCode(crypto, other),
        throwsA(isA<WrongSecret>()),
      );
    });

    test('never repeats a salt, nonce or key id', () async {
      final again = await Keyring.create(
        crypto,
        dataKey: dataKey,
        password: 'first password',
        recoveryCode: code,
        settings: _quick,
      );
      final one = jsonDecode(keyring.encode()) as Map<String, Object?>;
      final two = jsonDecode(again.encode()) as Map<String, Object?>;

      expect(one['key_id'], isNot(two['key_id']));
      for (final (wrap, field) in [
        ('password', 'salt'),
        ('password', 'nonce'),
        ('password', 'wrapped_key'),
        ('recovery', 'nonce'),
        ('recovery', 'wrapped_key'),
      ]) {
        expect((one[wrap]! as Map)[field], isNot((two[wrap]! as Map)[field]));
      }
    });

    test('takes a new password and keeps its key and code', () async {
      final changed = await keyring.withPassword(
        crypto,
        dataKey: dataKey,
        password: 'second password',
        settings: _quick,
      );

      expect(changed.keyId, keyring.keyId);
      expect(
        hexOf(await changed.openWithPassword(crypto, 'second password')),
        hexOf(dataKey),
      );
      await expectLater(
        changed.openWithPassword(crypto, 'first password'),
        throwsA(isA<WrongSecret>()),
      );
      expect(hexOf(changed.openWithRecoveryCode(crypto, code)), hexOf(dataKey));
    });

    test('takes a new recovery code and keeps its key and password', () async {
      final next = RecoveryCode(crypto.randomBytes(RecoveryCode.entropyBytes));
      final changed = keyring.withRecoveryCode(
        crypto,
        dataKey: dataKey,
        recoveryCode: next,
      );

      expect(changed.keyId, keyring.keyId);
      expect(hexOf(changed.openWithRecoveryCode(crypto, next)), hexOf(dataKey));
      expect(
        () => changed.openWithRecoveryCode(crypto, code),
        throwsA(isA<WrongSecret>()),
      );
      expect(
        hexOf(await changed.openWithPassword(crypto, 'first password')),
        hexOf(dataKey),
      );
    });
  });

  group('a keyring that several devices change', () {
    late SecureKey dataKey;
    late Keyring first;

    setUp(() async {
      dataKey = crypto.newKey();
      first = await Keyring.create(
        crypto,
        dataKey: dataKey,
        password: 'first password',
        recoveryCode: RecoveryCode.parse(_fixedCode),
        settings: _quick,
      );
    });

    Future<Keyring> withPassword(Keyring keyring, String password) =>
        keyring.withPassword(
          crypto,
          dataKey: dataKey,
          password: password,
          settings: _quick,
        );

    Future<bool> opens(Keyring keyring, String password) async {
      try {
        (await keyring.openWithPassword(crypto, password)).dispose();
        return true;
      } on WrongPassword {
        return false;
      }
    }

    /// Checks that it makes no difference which device brings them together.
    Keyring merged(Keyring a, Keyring b) {
      final result = a.mergedWith(b, crypto, dataKey);
      expect(b.mergedWith(a, crypto, dataKey).encode(), result.encode());
      expect(result.isGenuine(crypto, dataKey), isTrue);
      return result;
    }

    test('has the newest password', () async {
      final second = await withPassword(first, 'second password');
      expect(merged(first, second).encode(), second.encode());
      final third = await withPassword(second, 'third password');
      expect(merged(first, third).encode(), third.encode());
    });

    test('has the newest of each', () async {
      final newPassword = await withPassword(first, 'second password');
      final next = RecoveryCode(crypto.randomBytes(RecoveryCode.entropyBytes));
      final newCode = first.withRecoveryCode(
        crypto,
        dataKey: dataKey,
        recoveryCode: next,
      );
      final both = merged(newPassword, newCode);
      expect(await opens(both, 'second password'), isTrue);
      expect(await opens(both, 'first password'), isFalse);
      both.openWithRecoveryCode(crypto, next).dispose();
      expect(
        () => both.openWithRecoveryCode(crypto, RecoveryCode.parse(_fixedCode)),
        throwsA(isA<WrongRecoveryCode>()),
      );
    });

    test('has one of two that were chosen at the same time', () async {
      final one = await withPassword(first, 'chosen here');
      final two = await withPassword(first, 'chosen there');
      final result = merged(one, two);
      expect(
        await opens(result, 'chosen here'),
        isNot(await opens(result, 'chosen there')),
      );
    });

    test('takes over the one from before there was sync', () async {
      final key = crypto.protect(fromHex(_fixedDataKey));
      final old = Keyring.decode(_fixedKeyring).signed(crypto, key);
      final changed = await old.withPassword(
        crypto,
        dataKey: key,
        password: 'new',
        settings: _quick,
      );
      final result = old.mergedWith(changed, crypto, key);
      expect(await opens(result, 'new'), isTrue);
    });

    test('is not genuine when anything in it has changed', () {
      final json = jsonDecode(first.encode()) as Map<String, Object?>;
      Keyring read() => Keyring.decode(jsonEncode(json));
      expect(read().isGenuine(crypto, dataKey), isTrue);

      // The rest of it is what decode refuses to read.
      for (final (wrap, field) in [
        (null, 'key_id'),
        (null, 'check'),
        ('password', 'revision'),
        ('password', 'memory_kib'),
        ('password', 'iterations'),
        ('password', 'salt'),
        ('password', 'nonce'),
        ('password', 'wrapped_key'),
        ('recovery', 'revision'),
        ('recovery', 'nonce'),
        ('recovery', 'wrapped_key'),
      ]) {
        final part = wrap == null ? json : json[wrap]! as Map<String, Object?>;
        final original = part[field];
        part[field] = original is int
            ? original + 1
            : base64Encode(base64Decode(original! as String)..[0] ^= 1);
        expect(
          read().isGenuine(crypto, dataKey),
          isFalse,
          reason: '$wrap $field',
        );
        part[field] = original;
      }
      json.remove('check');
      expect(read().isGenuine(crypto, dataKey), isFalse);
    });

    test('is not genuine for someone with another data key', () async {
      expect(first.isGenuine(crypto, crypto.newKey()), isFalse);
    });
  });

  group('a damaged keyring', () {
    late Map<String, Object?> json;

    setUp(() async {
      final keyring = await Keyring.create(
        crypto,
        dataKey: crypto.newKey(),
        password: 'password',
        recoveryCode: RecoveryCode.parse(_fixedCode),
        settings: _quick,
      );
      json = jsonDecode(keyring.encode()) as Map<String, Object?>;
    });

    Map<String, Object?> part(String? wrap) =>
        wrap == null ? json : json[wrap]! as Map<String, Object?>;

    test('stays shut when any single byte has changed', () async {
      for (final (wrap, field, inPassword, inRecovery) in [
        (null, 'key_id', true, true),
        ('password', 'salt', true, false),
        ('password', 'nonce', true, false),
        ('password', 'wrapped_key', true, false),
        ('recovery', 'nonce', false, true),
        ('recovery', 'wrapped_key', false, true),
      ]) {
        final original = part(wrap)[field]! as String;
        final length = base64Decode(original).length;
        for (final at in {0, length ~/ 2, length - 1}) {
          final changed = base64Decode(original);
          changed[at] ^= 1;
          part(wrap)[field] = base64Encode(changed);
          final keyring = Keyring.decode(jsonEncode(json));
          final where = '$wrap $field byte $at';

          if (inPassword) {
            await expectLater(
              keyring.openWithPassword(crypto, 'password'),
              throwsA(isA<WrongSecret>()),
              reason: where,
            );
          }
          if (inRecovery) {
            expect(
              () => keyring.openWithRecoveryCode(
                crypto,
                RecoveryCode.parse(_fixedCode),
              ),
              throwsA(isA<WrongSecret>()),
              reason: where,
            );
          }
        }
        part(wrap)[field] = original;
      }
    });

    test('stays shut when the Argon2id settings have changed', () async {
      part('password')['iterations'] = 2;

      await expectLater(
        Keyring.decode(jsonEncode(json)).openWithPassword(crypto, 'password'),
        throwsA(isA<WrongSecret>()),
      );
    });

    void expectUnreadable(String text, {String? reason}) => expect(
      () => Keyring.decode(text),
      throwsA(isA<KeyringUnreadable>()),
      reason: reason,
    );

    test('is refused when it is cut short or is not JSON', () {
      final text = jsonEncode(json);
      for (final cut in [0, 1, text.length ~/ 2, text.length - 1]) {
        expectUnreadable(text.substring(0, cut), reason: 'cut at $cut');
      }
      for (final other in ['null', '[]', '"text"', '{}', '\u0000\u0000']) {
        expectUnreadable(other, reason: other);
      }
    });

    test('is refused when a field is missing or the wrong type', () {
      for (final wrap in [null, 'password', 'recovery']) {
        for (final field in part(wrap).keys.toList()) {
          final original = part(wrap)[field];
          for (final wrong in [null, true, <Object>[], 'x', 1.5]) {
            part(wrap)[field] = wrong;
            expectUnreadable(jsonEncode(json), reason: '$wrap $field = $wrong');
          }
          part(wrap)[field] = original;
        }
      }
    });

    test('is refused when bytes are missing', () {
      for (final (wrap, field) in [
        (null, 'key_id'),
        ('password', 'salt'),
        ('password', 'nonce'),
        ('password', 'wrapped_key'),
        ('recovery', 'nonce'),
        ('recovery', 'wrapped_key'),
      ]) {
        final original = part(wrap)[field]! as String;
        part(wrap)[field] = base64Encode(base64Decode(original).sublist(1));
        expectUnreadable(jsonEncode(json), reason: '$wrap $field');
        part(wrap)[field] = original;
      }
    });

    test('is refused when it asks for too much work', () {
      for (final (field, value) in [
        ('memory_kib', 1024 * 1024 + 1),
        ('memory_kib', 0),
        ('memory_kib', -1),
        ('iterations', 101),
        ('iterations', 0),
        ('parallelism', 2),
      ]) {
        final original = part('password')[field];
        part('password')[field] = value;
        expectUnreadable(jsonEncode(json), reason: '$field = $value');
        part('password')[field] = original;
      }
    });

    test('says so when a newer app made it', () {
      json['format'] = 'privatium-keyring-v2';

      expect(
        () => Keyring.decode(jsonEncode(json)),
        throwsA(
          isA<KeyringUnreadable>().having(
            (e) => (e.reason, e.isNewer),
            'reason',
            ('its format is "privatium-keyring-v2"', true),
          ),
        ),
      );
      for (final other in ['privatium-keyring-', 'v2', 'privatium-keyring-x']) {
        json['format'] = other;
        expect(
          () => Keyring.decode(jsonEncode(json)),
          throwsA(
            isA<KeyringUnreadable>().having((e) => e.isNewer, 'newer', false),
          ),
        );
      }
    });
  });

  group('keyring.enc on disk', () {
    late Directory folder;
    late KeyringFile file;

    setUp(() async {
      folder = await Directory.systemTemp.createTemp('privatium_keyring_');
      file = KeyringFile(folder);
    });
    tearDown(() => folder.delete(recursive: true));

    test('is written and read back', () async {
      expect(file.exists, isFalse);
      await file.write(Keyring.decode(_fixedKeyring));

      expect(file.exists, isTrue);
      expect((await file.read()).encode(), _fixedKeyring);
      expect(folder.listSync(), hasLength(1));
    });

    test('is replaced whole, past a half-written file from a crash', () async {
      await file.write(Keyring.decode(_fixedKeyring));
      await File('${folder.path}/keyring.enc.new').writeAsString('{"form');
      expect((await file.read()).encode(), _fixedKeyring);

      final next = await Keyring.create(
        crypto,
        dataKey: crypto.newKey(),
        password: 'password',
        recoveryCode: RecoveryCode.parse(_fixedCode),
        settings: _quick,
      );
      await file.write(next);

      expect((await file.read()).encode(), next.encode());
      expect(folder.listSync(), hasLength(1));
    });

    test('is unreadable, not empty, when it is damaged', () async {
      final path = '${folder.path}/keyring.enc';
      for (final contents in [
        <int>[],
        [0xff, 0xfe, 0x00],
      ]) {
        await File(path).writeAsBytes(contents);
        expect(file.exists, isTrue);
        await expectLater(file.read(), throwsA(isA<KeyringUnreadable>()));
      }
    });
  });
}
