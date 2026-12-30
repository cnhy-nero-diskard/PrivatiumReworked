import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import 'touch_feedback.dart';

/// What a mood is called and looks like.
extension MoodLook on Mood {
  String get label => switch (this) {
    Mood.verySad => 'Very sad',
    Mood.sad => 'Sad',
    Mood.neutral => 'Neutral',
    Mood.happy => 'Happy',
    Mood.veryHappy => 'Very happy',
  };

  IconData get icon => switch (this) {
    Mood.verySad => Icons.sentiment_very_dissatisfied,
    Mood.sad => Icons.sentiment_dissatisfied,
    Mood.neutral => Icons.sentiment_neutral,
    Mood.happy => Icons.sentiment_satisfied,
    Mood.veryHappy => Icons.sentiment_very_satisfied,
  };
}

/// The five moods in a row. Pressing the chosen one again takes it away.
class MoodPicker extends StatelessWidget {
  const MoodPicker({super.key, required this.mood, required this.onChanged});

  final Mood? mood;
  final ValueChanged<Mood?> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final each in Mood.values)
        IconButton(
          tooltip: each.label,
          icon: Icon(each.icon),
          isSelected: each == mood,
          onPressed: () {
            selectionFeedback(context);
            onChanged(each == mood ? null : each);
          },
        ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          mood?.label ?? 'Mood',
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    ],
  );
}
