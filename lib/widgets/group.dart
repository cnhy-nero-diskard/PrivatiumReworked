import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';
import 'section.dart';

/// Rows that belong together, on paper of their own, with a [title] above them.
class Group extends StatelessWidget {
  const Group({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Gap.medium,
      Gap.small,
      Gap.medium,
      Gap.medium,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupTitle(title),
        for (final (place, child) in children.indexed)
          GroupRow(place: place, count: children.length, child: child),
      ],
    ),
  );
}

/// The [title] of a [Group], for a page that lists its rows itself.
class GroupTitle extends StatelessWidget {
  const GroupTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: Gap.medium, bottom: Gap.small),
    child: SectionTitle(title),
  );
}

/// One row of a [Group]. A page with a great many of them puts each in here
/// itself, so that only those in view have to be there.
class GroupRow extends StatelessWidget {
  const GroupRow({
    super.key,
    required this.place,
    required this.count,
    required this.child,
  });

  /// Which of the rows this is, from 0, and how many there are.
  final int place;
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const round = Radius.circular(12);
    final isLast = place == count - 1;
    return Material(
      color: colors.surfaceContainer,
      borderRadius: BorderRadius.vertical(
        top: place == 0 ? round : Radius.zero,
        bottom: isLast ? round : Radius.zero,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child,
          if (!isLast)
            Divider(
              height: 1,
              indent: Gap.medium,
              color: colors.outlineVariant,
            ),
        ],
      ),
    );
  }
}

/// A row that opens a page.
class OpenRow extends StatelessWidget {
  const OpenRow({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    required this.onOpen,
  });

  final IconData icon;
  final String title;

  /// What it is for, or how it is set now.
  final String? text;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: switch (text) {
      null => null,
      final text => Text(text),
    },
    trailing: const Icon(Icons.chevron_right),
    onTap: onOpen,
  );
}
