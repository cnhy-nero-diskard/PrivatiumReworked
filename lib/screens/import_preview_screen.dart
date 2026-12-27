import 'package:material_ui/material_ui.dart';

import '../data/imported.dart';
import '../data/journal.dart';
import '../widgets/action_state.dart';
import '../widgets/dates.dart';
import '../widgets/folder_colors.dart';
import '../widgets/named_list.dart';
import '../widgets/page_keys.dart';

/// What an import has found, before any of it is added. After that, it says what
/// was.
class ImportPreviewScreen extends StatefulWidget {
  const ImportPreviewScreen._(this.journal, this.imported, this.entries);

  final Journal journal;
  final ImportedJournal imported;

  /// Those that would be added.
  final List<ImportedEntry> entries;

  static void open(
    BuildContext context,
    Journal journal,
    ImportedJournal imported,
    List<ImportedEntry> entries,
  ) => openPage(context, ImportPreviewScreen._(journal, imported, entries));

  @override
  State<ImportPreviewScreen> createState() => _ImportPreviewScreenState();
}

class _ImportPreviewScreenState extends State<ImportPreviewScreen>
    with ActionState {
  /// How many entries were added, once they were.
  int? _added;

  void _add() => run(() async {
    final added = await widget.journal.addImported(
      widget.imported,
      colors: [...folderColors.values],
    );
    if (!mounted) return;
    // It was still written down that all of them are there.
    if (widget.entries.isEmpty) return _finish();
    setState(() => _added = added);
  });

  /// Back to the journal, to see them.
  void _finish() => Navigator.of(context).popUntil((route) => route.isFirst);

  @override
  Widget build(BuildContext context) {
    final leftOut = widget.imported.leftOut;
    final isDone = _added != null || widget.entries.isEmpty;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Import')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    // A great many can be left out.
                    itemCount: 1 + leftOut.length,
                    itemBuilder: (context, at) => at == 0
                        ? _summary(context)
                        : ListTile(
                            title: Text(leftOut[at - 1].place),
                            subtitle: Text(leftOut[at - 1].reason),
                          ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        if (problem case final problem?) ProblemText(problem),
                        ActionButton(
                          label: isDone
                              ? 'Done'
                              : 'Add ${countOfEntries(widget.entries.length)}',
                          busy: busy,
                          onPressed: _added == null ? _add : _finish,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// How many of each there are, with a reason for those that aren't added.
  Widget _summary(BuildContext context) {
    final entries = widget.entries;
    final imported = widget.imported;
    final days = [for (final entry in entries) entry.day]..sort();
    final timeless = entries.where((entry) => entry.wasFromDiaro).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _added != null
                  ? 'All done'
                  : entries.isEmpty
                  ? 'Nothing new'
                  : 'Add these entries?',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ),
        _Count(
          _added ?? entries.length,
          title: _added == null ? 'To add' : 'Added',
          text: days.isEmpty
              ? null
              : 'From ${shortDayText(context, days.first)} to '
                    '${shortDayText(context, days.last)}',
        ),
        if (timeless > 0 && _added == null)
          _Count(
            timeless,
            title: 'Without a time',
            text:
                'They seem to be from Diaro, and the old Privatium lost it. If '
                'you have a file from there, import that first.',
          ),
        _Count(
          imported.entries.length - entries.length,
          title: 'Skipped',
          text: 'In your journal already, or imported before',
        ),
        _Count(
          imported.leftOut.length,
          title: 'Left out',
          text: imported.leftOut.isEmpty
              ? null
              : 'Listed below, with the reason',
        ),
        if (imported.fileCount > 0)
          _Count(
            imported.fileCount,
            title: 'Photos and other files',
            text: 'Not imported, so keep the backup for them',
          ),
        if (imported.leftOut.isNotEmpty) const Divider(),
      ],
    );
  }
}

/// A number, and what it is of.
class _Count extends StatelessWidget {
  const _Count(this.count, {required this.title, required this.text});

  final int count;
  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    subtitle: text == null ? null : Text(text!),
    trailing: Text('$count', style: Theme.of(context).textTheme.titleLarge),
  );
}
