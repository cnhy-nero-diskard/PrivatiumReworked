import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';

/// The heading of a part of a page. Screen readers can jump to it.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    // By itself, or all that comes below it would be read as the heading.
    container: true,
    header: true,
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );
}

/// A part of a page, with a [title] above it.
class Section extends StatelessWidget {
  const Section({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: Gap.medium,
      vertical: Gap.small,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Gap.small,
      children: [SectionTitle(title), ...children],
    ),
  );
}
