import 'package:material_ui/material_ui.dart';

import '../data/journal.dart';
import '../data/journal_database.dart';
import '../widgets/action_state.dart';
import '../widgets/dialogs.dart';
import '../widgets/named_list.dart';
import '../widgets/watched.dart';

/// Every tag with its entries counted, to add, rename and delete them.
class TagsScreen extends StatefulWidget {
  const TagsScreen({super.key, required this.journal});

  final Journal journal;

  @override
  State<TagsScreen> createState() => _TagsScreenState();
}

class _TagsScreenState extends State<TagsScreen> with ActionState {
  late final _tags = widget.journal.watchTags();

  Future<void> _add() => showDialog<void>(
    context: context,
    builder: (_) => NameDialog(
      title: 'New tag',
      onSave: (name, _) => widget.journal.tagNamed(name),
    ),
  );

  Future<void> _rename(TagRow tag) => showDialog<void>(
    context: context,
    builder: (_) => NameDialog(
      title: 'Rename tag',
      name: tag.name,
      onSave: (name, _) => widget.journal.renameTag(tag.id, name),
    ),
  );

  Future<void> _delete(TagWithCount item) async {
    final sure = await confirm(
      context,
      title: 'Delete the tag “${item.tag.name}”?',
      text: item.entryCount == 0
          ? null
          : 'It will be taken off ${countOfEntries(item.entryCount)}, which stay in '
                'your journal.',
      yes: 'Delete',
      isDestructive: true,
    );
    if (sure) await run(() => widget.journal.deleteTag(item.tag.id));
  }

  @override
  Widget build(BuildContext context) => NamedListPage(
    title: 'Tags',
    problem: problem,
    addLabel: 'New tag',
    onAdd: _add,
    child: Watched(
      _tags,
      builder: (context, tags) => NamedList(
        empty: 'No tags yet. You can also add them while you write.',
        children: [
          for (final item in tags)
            NamedTile(
              icon: const Icon(Icons.label_outline),
              name: item.tag.name,
              count: item.entryCount,
              onChange: () => _rename(item.tag),
              onDelete: () => _delete(item),
            ),
        ],
      ),
    ),
  );
}
