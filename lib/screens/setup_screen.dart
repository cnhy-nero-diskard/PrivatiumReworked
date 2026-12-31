import 'package:material_ui/material_ui.dart';

import '../sync/sync.dart';
import '../updates/updater.dart';
import '../vault/vault.dart';
import '../widgets/app_mark.dart';
import '../widgets/callout.dart';
import '../widgets/narrow_page.dart';
import '../widgets/new_password_form.dart';
import '../widgets/page_keys.dart';
import '../widgets/recovery_code_steps.dart';
import '../widgets/step_bar.dart';
import 'sync_screen.dart';

/// First run: choose a password, then write down the recovery code. Or get the
/// journal that is on another device already.
class SetupScreen extends StatelessWidget {
  const SetupScreen({
    super.key,
    required this.vault,
    required this.sync,
    required this.updater,
  });

  final Vault vault;
  final Sync sync;
  final Updater updater;

  @override
  Widget build(BuildContext context) {
    if (vault.newJournal case final journal?) {
      return RecoveryCodeSteps(
        code: journal.recoveryCode,
        isSetup: true,
        onConfirmed: vault.create,
        onBack: vault.startOver,
      );
    }
    return NarrowPage(
      steps: const StepBar(setupSteps, current: 0),
      picture: const AppMark(),
      title: 'Set up your journal',
      text:
          'Everything you write is encrypted on this device. You need this '
          "password to open it, so choose one you'll remember and don't use "
          'anywhere else.',
      children: [
        if (vault.setupTimedOut)
          const Callout(
            'Setup started over because you were away for a while. If you wrote '
            "any words down, throw them away: you'll get new ones.",
            icon: Icons.restart_alt,
          ),
        NewPasswordForm(button: 'Continue', choose: vault.prepare),
        if (sync.isAvailable)
          TextButton(
            onPressed: () => openPage(
              context,
              SyncScreen(vault: vault, sync: sync, updater: updater),
            ),
            child: const Text('I have a journal on another device'),
          ),
      ],
    );
  }
}
