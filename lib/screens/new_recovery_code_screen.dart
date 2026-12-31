import 'package:material_ui/material_ui.dart';

import '../vault/recovery_code.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/narrow_page.dart';
import '../widgets/one_line.dart';
import '../widgets/private_text_field.dart';
import '../widgets/recovery_code_steps.dart';

class NewRecoveryCodeScreen extends StatefulWidget {
  const NewRecoveryCodeScreen({super.key, required this.vault});

  final Vault vault;

  @override
  State<NewRecoveryCodeScreen> createState() => _NewRecoveryCodeScreenState();
}

class _NewRecoveryCodeScreenState extends State<NewRecoveryCodeScreen>
    with ActionState {
  final _password = TextEditingController();
  RecoveryCode? _code;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _make() => run(() async {
    final code = await widget.vault.newRecoveryCode(password: _password.text);
    if (mounted) setState(() => _code = code);
  });

  Future<void> _use(RecoveryCode code) async {
    await widget.vault.useRecoveryCode(code);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Your new recovery code works from now on.'),
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_code case final code?) {
      return RecoveryCodeSteps(
        code: code,
        onConfirmed: () => _use(code),
        onBack: Navigator.of(context).pop,
      );
    }
    return NarrowPage(
      appBar: AppBar(title: const OneLine('New recovery code')),
      picture: const PagePicture(Icons.format_list_numbered),
      text:
          'You get 24 new words to write down. The old ones stop working once '
          'you have typed three of the new ones back.',
      children: [
        PasswordField(
          controller: _password,
          label: 'Password',
          autofocus: true,
          onDone: _make,
        ),
        if (problem case final problem?) ProblemText(problem),
        ActionButton(label: 'Continue', busy: busy, onPressed: _make),
      ],
    );
  }
}
