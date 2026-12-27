import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/imports/mood_words.dart';

void main() {
  test("Diaro's own moods", () {
    expect(
      ['Awesome', 'Happy', 'Neutral', 'Bad', 'Awful'].map(moodCalled),
      Mood.values.reversed,
    );
  });

  test('those of the old Privatium', () {
    expect(
      ['very_happy', 'happy', 'neutral', 'sad', 'angry'].map(moodCalled),
      Mood.values.reversed,
    );
    expect(moodCalled('anxious'), Mood.sad);
    expect(moodCalled('calm'), Mood.happy);
  });

  test('capitals, spaces and lines make no difference', () {
    for (final word in ['Very Happy', ' very  happy ', 'VERY-HAPPY']) {
      expect(moodCalled(word), Mood.veryHappy, reason: word);
    }
  });

  test('another word is no mood, and never neutral', () {
    for (final word in ['', 'grumpy', 'not happy', 'happyish']) {
      expect(moodCalled(word), isNull, reason: word);
    }
  });
}
