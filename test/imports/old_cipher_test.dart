import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/imports/old_cipher.dart';

import '../support/fake_supabase.dart';
import '../support/hex.dart';

/// The encrypted title of the first entry, which is "A long day".
final _title = oldJournal()['journals']!.first['title']! as String;

void main() {
  test('the key for a text is made like everywhere else', () {
    String key(String password, List<int> salt, int rounds) => toHex(
      oldKey(utf8.encode(password), Uint8List.fromList(salt), rounds: rounds),
    );
    // From RFC 7914, whose keys go on after this.
    expect(
      key('passwd', utf8.encode('salt'), 1),
      '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc',
    );
    expect(
      key('Password', utf8.encode('NaCl'), 80000),
      '4ddcd8f60b98be21830cee5ef22701f9641a4418d04c0414aeff08876b34ab56',
    );
    // From Python's hashlib. HMAC hashes a long password first.
    expect(
      key('${'long ' * 20}ü', List.generate(16, (at) => at), 1000),
      '0704b181e682a0a264bc06bfa2fccbc8794d20cbfcf10b4027c3c3df5feb1ccd',
    );
    expect(
      key('', const [], 3),
      'b372796454d37ac042a195b62eeb7cfed38ddd92f757e2fee04210df03ac1d2e',
    );
  });

  test('a text opens with its password only', () async {
    final sealed = SealedText.of(_title)!;
    expect(await OldCipher.openAll([sealed], password: oldPassword), [
      'A long day',
    ]);
    for (final wrong in ['', 'A made-up pässword', '$oldPassword ']) {
      expect(await OldCipher.openAll([sealed], password: wrong), [null]);
    }
  });

  test('a text that was changed anywhere does not open', () async {
    final json = jsonDecode(_title) as Map<String, Object?>;
    final changed = <SealedText>[];
    for (final part in ['encrypted', 'iv', 'salt']) {
      final bytes = base64Decode(json[part]! as String);
      for (final at in [0, bytes.length ~/ 2, bytes.length - 1]) {
        final other = Uint8List.fromList(bytes)..[at] ^= 1;
        changed.add(
          SealedText.of(jsonEncode({...json, part: base64Encode(other)}))!,
        );
      }
      for (final broken in ['', 'AAAA', 'not base64!']) {
        changed.add(SealedText.of(jsonEncode({...json, part: broken}))!);
      }
    }
    for (final part in ['iv', 'salt']) {
      changed.add(SealedText.of(jsonEncode({...json}..remove(part)))!);
    }
    changed.add(SealedText.of('{"encrypted":1,"iv":2,"salt":3}')!);
    final opened = await OldCipher.openAll(changed, password: oldPassword);
    expect(opened, hasLength(21));
    expect(opened.nonNulls, isEmpty);
  });

  test('what is not encrypted is told apart', () {
    for (final plain in [
      '',
      'A long day',
      '{not JSON',
      '{}',
      '"in quotes"',
      '[$_title]',
    ]) {
      expect(SealedText.of(plain), isNull, reason: plain);
    }
  });

  test('many are opened in order, and can be stopped', () async {
    final texts = [
      for (final row in oldJournal()['journals']!)
        ?SealedText.of('${row['folder']}'),
    ];
    final twice = [...texts, ...texts, ...texts, ...texts];
    final progress = <int>[];
    final opened = await OldCipher.openAll(
      twice,
      password: oldPassword,
      onProgress: progress.add,
    );
    expect(opened.take(texts.length), [
      'Personal',
      'Notes',
      null, // With another password.
      'Personal',
      '[Decryption Error]',
      'General',
      'Lost',
    ]);
    expect(opened.skip(texts.length * 3), opened.take(texts.length));
    expect(progress.last, twice.length);
    expect([...progress]..sort(), progress);

    var asked = 0;
    final stopped = await OldCipher.openAll(
      twice,
      password: oldPassword,
      isStopped: () => ++asked > 1,
    );
    expect(stopped, hasLength(twice.length));
    expect(stopped.nonNulls.length, lessThanOrEqualTo(8));
  });
}
