import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';

/// Why there is nothing to see here, and what to do about it. Screen readers say
/// it when it comes up.
class EmptyMessage extends StatelessWidget {
  const EmptyMessage({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    this.isProblem = false,
    this.progress,
    this.actions = const [],
  });

  /// A picture for it, which says nothing that the [title] doesn't.
  final Widget icon;
  final String title;
  final String? text;

  /// Whether something went wrong, which isn't the same as there being nothing.
  final bool isProblem;

  /// How far something is that may bring more.
  final Widget? progress;

  /// What can be done, the most likely first.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final faint = isProblem ? colors.error : colors.onSurfaceVariant;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: PageWidth.form),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: Gap.small,
        children: [
          IconTheme.merge(
            data: IconThemeData(size: 40, color: faint),
            child: icon,
          ),
          Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              spacing: Gap.small,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                if (text case final text?)
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium!.copyWith(color: faint),
                  ),
              ],
            ),
          ),
          if (progress case final progress?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Gap.small),
              child: SizedBox(width: 240, child: progress),
            ),
          if (actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Gap.small),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Gap.small,
                runSpacing: Gap.small,
                children: actions,
              ),
            ),
        ],
      ),
    );
  }
}
