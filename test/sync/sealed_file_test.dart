import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/sync/sealed_file.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/hex.dart';

const _name = 'ops.0f8fad5b-d9cb-469f-a165-70867728950e.000000000001.enc';
const _content = <String, Object?>{'note': 'Something private'};

/// What a file has besides the padded text: the header and the tag.
const _headerBytes = 46;
const _around = _headerBytes + 16;

void main() {
  late VaultCrypto crypto;
  late SecureKey key;
  late Uint8List keyId;
  late FileSealer sealer;

  setUpAll(() async => crypto = await VaultCrypto.load());
  setUp(() {
    key = crypto.newKey();
    keyId = crypto.randomBytes(16);
    sealer = FileSealer(crypto, key, keyId);
  });

  Matcher refusedAs(SealedFileProblem problem) => throwsA(
    isA<SealedFileException>().having((it) => it.problem, 'problem', problem),
  );

  /// [file] with the byte at [at] changed.
  Uint8List changed(Uint8List file, int at, {int? to}) =>
      Uint8List.fromList(file)..[at] = to ?? file[at] ^ 0x01;

  test('opens a file made by other tools', () {
    final fixture = jsonDecode(
      File('test/sync/sealed_ops.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final file = base64Decode(fixture['file']! as String);
    final other = FileSealer(
      crypto,
      crypto.protect(fromHex(fixture['key']! as String)),
      fromHex(fixture['key_id']! as String),
    );

    expect(
      other.open(fixture['name']! as String, SealedType.ops, file),
      fixture['content'],
    );
  });

  test('writes the header as in the plan', () {
    for (final (type, id) in [
      (SealedType.ops, 1),
      (SealedType.snapshot, 2),
      (SealedType.device, 3),
      (SealedType.draft, 4),
      (SealedType.update, 5),
    ]) {
      final file = sealer.seal(_name, type, _content);

      expect(ascii.decode(file.sublist(0, 4)), 'PRVT');
      expect(file[4], 1, reason: 'version');
      expect(file[5], id, reason: 'type');
      expect(file.sublist(6, 22), keyId);
      expect(sealer.open(_name, type, file), _content);
    }
  });

  test('never uses a nonce twice', () {
    final nonces = {
      for (var made = 0; made < 100; made++)
        toHex(sealer.seal(_name, SealedType.ops, _content).sublist(22, 46)),
    };
    expect(nonces, hasLength(100));
  });

  test('shows nothing of what is in it', () {
    final file = sealer.seal(_name, SealedType.ops, _content);
    final text = latin1.decode(file);
    expect(text, isNot(contains('note')));
    expect(text, isNot(contains('private')));
  });

  group('comes in a few sizes', () {
    const kib = 1024;

    /// The size of the file for a text of [length] bytes, without what every
    /// file has.
    int sizeFor(int length) {
      // Two quotes are part of the text.
      final json = utf8.encode(jsonEncode('x' * (length - 2)));
      return sealer.sealEncoded(_name, SealedType.ops, json).length - _around;
    }

    test('which are those of the plan', () {
      // The length of the text takes 4 bytes itself.
      for (final (bucket, next) in [
        (4 * kib, 16 * kib),
        (16 * kib, 64 * kib),
        (64 * kib, 256 * kib),
        (256 * kib, 512 * kib),
        (512 * kib, 768 * kib),
        (768 * kib, 1024 * kib),
      ]) {
        expect(sizeFor(bucket - 4), bucket);
        expect(sizeFor(bucket - 3), next);
      }
      expect(sizeFor(2), 4 * kib);
    });

    test('the largest of which has room for as much as it says', () {
      expect(sizeFor(FileSealer.mostText), FileSealer.largestBucket);
      expect(
        sizeFor(FileSealer.mostText + 1),
        greaterThan(FileSealer.largestBucket),
      );
    });

    test('and what fills one to its last byte still opens', () {
      for (final length in [4 * kib - 4, 4 * kib - 3, 256 * kib - 4]) {
        final content = {'note': 'x' * (length - '{"note":""}'.length)};
        expect(utf8.encode(jsonEncode(content)), hasLength(length));

        final file = sealer.seal(_name, SealedType.ops, content);
        expect(sealer.open(_name, SealedType.ops, file), content);
      }
    });
  });

  group('refuses', () {
    late Uint8List file;

    setUp(() => file = sealer.seal(_name, SealedType.ops, _content));

    test('a file that has another name', () {
      expect(
        () => sealer.open(
          _name.replaceFirst('01.enc', '02.enc'),
          SealedType.ops,
          file,
        ),
        refusedAs(SealedFileProblem.damaged),
      );
    });

    test('a file of another type', () {
      expect(
        () => sealer.open(_name, SealedType.snapshot, file),
        refusedAs(SealedFileProblem.damaged),
      );
      // Also if its header says that it is the right one.
      expect(
        () => sealer.open(_name, SealedType.snapshot, changed(file, 5, to: 2)),
        refusedAs(SealedFileProblem.damaged),
      );
    });

    test('a file with any byte changed', () {
      final places = [
        for (var at = 0; at < 200; at++) at,
        for (var at = 200; at < file.length; at += 97) at,
        for (var at = file.length - 20; at < file.length; at++) at,
      ];
      for (final at in places) {
        // The version and the key id say themselves what is wrong.
        final problem = switch (at) {
          4 => null,
          >= 6 && < 22 => SealedFileProblem.otherKey,
          _ => SealedFileProblem.damaged,
        };
        if (problem == null) continue;
        expect(
          () => sealer.open(_name, SealedType.ops, changed(file, at)),
          refusedAs(problem),
          reason: 'byte $at',
        );
      }
    });

    test('a file that isn’t whole, or has something behind it', () {
      for (final length in [0, 3, 4, 45, 46, 61, 62, file.length - 1]) {
        expect(
          () => sealer.open(_name, SealedType.ops, file.sublist(0, length)),
          refusedAs(SealedFileProblem.damaged),
          reason: '$length bytes',
        );
      }
      expect(
        () => sealer.open(
          _name,
          SealedType.ops,
          Uint8List.fromList([...file, 0]),
        ),
        refusedAs(SealedFileProblem.damaged),
      );
    });

    test('a file of a newer version of the app, and says so', () {
      expect(
        () => sealer.open(_name, SealedType.ops, changed(file, 4, to: 2)),
        refusedAs(SealedFileProblem.newerVersion),
      );
      expect(
        () => sealer.open(_name, SealedType.ops, changed(file, 4, to: 0)),
        refusedAs(SealedFileProblem.damaged),
      );
    });

    test('a file of another journal, and says so', () {
      final other = FileSealer(
        crypto,
        crypto.newKey(),
        crypto.randomBytes(16),
      ).seal(_name, SealedType.ops, _content);
      expect(
        () => sealer.open(_name, SealedType.ops, other),
        refusedAs(SealedFileProblem.otherKey),
      );
      // Also if someone gives it this journal's key id.
      expect(
        () => sealer.open(
          _name,
          SealedType.ops,
          Uint8List.fromList(other)..setAll(6, keyId),
        ),
        refusedAs(SealedFileProblem.damaged),
      );
    });

    test('a file that was sealed properly, but isn’t a JSON object', () {
      for (final text in ['', '[]', '"text"', '{"note":', 'null']) {
        expect(
          () => sealer.open(
            _name,
            SealedType.ops,
            sealer.sealEncoded(_name, SealedType.ops, utf8.encode(text)),
          ),
          refusedAs(SealedFileProblem.damaged),
          reason: text,
        );
      }
    });
  });

  test('is of no use any more once it is closed', () {
    final file = sealer.seal(_name, SealedType.ops, _content);
    sealer.close();

    expect(() => sealer.open(_name, SealedType.ops, file), throwsStateError);
    expect(
      () => sealer.seal(_name, SealedType.ops, _content),
      throwsStateError,
    );
  });
}
