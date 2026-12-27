import 'package:material_ui/material_ui.dart';

import '../data/day.dart';

/// [day] as it is written where the reader lives, such as "Sat, Dec 26, 2026".
String dayText(BuildContext context, Day day) {
  final words = MaterialLocalizations.of(context);
  final date = day.toDateTime();
  return '${words.formatMediumDate(date)}, ${words.formatYear(date)}';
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
