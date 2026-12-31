import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/day.dart';
import '../data/journal_calendar.dart';
import 'dates.dart';
import 'entry_list.dart';
import 'journal_theme.dart';
import 'named_list.dart';
import 'page_keys.dart';
import 'touch_feedback.dart';

/// The week that [calendar] shows, to go to another one or to look at one of its
/// days. A dot is below each day that has something on it.
class CalendarBar extends StatelessWidget {
  const CalendarBar({super.key, required this.calendar, required this.onClose});

  final JournalCalendar calendar;
  final VoidCallback onClose;

  Future<void> _pick(BuildContext context) async {
    final day = await pickDay(context, day: calendar.day ?? calendar.week!);
    if (day == null || !context.mounted) return;
    calendar
      ..show(weekOf(context, day))
      ..choose(day);
  }

  void _press(BuildContext context, Day day) {
    selectionFeedback(context);
    // Pressing the chosen one again takes it away, as with a filter.
    day == calendar.day ? calendar.leaveDay() : calendar.choose(day);
  }

  @override
  Widget build(BuildContext context) {
    final week = calendar.week!;
    final sizes = calendar.sizes;
    final today = Day.of(DateTime.now());
    final days = [
      for (var place = 0; place < JournalCalendar.daysInWeek; place++)
        week.plus(place),
    ];
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: InList(
        child: Padding(
          padding: const EdgeInsets.all(Gap.tiny),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Week before',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () =>
                        calendar.show(week.plus(-JournalCalendar.daysInWeek)),
                  ),
                  Expanded(
                    child: Tooltip(
                      message: 'Pick a date',
                      child: TextButton.icon(
                        onPressed: () => _pick(context),
                        icon: const Icon(Icons.arrow_drop_down),
                        iconAlignment: IconAlignment.end,
                        label: Text(
                          daysText(context, days.first, days.last),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Week after',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () =>
                        calendar.show(week.plus(JournalCalendar.daysInWeek)),
                  ),
                  IconButton(
                    tooltip: 'Close calendar',
                    icon: const Icon(Icons.close),
                    onPressed: onClose,
                  ),
                ],
              ),
              LayoutBuilder(
                builder: (context, space) {
                  final width = max(
                    space.maxWidth / days.length,
                    _DayButton.minWidth(context),
                  );
                  return SingleChildScrollView(
                    // Only on a very small screen, or in very large text.
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final day in days)
                          SizedBox(
                            width: width,
                            child: _DayButton(
                              day,
                              size: sizes == null ? null : sizes[day] ?? 0,
                              kind: calendar.filter.kind,
                              isChosen: day == calendar.day,
                              isToday: day == today,
                              onPressed: () => _press(context, day),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayButton extends StatelessWidget {
  const _DayButton(
    this.day, {
    required this.size,
    required this.kind,
    required this.isChosen,
    required this.isToday,
    required this.onPressed,
  });

  /// A finger needs more room than the number does.
  static double minWidth(BuildContext context) => max(
    isTouch(context) ? kMinInteractiveDimension : 0,
    _circle(context) + Gap.tiny,
  );

  static double _circle(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) * 2.2;

  final Day day;

  /// How many entries it has. Null while that isn't known.
  final int? size;

  /// The only kind of entries that is counted, if there is one.
  final EntryKind? kind;
  final bool isChosen;
  final bool isToday;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasSome = (size ?? 0) > 0;
    final circle = _circle(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: isChosen,
        label: [
          fullDayText(context, day),
          if (isToday) 'today',
          if (size case final size?) countOfEntries(size, kind),
        ].join(', '),
        child: InkWell(
          onTap: onPressed,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Gap.tiny),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    weekdayText(day),
                    style: theme.textTheme.labelSmall!.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                  ),
                  Container(
                    width: circle,
                    height: circle,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isChosen ? colors.primary : null,
                      border: isToday
                          ? Border.all(color: colors.primary, width: 1.5)
                          : null,
                    ),
                    child: Text(
                      '${day.day}',
                      style: theme.textTheme.labelLarge!.copyWith(
                        color: isChosen
                            ? colors.onPrimary
                            : hasSome
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                        fontWeight: hasSome || isChosen
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  // There is room for it on every day, or they would jump.
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(top: 2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hasSome ? colors.primary : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Which day is looked at on its own, above what is on it, and the way back.
///
/// On a small screen there is no room for it below the week. So it comes into view
/// by itself, or nobody would know that it is there.
class DayHeading extends StatefulWidget {
  const DayHeading({
    super.key,
    required this.day,
    required this.back,
    required this.onBack,
  });

  final Day day;

  /// Where [onBack] goes.
  final String back;
  final VoidCallback onBack;

  @override
  State<DayHeading> createState() => _DayHeadingState();
}

class _DayHeadingState extends State<DayHeading> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final policy in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        // Rather how it starts, if there isn't even room for all of it.
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(context, alignmentPolicy: policy);
      }
    });
  }

  @override
  Widget build(BuildContext context) => InList(
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Gap.tiny,
        Gap.small,
        Gap.small,
        0,
      ),
      // Below each other when there is no room for that.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Padding(
            // In line with the button, which has as much around it.
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Semantics(
              container: true,
              header: true,
              child: Text(
                fullDayText(context, widget.day),
                style: Theme.of(context).textTheme.headlineSmall!
                    .copyWith(fontSize: 20),
              ),
            ),
          ),
          TextButton.icon(
            onPressed: widget.onBack,
            icon: const Icon(Icons.arrow_back),
            label: Text(widget.back),
          ),
        ],
      ),
    ),
  );
}
