import 'package:material_ui/material_ui.dart';

import '../data/journal.dart';
import '../imports/diaro_file.dart';
import '../imports/import_file.dart';
import '../widgets/action_state.dart';
import '../widgets/narrow_page.dart';
import '../widgets/one_line.dart';
import '../widgets/step_bar.dart';
import 'import_preview_screen.dart';

/// Asks for a file from Diaro, and shows what is in it.
class ImportDiaroScreen extends StatefulWidget {
  const ImportDiaroScreen({super.key, required this.journal});

  final Journal journal;

  @override
  State<ImportDiaroScreen> createState() => _ImportDiaroScreenState();
}

class _ImportDiaroScreenState extends State<ImportDiaroScreen>
    with ActionState {
  @override
  void dispose() {
    // Someone can still be choosing when the journal locks, and a large file can
    // still be read when they leave.
    ImportFile.cancel();
    super.dispose();
  }

  void _choose() => run(() async {
    final file = await ImportFile.choose();
    if (file == null) return;
    try {
      final imported = await readDiaroFile(file);
      if (!mounted) return;
      final plan = await widget.journal.planImport(imported);
      if (mounted) {
        ImportPreviewScreen.open(context, widget.journal, imported, plan);
      }
    } finally {
      await file.close();
    }
  });

  @override
  Widget build(BuildContext context) => NarrowPage(
    appBar: AppBar(title: const OneLine('Import from Diaro')),
    steps: const StepBar(importSteps, current: 0),
    text:
        'In Diaro, go to Settings, Data, Backup & restore. Press + and choose '
        "“Create backup file”, which is the one that isn't encrypted. Then "
        'choose that file here.\n\n'
        'A CSV file from Diaro works too.',
    children: [
      if (problem case final problem?) ProblemText(problem),
      ActionButton(label: 'Choose a file', busy: busy, onPressed: _choose),
    ],
  );
}
