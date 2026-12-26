import 'package:material_ui/material_ui.dart';

import '../data/day.dart';

/// [day] as it is written where the reader lives, such as "Sat, Dec 26, 2026".
String dayText(BuildContext context, Day day) {
  final words = MaterialLocalizations.of(context);
  final date = day.toDateTime();
  return '${words.formatMediumDate(date)}, ${words.formatYear(date)}';
}

/// [time] on a clock of 12 or 24 hours, as the device is set.
String timeText(BuildContext context, ClockTime time) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: time.hour, minute: time.minute),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
