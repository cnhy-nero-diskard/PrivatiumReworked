import 'package:material_ui/material_ui.dart';

import '../data/imported.dart';
import '../data/journal.dart';
import '../widgets/action_state.dart';
import '../widgets/dates.dart';
import '../widgets/folder_colors.dart';
import '../widgets/group.dart';
import '../widgets/journal_theme.dart';
import '../widgets/named_list.dart';
import '../widgets/one_line.dart';
import '../widgets/page_keys.dart';
import '../widgets/status_card.dart';
import '../widgets/step_bar.dart';

/// What an import has found, before any of it is added. After that, it says what
/// was.
class ImportPreviewScreen extends StatefulWidget {
  const ImportPreviewScreen._(this.journal, this.imported, this.plan);

  final Journal journal;
  final ImportedJournal imported;

  /// What would be done, as the journal was when the page was opened.
  final ImportPlan plan;

  static void open(
    BuildContext context,
    Journal journal,
    ImportedJournal imported,
    ImportPlan plan,
  ) => openPage(context, ImportPreviewScreen._(journal, imported, plan));

  @override
  State<ImportPreviewScreen> createState() => _ImportPreviewScreenState();
}

class _ImportPreviewScreenState extends State<ImportPreviewScreen>
    with ActionState {
  /// What is on the page, which is all that anyone can agree to.
  late ImportPlan _plan = widget.plan;

  /// Those to add although they may be there already.
  final _chosen = <ImportedEntry>{};

  /// Whether the journal has changed while this was on the screen, so that
  /// [_plan] isn't what it was.
  bool _hasChanged = false;

  /// What was added, once it was.
  List<ImportedEntry>? _added;

  /// Those that the button adds.
  int get _count => _plan.missing.length + _chosen.length;

  void _add() => run(() async {
    final (:plan, :added) = await widget.journal.addImported(
      widget.imported,
      agreed: _plan,
      chosen: {..._chosen},
      colors: [...folderColors.values],
    );
    if (!mounted) return;
    if (added == null) {
      // Such as when a sync has just deleted what was the same.
      return setState(() {
        _plan = plan;
        _chosen.retainAll([for (final each in plan.unsure) each.entry]);
        _hasChanged = true;
      });
    }
    // It was still written down that all of them are there.
    if (added.isEmpty) return _finish();
    setState(() => _added = added);
  });

  void _choose(ImportedEntry entry, bool isChosen) =>
      setState(() => isChosen ? _chosen.add(entry) : _chosen.remove(entry));

  /// Back to the journal, to see them.
  void _finish() => Navigator.of(context).popUntil((route) => route.isFirst);

  @override
  Widget build(BuildContext context) {
    final leftOut = widget.imported.leftOut;
    // There is nothing more to choose after that.
    final unsure = _added == null ? _plan.unsure : const <UnsureEntry>[];
    final isDone = _added != null || _count == 0;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const OneLine('Import')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: PageWidth.list),
            child: Column(
              children: [
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(child: _summary(context)),
                      _rows(
                        'Not sure',
                        unsure.length,
                        (at) => _choice(context, unsure[at]),
                      ),
                      _rows(
                        'Left out',
                        leftOut.length,
                        (at) => ListTile(
                          title: Text(leftOut[at].place),
                          subtitle: Text(leftOut[at].reason),
                        ),
                      ),
                    ],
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
                              : 'Add ${countOfEntries(_count)}',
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

  /// A group of rows. There can be a great many, so only those in view are made.
  Widget _rows(String title, int count, Widget Function(int at) row) =>
      SliverPadding(
        padding: count == 0
            ? EdgeInsets.zero
            : const EdgeInsets.fromLTRB(16, 8, 16, 16),
        sliver: SliverList.builder(
          itemCount: count == 0 ? 0 : count + 1,
          itemBuilder: (context, at) => at == 0
              ? GroupTitle(title)
              : GroupRow(place: at - 1, count: count, child: row(at - 1)),
        ),
      );

  /// One that may be in the journal already, to decide about.
  Widget _choice(BuildContext context, UnsureEntry unsure) {
    final (:entry, :reason) = unsure;
    final words = entry.title.isEmpty ? entry.text : entry.title;
    final about = [
      if (entry.place.isNotEmpty) entry.place,
      shortDayText(context, entry.day),
      if (entry.time case final time?) timeText(context, time),
      ?entry.folder,
      for (final tag in entry.tags) '#$tag',
    ].join(' · ');
    return CheckboxListTile(
      value: _chosen.contains(entry),
      onChanged: busy ? null : (value) => _choose(entry, value!),
      title: Text(
        words.isEmpty ? 'Without words' : words,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text('$about\n$reason'),
    );
  }

  /// How many of each there are, with a reason for those that aren't added.
  Widget _summary(BuildContext context) {
    final imported = widget.imported;
    final added = _added;
    final entries = added ?? [..._plan.missing, ..._chosen];
    final unsure = _plan.unsure.length;
    final undecided = unsure - _chosen.length;
    // A file can have the same row twice. It is checked once, so the other
    // copies are neither in the journal nor imported before.
    final counted = {
      for (final entry in imported.entries) entry.fullRef ?? entry.ref,
    }.length;
    final repeated = imported.entries.length - counted;
    final days = [for (final entry in entries) entry.day]..sort();
    final timeless = entries.where((entry) => entry.wasFromDiaro).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              StepBar(importSteps, current: added == null ? 1 : 2),
              if (added != null)
                const StatusCard(
                  status: Status.done,
                  icon: Icons.check_circle_outline,
                  title: 'All done',
                  margin: EdgeInsets.zero,
                  children: [
                    Text('They are in your journal now, each on its own day.'),
                  ],
                )
              else
                _question(context, isEmpty: entries.isEmpty),
            ],
          ),
        ),
        Group(
          title: 'What there is',
          children: [
            _Count(
              entries.length,
              title: added == null ? 'To add' : 'Added',
              text: switch (days) {
                [] => null,
                [final first, ..., final last] when first != last =>
                  'From ${shortDayText(context, first)} to '
                      '${shortDayText(context, last)}',
                [final day, ...] => 'On ${shortDayText(context, day)}',
              },
            ),
            if (unsure > 0 && (added == null || undecided > 0))
              _Count(
                undecided,
                title: 'Not sure',
                text: added == null
                    ? 'They may be in your journal already. Choose those below '
                          'that you want to add.'
                    : 'You did not choose these, so they were not added. '
                          'They may be in your journal already.',
              ),
            if (timeless > 0 && added == null)
              _Count(
                timeless,
                title: 'Without a time',
                text:
                    'They seem to be from Diaro, and the old Privatium lost '
                    'it. If you have a file from there, import that first.',
              ),
            if (repeated > 0)
              _Count(
                repeated,
                title: 'Repeated in the file',
                text:
                    'Extra copies of the same row are ignored. Each distinct '
                    'row is checked once.',
              ),
            _Count(
              counted - entries.length - undecided,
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
          ],
        ),
      ],
    );
  }

  /// What the button at the bottom would do.
  Widget _question(BuildContext context, {required bool isEmpty}) => Semantics(
    container: true,
    liveRegion: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(
          isEmpty ? 'Nothing new' : 'Add these entries?',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        if (_hasChanged)
          const Text(
            'Your journal has changed in the meantime, and nothing was added '
            'yet. Look at this again.',
          ),
        if (_chosen.isNotEmpty)
          const Text(
            'What you chose under “Not sure” may be in your journal already, '
            'so you could get it twice.',
          )
        else if (!isEmpty && !_hasChanged)
          const Text('None of this is in your journal yet.'),
      ],
    ),
  );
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
