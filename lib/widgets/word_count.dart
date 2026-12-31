import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/reading_time.dart';
import 'rich_text.dart';

/// How many words and characters the text of an entry has, and about how long it
/// takes to read. All of it is worked out here on the device.
class WordCount extends StatefulWidget {
  const WordCount({super.key, required this.controller});

  final RichTextController controller;

  @override
  State<WordCount> createState() => _WordCountState();
}

class _WordCountState extends State<WordCount> {
  /// How long nobody has to type before it counts again.
  static const _pause = Duration(milliseconds: 300);

  late ReadingTime _time = _count();
  late final StreamSubscription<Object?> _changes;
  Timer? _countSoon;

  @override
  void initState() {
    super.initState();
    _changes = widget.controller.changes.listen((_) {
      _countSoon?.cancel();
      _countSoon = Timer(_pause, () => setState(() => _time = _count()));
    });
  }

  @override
  void dispose() {
    _changes.cancel();
    _countSoon?.cancel();
    super.dispose();
  }

  ReadingTime _count() => ReadingTime.of(widget.controller.words);

  @override
  Widget build(BuildContext context) {
    final ReadingTime(:words, :characters, :minutes) = _time;
    // Or a screen reader takes it for the name of the whole page.
    return Semantics(
      container: true,
      child: Text(
        [
          words == 1 ? '1 word' : '$words words',
          characters == 1 ? '1 character' : '$characters characters',
          if (minutes > 0) 'about $minutes min to read',
        ].join(' · '),
        style: Theme.of(context).textTheme.labelMedium!
            .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}
