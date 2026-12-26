import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/day.dart';

void main() {
  test('a day is written as YYYY-MM-DD', () {
    expect('${const Day(2026, 1, 9)}', '2026-01-09');
    expect(Day.parse('2026-01-09'), const Day(2026, 1, 9));
    expect(Day.parse('2024-02-29'), const Day(2024, 2, 29));
  });

  test('a day is the one on the clock, also late at night', () {
    // In the Philippines this moment is still the day before in UTC, and in
    // New York the next one.
    expect(Day.of(DateTime(2026, 12, 26, 0, 5)), const Day(2026, 12, 26));
    expect(Day.of(DateTime(2026, 12, 26, 23, 55)), const Day(2026, 12, 26));
    expect(Day.of(DateTime.utc(2026, 12, 26, 0, 5)), const Day(2026, 12, 26));
  });

  test('a day survives a trip through DateTime, all year round', () {
    // Some countries skip midnight on the day their summer time starts.
    for (var day = 1; day <= 366; day++) {
      final date = Day.of(DateTime(2024, 1, day));
      expect(Day.of(date.toDateTime()), date);
      expect(Day.parse('$date'), date);
    }
  });

  test('days sort by the calendar', () {
    final days = ['2025-12-31', '2026-01-01', '2026-01-10', '2026-02-01'];

    expect([
      for (final day in [...days.reversed.map(Day.parse)]..sort()) '$day',
    ], days);
  });

  test('refuses a day that is written another way or does not exist', () {
    for (final text in [
      '',
      '2026-1-9',
      '26-01-09',
      '2026-13-01',
      '2026-00-10',
      '2026-02-30',
      '2025-02-29',
      '2026-01-09T00:00:00Z',
      '2026-01-09\n',
      '9 JANUARY 2026',
    ]) {
      expect(() => Day.parse(text), throwsFormatException, reason: text);
    }
  });

  test('a time is written as HH:MM', () {
    expect('${const ClockTime(9, 5)}', '09:05');
    expect(ClockTime.parse('00:00'), const ClockTime(0, 0));
    expect(ClockTime.parse('23:59'), const ClockTime(23, 59));
    expect(
      ClockTime.of(DateTime(2026, 12, 26, 21, 15, 59)),
      const ClockTime(21, 15),
    );
  });

  test('refuses a time that is written another way or does not exist', () {
    for (final text in ['', '9:05', '24:00', '12:60', '09:05:00', '09:05 PM']) {
      expect(() => ClockTime.parse(text), throwsFormatException, reason: text);
    }
  });
}
