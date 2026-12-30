import 'package:material_ui/material_ui.dart';

import 'action_state.dart';
import 'journal_theme.dart';

/// Why something isn't saved, next to where it is written. It is always in view,
/// however far that is scrolled.
class SaveProblem extends StatelessWidget {
  const SaveProblem(this.problem, {super.key, required this.onRetry});

  final String problem;

  /// Null if trying again is no use, or already going on.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.errorContainer,
    child: SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.medium,
        vertical: Gap.small,
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Gap.small,
        children: [
          ProblemText(problem),
          if (onRetry case final onRetry?)
            TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}
