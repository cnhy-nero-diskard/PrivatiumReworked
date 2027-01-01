import 'package:material_ui/material_ui.dart';

import '../data/imported.dart';
import '../data/journal.dart';
import '../imports/old_privatium.dart';
import '../imports/supabase.dart';
import '../widgets/action_state.dart';
import '../widgets/narrow_page.dart';
import '../widgets/one_line.dart';
import '../widgets/private_text_field.dart';
import '../widgets/progress.dart';
import '../widgets/screen.dart';
import '../widgets/status_card.dart';
import '../widgets/step_bar.dart';
import 'import_preview_screen.dart';

/// Asks where the journal of the old Privatium is and what opens it, and shows
/// what is in there. None of what is typed here is ever saved.
class ImportOldScreen extends StatefulWidget {
  const ImportOldScreen({super.key, required this.journal});

  final Journal journal;

  @override
  State<ImportOldScreen> createState() => _ImportOldScreenState();
}

class _ImportOldScreenState extends State<ImportOldScreen> with ActionState {
  final _address = TextEditingController();
  final _key = TextEditingController();
  final _password = TextEditingController();

  /// What is being read, and how far that is once its texts are being opened.
  OldPrivatium? _old;
  ({int done, int all})? _progress;

  @override
  void dispose() {
    _old?.stop();
    _address.dispose();
    _key.dispose();
    _password.dispose();
    super.dispose();
  }

  void _read() => run(() async {
    final address = SupabaseReader.addressIn(_address.text);
    if (address == null) {
      throw const ImportException(
        "That isn't the address of a project. It looks like "
        'https://abcd.supabase.co.',
      );
    }
    final old = OldPrivatium(
      SupabaseReader(address, _key.text),
      password: _password.text,
    );
    _old = old;
    // The keyboard of a phone would cover how far it is.
    FocusManager.instance.primaryFocus?.unfocus();
    await keepScreenOn(true);
    try {
      final imported = await old.read(
        onProgress: (done, all) {
          if (mounted) setState(() => _progress = (done: done, all: all));
        },
      );
      if (!mounted) return;
      final plan = await widget.journal.planImport(imported);
      if (mounted) {
        ImportPreviewScreen.open(context, widget.journal, imported, plan);
      }
    } finally {
      old.stop();
      await keepScreenOn(false);
      if (mounted) setState(() => _progress = null);
    }
  });

  @override
  Widget build(BuildContext context) => NarrowPage(
    appBar: AppBar(title: const OneLine('Import from the old Privatium')),
    steps: const StepBar(importSteps, current: 0),
    text:
        'This reads your old journal in its Supabase project, and changes '
        'nothing there. The three below are settings of the old app. They are '
        'only used for this, and not saved.',
    children: [
      PrivateTextField(
        controller: _address,
        label: 'Address of the project',
        helper: 'NEXT_PUBLIC_SUPABASE_URL',
      ),
      PasswordField(
        controller: _key,
        label: 'Key of the project',
        helper: 'NEXT_PUBLIC_SUPABASE_KEY',
      ),
      PasswordField(
        controller: _password,
        label: 'Encryption key',
        helper: 'NEXT_PUBLIC_ENCRYPTION_KEY',
        onDone: _read,
      ),
      if (problem case final problem?) ProblemText(problem),
      if (_progress case (:final done, :final all)?)
        StatusCard(
          status: Status.working,
          icon: Icons.cloud_download_outlined,
          title: 'Reading your old journal',
          margin: EdgeInsets.zero,
          children: [
            WorkingBar(
              label: 'Reading your old journal',
              value: all == 0 ? null : done / all,
            ),
            Text(
              'Opened $done of $all texts. This can take a few minutes. Keep '
              'Privatium open until then.',
            ),
          ],
        ),
      ActionButton(label: "See what's there", busy: busy, onPressed: _read),
    ],
  );
}
