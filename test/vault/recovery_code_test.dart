import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/vault/bip39_english.dart';
import 'package:privatium/vault/recovery_code.dart';

import '../support/hex.dart';

/// The 24-word English vectors that BIP39 points to:
/// https://github.com/trezor/python-mnemonic/blob/master/vectors.json
const _vectors = {
  '0000000000000000000000000000000000000000000000000000000000000000':
      'abandon abandon abandon abandon abandon abandon abandon abandon '
      'abandon abandon abandon abandon abandon abandon abandon abandon '
      'abandon abandon abandon abandon abandon abandon abandon art',
  '7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f':
      'legal winner thank year wave sausage worth useful legal winner thank '
      'year wave sausage worth useful legal winner thank year wave sausage '
      'worth title',
  '8080808080808080808080808080808080808080808080808080808080808080':
      'letter advice cage absurd amount doctor acoustic avoid letter advice '
      'cage absurd amount doctor acoustic avoid letter advice cage absurd '
      'amount doctor acoustic bless',
  'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff':
      'zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo '
      'zoo zoo zoo zoo zoo zoo vote',
  '68a79eaca2324873eacc50cb9c6eca8cc68ea5d936f98787c60c7ebc74e6ce7c':
      'hamster diagram private dutch cause delay private meat slide toddler '
      'razor book happy fancy gospel tennis maple dilemma loan word shrug '
      'inflict delay length',
  '9f6a2878b2520799a44ef18bc7df394e7061a224d2c33cd015b157d746869863':
      'panda eyebrow bullet gorilla call smoke muffin taste mesh discover '
      'soft ostrich alcohol speed nation flash devote level hobby quick '
      'inner drive ghost inside',
  '066dca1a2bb7e8a1db2832148ce9933eea0f3ac9548d793112d9a95c9407efad':
      'all hour make first leader extend hole alien behind guard gospel lava '
      'path output census museum junior mass reopen famous sing advance salt '
      'reform',
  'f585c11aec520db57dd353c69554b21a89b20fb0650966fa0a9d6f74fd989d8f':
      'void come effort suffer camp survey warrior heavy shoot primary '
      'clutch crush open amazing screen patrol group space point ten exist '
      'slush involve unfold',
};

void main() {
  test('the word list is the standard one, in order', () {
    final file = '${bip39English.join('\n')}\n';

    expect(bip39English, hasLength(2048));
    expect(
      sha256.convert(file.codeUnits).toString(),
      '2f5eed53a4727b4bf8880d8f3f199efc90e58503646d9ff8eff3a2ed3b24dbda',
    );
  });

  _vectors.forEach((entropy, words) {
    final name = words.split(' ').last;

    test('turns random bits into words ($name)', () {
      final code = RecoveryCode(fromHex(entropy));
      expect(code.words.join(' '), words);
    });

    test('turns words back into the same bits ($name)', () {
      expect(toHex(RecoveryCode.parse(words).entropy), entropy);
    });
  });

  group('reading a typed code', () {
    final words = _vectors.values.elementAt(4).split(' ');

    test('ignores capitals, numbering, commas and line breaks', () {
      final typed = [
        for (final (i, word) in words.indexed)
          '${i + 1}. ${word[0].toUpperCase()}${word.substring(1)},',
      ].join('\n');

      expect(RecoveryCode.parse('  $typed ').words, words);
    });

    void expectProblem(String typed, String message) => expect(
      () => RecoveryCode.parse(typed),
      throwsA(
        isA<RecoveryCodeException>().having(
          (e) => e.message,
          'message',
          contains(message),
        ),
      ),
    );

    test('counts the words', () {
      expectProblem('', 'has 0');
      expectProblem(words.take(23).join(' '), 'has 23');
      expectProblem([...words, 'zoo'].join(' '), 'has 25');
    });

    test('points at a word that is not in the list', () {
      expectProblem(([...words]..[4] = 'cuase').join(' '), 'Word 5, "cuase"');
    });

    test('notices two swapped words and a wrong word', () {
      final swapped = [...words]
        ..[0] = words[1]
        ..[1] = words[0];
      expectProblem(swapped.join(' '), 'order and spelling');
      expectProblem(
        ([...words]..[9] = 'today').join(' '),
        'order and spelling',
      );
    });
  });

  test('refuses anything but 256 bits', () {
    expect(() => RecoveryCode(Uint8List(16)), throwsArgumentError);
  });
}
