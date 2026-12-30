import 'package:material_ui/material_ui.dart';

import 'action_state.dart';
import 'journal_theme.dart';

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
    appBar: AppBar(title: Text(title)),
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

/// The folders or tags themselves, or [empty] if there are none.
class NamedList extends StatelessWidget {
  const NamedList({super.key, required this.empty, required this.children});

  final String empty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => children.isEmpty
      ? Padding(
          padding: const EdgeInsets.all(48),
          child: Text(empty, textAlign: TextAlign.center),
        )
      : ListView(
          // The last one can be scrolled out from under the button.
          padding: const EdgeInsets.only(bottom: 88),
          children: children,
        );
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

/// How many entries there are, in words.
String countOfEntries(int count) => switch (count) {
  0 => 'No entries',
  1 => '1 entry',
  _ => '$count entries',
};
