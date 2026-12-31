import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../vault/recovery_code.dart';
import 'action_state.dart';
import 'callout.dart';
import 'narrow_page.dart';
import 'private_text_field.dart';
import 'step_bar.dart';

/// Shows a new recovery code, then asks for three of its words to make sure it
/// was written down.
class RecoveryCodeSteps extends StatefulWidget {
  const RecoveryCodeSteps({
    super.key,
    required this.code,
    this.isSetup = false,
    required this.onConfirmed,
    required this.onBack,
  });

  final RecoveryCode code;

  /// Whether these are the last two of the [setupSteps].
  final bool isSetup;
  final Future<void> Function() onConfirmed;

  /// Leaves without using the code.
  final VoidCallback onBack;

  @override
  State<RecoveryCodeSteps> createState() => _RecoveryCodeStepsState();
}

class _RecoveryCodeStepsState extends State<RecoveryCodeSteps>
    with ActionState {
  /// The places of the words to ask for, from 0, with what was typed for each.
  /// Null while the code is shown.
  Map<int, TextEditingController>? _asked;

  @override
  void dispose() {
    _forgetTyped();
    super.dispose();
  }

  void _forgetTyped() {
    for (final typed in (_asked ?? {}).values) {
      typed.dispose();
    }
  }

  void _askForWords() {
    final places = List.generate(RecoveryCode.wordCount, (place) => place)
      ..shuffle(Random());
    setState(() {
      _asked = {
        for (final place in places.take(3).toList()..sort())
          place: TextEditingController(),
      };
    });
  }

  void _showWords() {
    _forgetTyped();
    setState(() {
      _asked = null;
      problem = null;
    });
  }

  void _check() {
    for (final MapEntry(key: place, value: typed) in _asked!.entries) {
      if (typed.text.trim().toLowerCase() != widget.code.words[place]) {
        setState(() => problem = "Word ${place + 1} isn't right.");
        return;
      }
    }
    run(widget.onConfirmed);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop || busy) return;
      _asked == null ? widget.onBack() : _showWords();
    },
    child: switch (_asked) {
      null => _words(context),
      final asked => _question(asked),
    },
  );

  Widget? _steps(int current) =>
      widget.isSetup ? StepBar(setupSteps, current: current) : null;

  Widget _words(BuildContext context) {
    const half = RecoveryCode.wordCount ~/ 2;
    return NarrowPage(
      key: const ValueKey('words'),
      steps: _steps(1),
      title: 'Write down your recovery code',
      text:
          'These 24 words open your journal if you forget your password. Write '
          'them on paper, in order, and keep them somewhere safe. You only see '
          'them this once.',
      children: [
        Card.outlined(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                for (final start in [0, half])
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        for (var place = start; place < start + half; place++)
                          Text(
                            '${place + 1}. ${widget.code.words[place]}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Callout(
          'If you lose both your password and these words, nobody can read '
          'your journal again. Not even you.',
          icon: Icons.warning_amber,
          isWarning: true,
        ),
        FilledButton(
          onPressed: _askForWords,
          child: const Text("I've written them down"),
        ),
        TextButton(onPressed: widget.onBack, child: const Text('Back')),
      ],
    );
  }

  Widget _question(Map<int, TextEditingController> asked) => NarrowPage(
    key: const ValueKey('question'),
    steps: _steps(2),
    title: 'Check your recovery code',
    text: 'Type these three words from what you wrote down.',
    children: [
      for (final (i, MapEntry(key: place, value: typed))
          in asked.entries.indexed)
        PrivateTextField(
          controller: typed,
          label: 'Word ${place + 1}',
          autofocus: i == 0,
          onDone: i == asked.length - 1 ? _check : null,
        ),
      if (problem case final problem?) ProblemText(problem),
      ActionButton(label: 'Finish', busy: busy, onPressed: _check),
      TextButton(
        onPressed: busy ? null : _showWords,
        child: const Text('Show the words again'),
      ),
    ],
  );
}
