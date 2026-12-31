import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';

/// The pages of setting up a journal.
const setupSteps = ['Password', 'Recovery code', 'Three words'];

/// The pages of an import, whatever it is from.
const importSteps = ['Source', 'Review', 'Done'];

/// How far someone is with something that takes a few pages, in words and as a
/// line that fills up.
class StepBar extends StatelessWidget {
  const StepBar(this.names, {super.key, required this.current});

  /// What each step is called.
  final List<String> names;

  /// The place of the one on screen, from 0.
  final int current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Gap.small,
      children: [
        Row(
          spacing: Gap.small,
          children: [
            for (var step = 0; step < names.length; step++)
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: step <= current ? colors.primary : colors.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        ),
        Text(
          'Step ${current + 1} of ${names.length}: ${names[current]}',
          style: theme.textTheme.labelLarge!.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
