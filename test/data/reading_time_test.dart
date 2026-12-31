import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/reading_time.dart';

void main() {
  void expectWords(Map<String, int> counts) {
    for (final MapEntry(key: text, value: words) in counts.entries) {
      expect(ReadingTime.of(text).words, words, reason: '"$text"');
    }
  }

  test('nothing takes no time', () {
    for (final text in ['', '\n', ' \t\n ', '— … !', '🌊🌊']) {
      final time = ReadingTime.of(text);
      expect((time.words, time.minutes), (0, 0), reason: '"$text"');
    }
  });

  test('counts characters as someone sees them', () {
    for (final (text, characters) in [
      ('', 0),
      ('\n', 0),
      ('We swam.\n', 8),
      ('We swam.\n\nIt was cold.\n', 20),
      ('  a\tb ', 6),
      // Each of these is made of more than one code.
      ('cafe\u0301', 4),
      ('🌊👩‍👩‍👧🇳🇱', 3),
      ('海へ行った', 5),
    ]) {
      expect(ReadingTime.of(text).characters, characters, reason: '"$text"');
    }
  });

  test('counts words on any number of lines', () {
    expectWords({
      'We swam.': 2,
      'We swam.\n\n\tIt was cold.\n': 5,
      "Don't, it’s well-known": 3,
      'It cost 3.14, or 1,000 at 10:30': 7,
      'One - two -- three…four': 4,
      'snake_case': 1,
    });
  });

  test('counts words in other languages', () {
    expectWords({
      'Größe, naïve, señor': 3,
      // The accent is a character of its own here.
      'cafe\u0301 bar': 2,
      'Мы плавали в море': 4,
      'ذهبنا إلى البحر': 3,
      '바다에 갔다': 2,
      // There are no spaces between words in these.
      '海へ行った': 5,
      'ラーメン': 4,
      '我们去海边。': 5,
      'Tokyo 東京 2026': 4,
    });
  });

  test('rounds the minutes up', () {
    for (final (words, minutes) in [(1, 1), (200, 1), (201, 2), (1000, 5)]) {
      expect(ReadingTime.of('word ' * words).minutes, minutes);
    }
  });
}
