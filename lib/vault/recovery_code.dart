import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'bip39_english.dart';

/// The 24 words that open the journal when the password is forgotten.
///
/// As BIP39 defines, they stand for 256 random bits followed by an 8-bit
/// checksum, 11 bits to a word.
final class RecoveryCode {
  RecoveryCode(this.entropy) {
    if (entropy.length != entropyBytes) {
      throw ArgumentError.value(entropy.length, 'entropy', 'must be 32 bytes');
    }
  }

  /// Reads a code someone typed. Capitals, line breaks, commas and numbering
  /// like "1." don't matter. Throws a [RecoveryCodeException] if it can't be
  /// a code, so a typing slip is told apart from the wrong code.
  factory RecoveryCode.parse(String text) {
    final words = text
        .toLowerCase()
        .split(RegExp('[^a-z]+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.length != wordCount) {
      throw RecoveryCodeException(
        'The code has $wordCount words, and this has ${words.length}.',
      );
    }

    final bytes = Uint8List(entropyBytes + 1);
    for (final (i, word) in words.indexed) {
      final value = _positions[word];
      if (value == null) {
        throw RecoveryCodeException(
          'Word ${i + 1}, "$word", isn\'t a recovery word. Check its spelling.',
        );
      }
      for (var bit = 0; bit < 11; bit++) {
        if ((value >> (10 - bit)) & 1 == 1) {
          final at = i * 11 + bit;
          bytes[at >> 3] |= 0x80 >> (at & 7);
        }
      }
    }

    final entropy = Uint8List.sublistView(bytes, 0, entropyBytes);
    if (_checksum(entropy) != bytes.last) {
      throw const RecoveryCodeException(
        'These words don\'t fit together. Check their order and spelling.',
      );
    }
    return RecoveryCode(entropy);
  }

  static const entropyBytes = 32;
  static const wordCount = 24;

  /// The 256 random bits behind the words.
  final Uint8List entropy;

  late final List<String> words = _toWords();

  List<String> _toWords() {
    final bytes = [...entropy, _checksum(entropy)];
    return List.unmodifiable([
      for (var word = 0; word < wordCount; word++)
        bip39English[_elevenBits(bytes, word * 11)],
    ]);
  }

  static final _positions = {
    for (final (i, word) in bip39English.indexed) word: i,
  };

  static int _checksum(Uint8List entropy) =>
      sha256.convert(entropy).bytes.first;

  static int _elevenBits(List<int> bytes, int start) {
    var value = 0;
    for (var at = start; at < start + 11; at++) {
      value = value << 1 | (bytes[at >> 3] >> (7 - (at & 7))) & 1;
    }
    return value;
  }
}

/// What someone typed can't be a recovery code. [message] says why, in words
/// to show them.
final class RecoveryCodeException implements Exception {
  const RecoveryCodeException(this.message);

  final String message;

  @override
  String toString() => 'RecoveryCodeException: $message';
}
