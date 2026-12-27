import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/day.dart';
import '../data/journal_database.dart';
import 'dates.dart';
import 'folder_colors.dart';
import 'marked_text.dart';
import 'moods.dart';

/// An entry or a quick note in the list of its month.
class EntryTile extends StatelessWidget {
  const EntryTile(this.entry, {super.key, required this.onTap});

  final EntryListItem entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faint = theme.colorScheme.onSurfaceVariant;
    final isNote = entry.kind == EntryKind.quickNote;
    final title = entry.title.trim();
    final text = entry.excerpt.trim().replaceAll(RegExp(r'\s+'), ' ');
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                _DayOfMonth(entry.entryDate),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      MarkedText(
                        [
                          title,
                          text,
                          'No text',
                        ].firstWhere((words) => words.isNotEmpty),
                        maxLines: isNote ? 3 : 2,
                        style: title.isEmpty
                            ? theme.textTheme.bodyLarge
                            : theme.textTheme.titleMedium,
                      ),
                      if (title.isNotEmpty && text.isNotEmpty)
                        MarkedText(
                          text,
                          maxLines: 2,
                          style: theme.textTheme.bodyMedium!.copyWith(
                            color: faint,
                          ),
                        ),
                      if (isNote ||
                          entry.entryTime != null ||
                          entry.folderName != null ||
                          entry.tagNames.isNotEmpty)
                        _details(context, faint),
                    ],
                  ),
                ),
                if (entry.mood case final mood?)
                  Icon(mood.icon, color: faint, semanticLabel: mood.label),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// What kind of entry it is, and its time, folder and tags.
  Widget _details(BuildContext context, Color color) => DefaultTextStyle.merge(
    style: Theme.of(context).textTheme.bodySmall!.copyWith(color: color),
    child: Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (entry.kind == EntryKind.quickNote)
          Icon(
            Icons.sticky_note_2_outlined,
            size: 16,
            color: color,
            semanticLabel: 'Quick note',
          ),
        if (entry.entryTime case final time?) Text(timeText(context, time)),
        if (entry.folderName case final folder?)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              FolderIcon(entry.folderColor!, size: 16),
              Flexible(child: Text(folder, overflow: TextOverflow.ellipsis)),
            ],
          ),
        for (final tag in entry.tagNames) Text('#$tag'),
      ],
    ),
  );
}

/// The number of a day with its weekday. The month is above the list.
class _DayOfMonth extends StatelessWidget {
  const _DayOfMonth(this.day);

  final Day day;

  @override
  Widget build(BuildContext context) => Semantics(
    label: dayText(context, day),
    excludeSemantics: true,
    child: SizedBox(
      // As wide as the widest, so that all titles start at the same place. That
      // is a weekday: Android enlarges small text more than large text.
      width: MediaQuery.textScalerOf(context).scale(11) * 3,
      child: Column(
        children: [
          Text('${day.day}', style: Theme.of(context).textTheme.titleLarge),
          Text(
            weekdayText(day),
            style: Theme.of(context).textTheme.labelSmall,
            maxLines: 1,
          ),
        ],
      ),
    ),
  );
}
