import 'package:material_ui/material_ui.dart';

import '../vault/vault.dart';
import '../widgets/narrow_page.dart';
import '../widgets/new_password_form.dart';
import '../widgets/recovery_code_steps.dart';

/// First run: choose a password, then write down the recovery code.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.vault});

  final Vault vault;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  NewJournal? _journal;

  @override
  void dispose() {
    _journal?.dispose();
    super.dispose();
  }

  Future<void> _prepare(String password) async {
    final journal = await widget.vault.prepare(password);
    if (mounted) {
      setState(() => _journal = journal);
    } else {
      journal.dispose();
    }
  }

  void _startOver() {
    _journal?.dispose();
    setState(() => _journal = null);
  }

  @override
  Widget build(BuildContext context) {
    if (_journal case final journal?) {
      return RecoveryCodeSteps(
        code: journal.recoveryCode,
        onConfirmed: () => widget.vault.create(journal),
        onBack: _startOver,
      );
    }
    return NarrowPage(
      title: 'Set up your journal',
      text:
          'Everything you write is encrypted on this device. You need this '
          "password to open it, so choose one you'll remember and don't use "
          'anywhere else.',
      children: [NewPasswordForm(button: 'Continue', choose: _prepare)],
    );
  }
}
