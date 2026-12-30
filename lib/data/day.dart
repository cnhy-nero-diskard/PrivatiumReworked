/// A day on the calendar, written as YYYY-MM-DD.
///
/// It is in no time zone. A [DateTime] is, and turning one into UTC can move it
/// to the day before, which is what the old app did to its entries.
final class Day implements Comparable<Day> {
  const Day(this.year, this.month, this.day);

  /// The day that [moment] shows on its own clock.
  Day.of(DateTime moment) : this(moment.year, moment.month, moment.day);

  /// Throws a [FormatException] if [text] isn't a day that exists.
  factory Day.parse(String text) {
    if (_written.firstMatch(text) case final match?) {
      final day = Day(
        int.parse(match[1]!),
        int.parse(match[2]!),
        int.parse(match[3]!),
      );
      // DateTime turns February 30 into a day in March.
      if ('${Day.of(day.toDateTime())}' == text) return day;
    }
    throw const FormatException('Not a day');
  }

  static final _written = RegExp(r'^(\d{4})-(\d\d)-(\d\d)$');

  final int year;
  final int month;
  final int day;

  /// Some moment on this day, for calendars and for writing it out.
  DateTime toDateTime() => DateTime(year, month, day);

  Day get next => plus(1);
  Day get previous => plus(-1);

  /// The day that is so many [days] later, or earlier if that is negative.
  Day plus(int days) => Day.of(DateTime(year, month, day + days));

  @override
  int compareTo(Day other) => '$this'.compareTo('$other');

  @override
  bool operator ==(Object other) => other is Day && '$this' == '$other';

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${'$year'.padLeft(4, '0')}-${_twoDigits(month)}-${_twoDigits(day)}';
}

/// A time on the clock, written as HH:MM. Like a [Day], it is in no time zone.
final class ClockTime {
  const ClockTime(this.hour, this.minute);

  /// The time that [moment] shows on its own clock.
  ClockTime.of(DateTime moment) : this(moment.hour, moment.minute);

  /// Throws a [FormatException] if [text] isn't a time from 00:00 to 23:59.
  factory ClockTime.parse(String text) {
    final match = _written.firstMatch(text);
    if (match == null) throw const FormatException('Not a time');
    return ClockTime(int.parse(match[1]!), int.parse(match[2]!));
  }

  static final _written = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

  final int hour;
  final int minute;

  @override
  bool operator ==(Object other) =>
      other is ClockTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => '${_twoDigits(hour)}:${_twoDigits(minute)}';
}

String _twoDigits(int number) => '$number'.padLeft(2, '0');
