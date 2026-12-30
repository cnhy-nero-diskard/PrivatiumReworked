import 'package:material_ui/material_ui.dart';

import '../data/day.dart';

/// [day] as it is written where the reader lives, such as "Sat, Dec 26, 2026".
String dayText(BuildContext context, Day day) {
  final words = MaterialLocalizations.of(context);
  final date = day.toDateTime();
  return '${words.formatMediumDate(date)}, ${words.formatYear(date)}';
}

/// [day] without its weekday, such as "Dec 26, 2026".
String shortDayText(BuildContext context, Day day) =>
    MaterialLocalizations.of(context).formatShortDate(day.toDateTime());

/// [day] in full, such as "Saturday, December 26, 2026".
String fullDayText(BuildContext context, Day day) =>
    MaterialLocalizations.of(context).formatFullDate(day.toDateTime());

/// The days from [first] to [last], such as "Dec 20 – Dec 26, 2026".
String daysText(BuildContext context, Day first, Day last) =>
    '${MaterialLocalizations.of(context).formatShortMonthDay(first.toDateTime())}'
    ' – ${shortDayText(context, last)}';

/// The first day of the week that [day] is in, as weeks go where the reader
/// lives.
Day weekOf(BuildContext context, Day day) {
  // Counted from Sunday, which is 0.
  final first = MaterialLocalizations.of(context).firstDayOfWeekIndex;
  return day.plus(-((day.toDateTime().weekday - first) % 7));
}

/// The month that [day] is in, such as "December 2026".
String monthText(BuildContext context, Day day) =>
    MaterialLocalizations.of(context).formatMonthYear(day.toDateTime());

/// The weekday of [day], such as "Sat".
String weekdayText(Day day) => const [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
][day.toDateTime().weekday - 1];

/// [time] on a clock of 12 or 24 hours, as the device is set.
String timeText(BuildContext context, ClockTime time) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: time.hour, minute: time.minute),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

/// Asks for a day, starting at [day]. It is from [first] to [last], which are
/// moved if [day] is outside of them. Null if it was cancelled.
Future<Day?> pickDay(
  BuildContext context, {
  required Day day,
  Day? first,
  Day? last,
}) async {
  final now = day.toDateTime();
  final from = first?.toDateTime() ?? DateTime(1900);
  final until = last?.toDateTime() ?? DateTime(2200);
  final picked = await showDatePicker(
    context: context,
    initialDate: now,
    firstDate: now.isBefore(from) ? now : from,
    lastDate: now.isAfter(until) ? now : until,
  );
  return picked == null ? null : Day.of(picked);
}
