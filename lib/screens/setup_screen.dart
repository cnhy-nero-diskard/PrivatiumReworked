import 'package:material_ui/material_ui.dart';

import '../vault/vault.dart';
import '../widgets/narrow_page.dart';
import '../widgets/new_password_form.dart';
import '../widgets/recovery_code_steps.dart';

/// First run: choose a password, then write down the recovery code.
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key, required this.vault});

  final Vault vault;

  @override
  Widget build(BuildContext context) {
    if (vault.newJournal case final journal?) {
      return RecoveryCodeSteps(
        code: journal.recoveryCode,
        onConfirmed: vault.create,
        onBack: vault.startOver,
      );
    }
    return NarrowPage(
      title: 'Set up your journal',
      text:
          'Everything you write is encrypted on this device. You need this '
          "password to open it, so choose one you'll remember and don't use "
          'anywhere else.',
      children: [
        if (vault.setupTimedOut)
          const Text(
            'Setup started over because you were away for a while. If you wrote '
            "any words down, throw them away: you'll get new ones.",
          ),
        NewPasswordForm(button: 'Continue', choose: vault.prepare),
      ],
    );
  }
}
