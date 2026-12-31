import 'package:flutter/widgets.dart' show StringCharacters;

/// How long a text is, for whoever writes or reads it.
final class ReadingTime {
  const ReadingTime._(this.words, this.characters);

  /// Counts what is in [text], which is without its formatting.
  factory ReadingTime.of(String text) => ReadingTime._(
    _word.allMatches(text).length,
    text.replaceAll('\n', '').characters.length,
  );

  final int words;

  /// With the spaces, and without the ends of the lines. A letter with an accent
  /// is one, and so is an emoji, however many codes it is made of.
  final int characters;

  /// About how many minutes it takes to read, and 0 only if there is nothing.
  int get minutes => (words / _perMinute).ceil();

  static const _perMinute = 200;

  /// Chinese and Japanese have no spaces, so each of their characters counts as
  /// a word. Anything else goes on through an apostrophe or a hyphen, and a
  /// number through its point, such as in "don't", "well-known" and "3.14".
  static final _word = RegExp(
    '$_alone|(?:(?!$_alone)$_letter)+'
    '(?:(?:[\'’‑-]|(?<=\\p{N})[.,:](?=\\p{N}))(?:(?!$_alone)$_letter)+)*',
    unicode: true,
  );
  static const _alone =
      r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]';
  static const _letter = r'[\p{L}\p{M}\p{N}_]';
}
