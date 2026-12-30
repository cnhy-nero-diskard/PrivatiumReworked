import 'package:material_ui/material_ui.dart';

import '../data/journal.dart';
import '../data/journal_database.dart';
import '../widgets/action_state.dart';
import '../widgets/dialogs.dart';
import '../widgets/folder_colors.dart';
import '../widgets/named_list.dart';
import '../widgets/watched.dart';

/// Asks for a new folder, and returns its id unless it is cancelled.
Future<String?> askForFolder(BuildContext context, Journal journal) async {
  String? id;
  await showDialog<void>(
    context: context,
    builder: (_) => NameDialog(
      title: 'New folder',
      color: folderColors.values.first,
      onSave: (name, color) async =>
          id = await journal.createFolder(name: name, color: color!),
    ),
  );
  return id;
}

/// Every folder with its entries counted, to add, change and delete them.
class FoldersScreen extends StatefulWidget {
  const FoldersScreen({super.key, required this.journal});

  final Journal journal;

  @override
  State<FoldersScreen> createState() => _FoldersScreenState();
}

class _FoldersScreenState extends State<FoldersScreen> with ActionState {
  late final _folders = widget.journal.watchFolders();

  Future<void> _change(FolderRow folder) => showDialog<void>(
    context: context,
    builder: (_) => NameDialog(
      title: 'Change folder',
      name: folder.name,
      color: folder.color,
      onSave: (name, color) =>
          widget.journal.changeFolder(folder.id, name: name, color: color!),
    ),
  );

  Future<void> _delete(FolderWithCount item) async {
    final sure = await confirm(
      context,
      title: 'Delete the folder “${item.folder.name}”?',
      text: item.entryCount == 0
          ? null
          : 'Its ${countOfEntries(item.entryCount)} will stay in your journal, '
                'without a folder.',
      yes: 'Delete',
      isDestructive: true,
    );
    if (sure) await run(() => widget.journal.deleteFolder(item.folder.id));
  }

  @override
  Widget build(BuildContext context) => NamedListPage(
    title: 'Folders',
    problem: problem,
    addLabel: 'New folder',
    onAdd: () => askForFolder(context, widget.journal),
    child: Watched(
      _folders,
      builder: (context, folders) => NamedList(
        empty: 'No folders yet. An entry can be in one of them.',
        children: [
          for (final item in folders)
            NamedTile(
              icon: FolderIcon(item.folder.color),
              name: item.folder.name,
              count: item.entryCount,
              onChange: () => _change(item.folder),
              onDelete: () => _delete(item),
            ),
        ],
      ),
    ),
  );
}
