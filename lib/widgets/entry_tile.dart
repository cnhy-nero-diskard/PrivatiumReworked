import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/journal_database.dart';
import 'dates.dart';
import 'folder_colors.dart';
import 'moods.dart';

/// An entry or a quick note in a list.
class EntryTile extends StatelessWidget {
  const EntryTile(this.entry, {super.key, required this.onTap});

  final EntryListItem entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isNote = entry.kind == EntryKind.quickNote;
    final title = entry.title.trim();
    final text = entry.excerpt.trim().replaceAll(RegExp(r'\s+'), ' ');
    final when = [
      dayText(context, entry.entryDate),
      if (entry.entryTime case final time?) timeText(context, time),
    ];
    return ListTile(
      onTap: onTap,
      leading: Icon(
        isNote ? Icons.sticky_note_2_outlined : Icons.article_outlined,
        semanticLabel: isNote ? 'Quick note' : 'Entry',
      ),
      title: Text(
        [title, text, 'No text'].firstWhere((words) => words.isNotEmpty),
        maxLines: isNote ? 3 : 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          if (title.isNotEmpty && text.isNotEmpty)
            Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
          Wrap(
            spacing: 12,
            children: [
              Text(when.join(' · ')),
              if (entry.folderName case final folder?)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    FolderIcon(entry.folderColor!, size: 16),
                    Flexible(
                      child: Text(folder, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              for (final tag in entry.tagNames) Text('#$tag'),
            ],
          ),
        ],
      ),
      trailing: switch (entry.mood) {
        final mood? => Icon(mood.icon, semanticLabel: mood.label),
        null => null,
      },
    );
  }
}
