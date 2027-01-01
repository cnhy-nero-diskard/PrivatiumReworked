import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import 'action_state.dart';
import 'empty_message.dart';
import 'group.dart';
import 'journal_theme.dart';
import 'one_line.dart';

/// The layout of the pages with folders and tags.
class NamedListPage extends StatelessWidget {
  const NamedListPage({
    super.key,
    required this.title,
    required this.problem,
    required this.addLabel,
    required this.onAdd,
    required this.child,
  });

  final String title;
  final String? problem;
  final String addLabel;
  final VoidCallback onAdd;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: OneLine(title)),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: onAdd,
      icon: const Icon(Icons.add),
      label: Text(addLabel),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: PageWidth.list),
        child: Column(
          children: [
            if (problem case final problem?)
              Padding(
                padding: const EdgeInsets.all(16),
                child: ProblemText(problem),
              ),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}

/// The folders or tags themselves, or that they are [empty] and what their
/// [purpose] is.
class NamedList extends StatelessWidget {
  const NamedList({
    super.key,
    required this.icon,
    required this.empty,
    required this.purpose,
    required this.children,
  });

  final Widget icon;
  final String empty;
  final String purpose;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => children.isEmpty
      ? Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Gap.large,
              Gap.large,
              Gap.large,
              _underButton,
            ),
            child: EmptyMessage(icon: icon, title: empty, text: purpose),
          ),
        )
      : ListView.builder(
          padding: const EdgeInsets.fromLTRB(
            Gap.medium,
            Gap.small,
            Gap.medium,
            _underButton,
          ),
          itemCount: children.length,
          itemBuilder: (context, place) => GroupRow(
            place: place,
            count: children.length,
            child: children[place],
          ),
        );

  /// The last one can be scrolled out from under the button.
  static const double _underButton = 88;
}

/// One folder or tag. Pressing it changes it.
class NamedTile extends StatelessWidget {
  const NamedTile({
    super.key,
    required this.icon,
    required this.name,
    required this.count,
    required this.onChange,
    required this.onDelete,
  });

  final Widget icon;
  final String name;
  final int count;
  final VoidCallback onChange;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: icon,
    title: Text(name),
    subtitle: Text(countOfEntries(count)),
    onTap: onChange,
    trailing: IconButton(
      tooltip: 'Delete $name',
      icon: const Icon(Icons.delete_outline),
      onPressed: onDelete,
    ),
  );
}

/// How many entries there are, in words. Quick notes are entries too, unless
/// there is only one [kind] of them.
String countOfEntries(int count, [EntryKind? kind]) =>
    '${count == 0 ? 'No' : count} ${_entriesWord(count, kind)}';

/// The same with a number in any case, for the middle of a sentence.
String numberOfEntries(int count, [EntryKind? kind]) =>
    '$count ${_entriesWord(count, kind)}';

String _entriesWord(int count, EntryKind? kind) => switch (kind) {
  EntryKind.quickNote => count == 1 ? 'quick note' : 'quick notes',
  EntryKind.entry || null => count == 1 ? 'entry' : 'entries',
};
