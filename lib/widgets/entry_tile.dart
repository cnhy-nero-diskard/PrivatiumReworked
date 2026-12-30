import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/day.dart';
import '../data/journal_database.dart';
import 'dates.dart';
import 'folder_colors.dart';
import 'journal_theme.dart';
import 'marked_text.dart';
import 'moods.dart';

/// An entry or a quick note in the list of its month. An entry is written on the
/// page itself, and a note is a card on it.
class EntryTile extends StatelessWidget {
  const EntryTile(
    this.entry, {
    super.key,
    this.startsDay = true,
    this.isOpen = false,
    required this.onTap,
  });

  final EntryListItem entry;

  /// Whether this is the first of its day, which has the date next to it. For the
  /// others, only a screen reader says it again.
  final bool startsDay;

  /// Whether this is the one that is open next to the list.
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      selected: isOpen ? true : null,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          Gap.medium,
          startsDay ? Gap.small : 0,
          Gap.small,
          Gap.tiny,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Gap.small,
          children: [
            _Gutter(entry.entryDate, isShown: startsDay),
            Expanded(
              child: entry.kind == EntryKind.quickNote
                  ? Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: Gap.small,
                        bottom: Gap.tiny,
                      ),
                      child: _NoteCard(entry, isOpen: isOpen, onTap: onTap),
                    )
                  : _PlainEntry(entry, isOpen: isOpen, onTap: onTap),
            ),
          ],
        ),
      ),
    ),
  );
}

const _corners = BorderRadius.all(Radius.circular(8));

/// Around the entry that is open, or nothing.
ShapeBorder _edge(BuildContext context, {required bool isOpen}) =>
    RoundedRectangleBorder(
      borderRadius: _corners,
      side: isOpen
          ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 2)
          : BorderSide.none,
    );

/// Text from the list on one line, whatever it had in between.
String _line(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');

class _PlainEntry extends StatelessWidget {
  const _PlainEntry(this.entry, {required this.isOpen, required this.onTap});

  final EntryListItem entry;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = JournalStyle.of(context);
    final faint = theme.colorScheme.onSurfaceVariant;
    final title = entry.title.trim();
    final text = _line(entry.excerpt);
    return Material(
      type: isOpen ? MaterialType.canvas : MaterialType.transparency,
      color: isOpen ? theme.colorScheme.secondaryContainer : null,
      shape: _edge(context, isOpen: isOpen),
      child: InkWell(
        onTap: onTap,
        borderRadius: _corners,
        child: Padding(
          padding: const EdgeInsets.all(Gap.small),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Gap.medium,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Gap.tiny,
                  children: [
                    if (title.isNotEmpty)
                      MarkedText(title, maxLines: 2, style: style.listTitle),
                    if (text.isNotEmpty)
                      MarkedText(
                        text,
                        maxLines: title.isEmpty ? 3 : 2,
                        style: title.isEmpty
                            // This is all there is to know it by.
                            ? style.listText
                            : theme.textTheme.bodyMedium!.copyWith(
                                color: faint,
                              ),
                      ),
                    if (title.isEmpty && text.isEmpty)
                      Text(
                        'No text',
                        style: style.listText.copyWith(color: faint),
                      ),
                    ?_Details.of(entry),
                  ],
                ),
              ),
              if (entry.mood case final mood?)
                Icon(mood.icon, color: faint, semanticLabel: mood.label),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard(this.entry, {required this.isOpen, required this.onTap});

  final EntryListItem entry;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = JournalStyle.of(context);
    final faint = theme.colorScheme.onSurfaceVariant;
    final thought = entry.title.trim();
    // Only notes from another app have more than the thought.
    final text = _line(entry.excerpt);
    return Material(
      color: style.note,
      shape: _edge(context, isOpen: isOpen),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: style.noteEdge, width: 4),
            ),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 8, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Gap.small,
              children: [
                Icon(
                  Icons.sticky_note_2_outlined,
                  size: 20,
                  color: style.noteEdge,
                  semanticLabel: 'Quick note',
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: Gap.tiny,
                    children: [
                      MarkedText(
                        [
                          thought,
                          text,
                          'No text',
                        ].firstWhere((words) => words.isNotEmpty),
                        maxLines: 4,
                        style: theme.textTheme.bodyMedium!.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      if (thought.isNotEmpty && text.isNotEmpty)
                        MarkedText(
                          text,
                          maxLines: 2,
                          style: theme.textTheme.bodySmall!.copyWith(
                            color: faint,
                          ),
                        ),
                      ?_Details.of(entry),
                    ],
                  ),
                ),
                if (entry.mood case final mood?)
                  Icon(
                    mood.icon,
                    size: 20,
                    color: faint,
                    semanticLabel: mood.label,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The time, the folder and the tags, if there are any.
class _Details extends StatelessWidget {
  const _Details(this.entry);

  /// Null if [entry] has none of them.
  static _Details? of(EntryListItem entry) =>
      entry.entryTime == null &&
          entry.folderName == null &&
          entry.tagNames.isEmpty
      ? null
      : _Details(entry);

  final EntryListItem entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DefaultTextStyle.merge(
      style: theme.textTheme.bodySmall!.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
      child: Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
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
}

/// The number of a day with its weekday, next to the first entry of that day. The
/// month is above the list.
class _Gutter extends StatelessWidget {
  const _Gutter(this.day, {required this.isShown});

  final Day day;
  final bool isShown;

  @override
  Widget build(BuildContext context) => Semantics(
    label: dayText(context, day),
    excludeSemantics: true,
    child: SizedBox(
      // As wide as the widest, so that all titles start at the same place. That
      // is a weekday: Android enlarges small text more than large text.
      width: MediaQuery.textScalerOf(context).scale(11) * 3,
      child: isShown
          ? Padding(
              padding: const EdgeInsets.only(top: Gap.tiny),
              child: Column(
                children: [
                  Text(
                    '${day.day}',
                    style: Theme.of(context).textTheme.headlineSmall!
                        .copyWith(height: 1.2),
                  ),
                  Text(
                    weekdayText(day),
                    style: Theme.of(context).textTheme.labelSmall,
                    maxLines: 1,
                  ),
                ],
              ),
            )
          : null,
    ),
  );
}
