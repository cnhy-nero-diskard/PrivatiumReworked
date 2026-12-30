import 'package:material_ui/material_ui.dart';

import '../appearance/appearance.dart';
import '../appearance/appearance_settings.dart';
import '../widgets/action_state.dart';
import '../widgets/choices.dart';
import '../widgets/journal_theme.dart';
import '../widgets/section.dart';

/// How the journal looks on this device. Every choice shows at once, here and on
/// all other pages.
class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({super.key, required this.appearance});

  final AppearanceSettings appearance;

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> with ActionState {
  Future<void> _choose(Appearance next) =>
      attempt(() => widget.appearance.change(next));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Appearance')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: PageWidth.list),
        child: ListenableBuilder(
          listenable: widget.appearance,
          builder: (context, _) {
            final now = widget.appearance.value;
            return ListView(
              padding: const EdgeInsets.only(bottom: Gap.medium),
              children: [
                // Above the choices, so that it can't be out of sight.
                if (problem case final problem?)
                  Padding(
                    padding: const EdgeInsets.all(Gap.medium),
                    child: ProblemText(
                      "That wasn't saved, so the last choice is back. $problem",
                    ),
                  ),
                Section(
                  title: 'Theme',
                  children: [
                    Choices(
                      choices: const {
                        ThemeMode.system: 'System',
                        ThemeMode.light: 'Light',
                        ThemeMode.dark: 'Dark',
                      },
                      chosen: now.theme,
                      onChosen: (theme) => _choose(now.copyWith(theme: theme)),
                    ),
                  ],
                ),
                Section(
                  title: 'Font of entries',
                  children: [
                    Choices(
                      choices: const {
                        ReadingFont.serif: 'Serif',
                        ReadingFont.sansSerif: 'Sans serif',
                      },
                      chosen: now.font,
                      onChosen: (font) => _choose(now.copyWith(font: font)),
                    ),
                  ],
                ),
                Section(
                  title: 'Text size of entries',
                  children: [
                    _SizeSlider(
                      size: now.size,
                      onChanged: (size) => _choose(now.copyWith(size: size)),
                    ),
                  ],
                ),
                const Section(title: 'Sample', children: [_Sample()]),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _SizeSlider extends StatelessWidget {
  const _SizeSlider({required this.size, required this.onChanged});

  final ReadingSize size;
  final ValueChanged<ReadingSize> onChanged;

  static String _name(ReadingSize size) => switch (size) {
    ReadingSize.small => 'Small',
    ReadingSize.standard => 'Standard',
    ReadingSize.large => 'Large',
    ReadingSize.larger => 'Larger',
    ReadingSize.largest => 'Largest',
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // The slider says it to screen readers.
      ExcludeSemantics(child: Text(_name(size))),
      MergeSemantics(
        child: Semantics(
          label: 'Text size of entries',
          child: Slider(
            value: size.index.toDouble(),
            max: ReadingSize.values.length - 1,
            divisions: ReadingSize.values.length - 1,
            semanticFormatterCallback: (value) =>
                _name(ReadingSize.values[value.round()]),
            onChanged: (value) {
              final next = ReadingSize.values[value.round()];
              if (next != size) onChanged(next);
            },
          ),
        ),
      ),
    ],
  );
}

/// What an entry and a quick note look like now. The words are made up, so that
/// nobody's own are on this page.
class _Sample extends StatelessWidget {
  const _Sample();

  @override
  Widget build(BuildContext context) {
    final style = JournalStyle.of(context);
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Gap.small,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Gap.medium),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Gap.small,
              children: [
                Text('A walk along the river', style: style.title),
                Text.rich(
                  const TextSpan(
                    children: [
                      TextSpan(text: 'The water was '),
                      TextSpan(
                        text: 'much higher',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      TextSpan(text: ' than last week, and we '),
                      TextSpan(
                        text: 'almost',
                        style: TextStyle(fontStyle: FontStyle.italic),
                      ),
                      TextSpan(text: ' turned back at the old bridge.'),
                    ],
                  ),
                  style: style.prose,
                ),
                Text('For next time', style: style.heading(21)),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'The code for the gate is '),
                      TextSpan(text: '2580', style: style.code),
                      const TextSpan(text: '.'),
                    ],
                  ),
                  style: style.prose,
                ),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: style.note,
            border: Border(left: BorderSide(color: style.noteEdge, width: 4)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Gap.medium),
            child: Row(
              spacing: Gap.small,
              children: [
                Icon(
                  Icons.sticky_note_2_outlined,
                  color: style.noteEdge,
                  semanticLabel: 'Quick note',
                ),
                const Expanded(child: Text('Return the library books')),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
