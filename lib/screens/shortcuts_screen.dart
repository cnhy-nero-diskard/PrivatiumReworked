import 'package:material_ui/material_ui.dart';

import '../widgets/journal_theme.dart';
import '../widgets/list_page.dart';
import '../widgets/page_keys.dart';
import '../widgets/section.dart';
import '../widgets/shortcuts.dart';

/// What can be done with the keyboard, on a device that has one.
class ShortcutsScreen extends StatelessWidget {
  const ShortcutsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListPage(
    title: 'Keyboard shortcuts',
    children: [
      for (final MapEntry(key: title, value: all) in shortcuts.entries)
        Section(
          title: title,
          children: [for (final shortcut in all) _Line(shortcut)],
        ),
    ],
  );
}

class _Line extends StatelessWidget {
  const _Line(this.shortcut);

  final Shortcut shortcut;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      spacing: Gap.medium,
      children: [
        Expanded(child: Text(shortcut.name)),
        // Below each other when the text is large.
        Flexible(
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Gap.small,
            runSpacing: Gap.tiny,
            children: [
              for (final (place, keys) in shortcut.keys.indexed) ...[
                if (place > 0) const Text('or'),
                _Keys(keysText(keys)),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Looks like a key on a keyboard.
class _Keys extends StatelessWidget {
  const _Keys(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Gap.small,
          vertical: Gap.tiny,
        ),
        child: Text(text, style: Theme.of(context).textTheme.labelLarge),
      ),
    );
  }
}
