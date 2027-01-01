import 'package:material_ui/material_ui.dart';

import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/callout.dart';
import '../widgets/dialogs.dart';
import '../widgets/narrow_page.dart';

/// Shown instead of the unlock screen when the file with the journal is gone or
/// empty. Unlocking would make a new one, which looks as if every entry had been
/// deleted.
class MissingScreen extends StatefulWidget {
  const MissingScreen({super.key, required this.vault});

  final Vault vault;

  @override
  State<MissingScreen> createState() => _MissingScreenState();
}

class _MissingScreenState extends State<MissingScreen> with ActionState {
  Future<void> _startEmpty() async {
    final sure = await confirm(
      context,
      title: 'Start with an empty journal?',
      text:
          'It opens with the same password. If your journal was synced, turn '
          'sync on again in Settings > Sync, and your entries come back from '
          'Google Drive. What was only on this device is not in there.',
      yes: 'Start empty',
    );
    if (sure) await run(widget.vault.startEmpty);
  }

  @override
  Widget build(BuildContext context) => NarrowPage(
    picture: const PagePicture(Icons.search_off, isProblem: true),
    title: 'Your journal is missing',
    text:
        'The file with your entries is gone from this device, or there is '
        'nothing in it. Nothing has been put in its place. If you have a copy '
        'of the file, such as in a backup, put it here and try again:',
    children: [
      Callout(widget.vault.journalPath, icon: Icons.folder_outlined),
      if (problem case final problem?) ProblemText(problem),
      ActionButton(
        label: 'Try again',
        busy: busy,
        onPressed: () => run(widget.vault.reload),
      ),
      OutlinedButton(
        onPressed: busy ? null : _startEmpty,
        child: const Text('Start with an empty journal'),
      ),
    ],
  );
}
