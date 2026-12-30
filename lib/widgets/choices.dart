import 'package:material_ui/material_ui.dart';

import 'touch_feedback.dart';

/// A few things to choose one from, all of them in sight.
class Choices<T extends Object> extends StatelessWidget {
  const Choices({
    super.key,
    required this.choices,
    required this.chosen,
    required this.onChosen,
  });

  /// What each of them is called.
  final Map<T, String> choices;
  final T chosen;
  final ValueChanged<T> onChosen;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    segments: [
      for (final MapEntry(key: choice, value: name) in choices.entries)
        ButtonSegment(value: choice, label: Text(name)),
    ],
    // In large letters they don't fit next to each other.
    direction: MediaQuery.textScalerOf(context).scale(1) > 1.3
        ? Axis.vertical
        : Axis.horizontal,
    selected: {chosen},
    onSelectionChanged: (choice) {
      selectionFeedback(context);
      onChosen(choice.single);
    },
  );
}
