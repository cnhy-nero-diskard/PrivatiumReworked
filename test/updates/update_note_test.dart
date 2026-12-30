import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/sync/sealed_file.dart';
import 'package:privatium/updates/update_note.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/hex.dart';
import '../support/sync_device.dart';

final _note = UpdateNote(
  version: '1.2.0',
  build: 5,
  size: 30408704,
  sha256: 'ab' * 32,
  news: '• Entries can have a photo.\n• It is quicker.',
);

Matcher _refusedAs(SealedFileProblem problem) => throwsA(
  isA<SealedFileException>().having((it) => it.problem, 'problem', problem),
);

void main() {
  late VaultCrypto crypto;
  late FileSealer sealer;

  setUpAll(() async => crypto = await VaultCrypto.load());
  setUp(() => sealer = sealerFor(crypto));

  Uint8List sealed(Map<String, Object?> json) =>
      sealer.seal('update.enc', SealedType.update, json);

  // This is what the first version with the updater can read. If a change makes
  // this test fail, those apps could never find their way to a newer one. So it
  // is the change that is wrong, and not the sample.
  test('the first note there was can always be read', () {
    final sample = jsonDecode(
      File('test/updates/sealed_update.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final other = FileSealer(
      crypto,
      crypto.protect(fromHex(sample['key']! as String)),
      fromHex(sample['key_id']! as String),
    );
    final file = base64Decode(sample['file']! as String);
    expect((file[4], file[5]), (1, 5));
    expect(UpdateNote.open(other, file).toJson(), sample['content']);
  });

  test('and those of today have the same in them', () {
    final file = _note.seal(sealer);
    expect(file[4], 1, reason: 'version');
    expect(file[5], 5, reason: 'type');
    expect(sealer.open('update.enc', SealedType.update, file), {
      'version': '1.2.0',
      'build': 5,
      'size': 30408704,
      'sha256': 'ab' * 32,
      'news': '• Entries can have a photo.\n• It is quicker.',
    });
    expect(UpdateNote.open(sealer, file), _note);
    // Nothing of that can be seen from outside.
    final text = latin1.decode(file);
    for (final secret in ['1.2.0', 'photo', 'abab']) {
      expect(text, isNot(contains(secret)));
    }
  });

  test('what a later version adds is ignored', () {
    final file = sealed({
      ..._note.toJson(),
      'smallest_android': 40,
      'more': {'version': 'not this one'},
    });
    expect(UpdateNote.open(sealer, file), _note);
  });

  test('it can say which Android the update needs', () {
    // The Mac that sends one may have a version that doesn't say that yet.
    expect(_note.android, isNull);
    final note = UpdateNote.fromJson({..._note.toJson(), 'android': 28});
    expect(note.android, 28);
    expect(note, isNot(_note));
    expect(UpdateNote.open(sealer, note.seal(sealer)), note);
  });

  test('it is damaged if anything is missing', () {
    for (final field in _note.toJson().keys) {
      final file = sealed(_note.toJson()..remove(field));
      expect(
        () => UpdateNote.open(sealer, file),
        _refusedAs(SealedFileProblem.damaged),
        reason: field,
      );
    }
  });

  test('or if it says what can not be true', () {
    for (final wrong in <Map<String, Object?>>[
      {'version': 2},
      {'build': '5'},
      {'build': 5.5},
      {'build': 0},
      {'size': 0},
      {'sha256': 'ab' * 31},
      {'sha256': 'AB' * 32},
      {'sha256': '../${'a' * 61}'},
      {'sha256': '${'ab' * 32}\n'},
      {'news': null},
      {'android': '28'},
    ]) {
      final file = sealed({..._note.toJson(), ...wrong});
      expect(
        () => UpdateNote.open(sealer, file),
        _refusedAs(SealedFileProblem.damaged),
        reason: '$wrong',
      );
    }
  });

  test('only this journal can make one, and only under this name', () {
    expect(
      () => UpdateNote.open(sealer, _note.seal(sealerFor(crypto, keyId: 2))),
      _refusedAs(SealedFileProblem.otherKey),
    );
    for (final (name, type) in [
      ('update.enc.enc', SealedType.update),
      ('update.enc', SealedType.device),
    ]) {
      final file = sealer.seal(name, type, _note.toJson());
      expect(
        () => UpdateNote.open(sealer, file),
        _refusedAs(SealedFileProblem.damaged),
      );
    }
  });
}
