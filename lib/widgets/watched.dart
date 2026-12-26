import 'package:material_ui/material_ui.dart';

import 'action_state.dart';

/// Shows a list from the journal, again after each change.
class Watched<T> extends StatelessWidget {
  const Watched(this.list, {super.key, required this.builder});

  /// Kept by whoever shows this, as each new stream asks the journal again.
  final Stream<List<T>> list;
  final Widget Function(BuildContext context, List<T> list) builder;

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: list,
    builder: (context, latest) => switch (latest) {
      AsyncSnapshot(:final data?) => builder(context, data),
      AsyncSnapshot(:final error?, :final stackTrace) => Padding(
        padding: const EdgeInsets.all(24),
        child: ProblemText(
          explain(error, stackTrace ?? StackTrace.empty) ?? '',
        ),
      ),
      // It takes a few milliseconds, too short for anything that moves.
      _ => const SizedBox.shrink(),
    },
  );
}
