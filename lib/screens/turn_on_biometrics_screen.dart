import 'package:material_ui/material_ui.dart';

import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/biometrics.dart';
import '../widgets/narrow_page.dart';
import '../widgets/one_line.dart';
import '../widgets/private_text_field.dart';

/// Asks for the password before turning on biometric unlock. Without that,
/// anyone who finds the journal open could give themselves a way in.
class TurnOnBiometricsScreen extends StatefulWidget {
  const TurnOnBiometricsScreen({super.key, required this.vault});

  final Vault vault;

  @override
  State<TurnOnBiometricsScreen> createState() => _TurnOnBiometricsScreenState();
}

class _TurnOnBiometricsScreenState extends State<TurnOnBiometricsScreen>
    with ActionState {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _turnOn() => run(() async {
    await widget.vault.turnOnBiometrics(password: _password.text);
    if (mounted) Navigator.of(context).pop();
  });

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: NarrowPage(
      appBar: AppBar(title: const OneLine('Biometric unlock')),
      picture: const PagePicture(Icons.fingerprint),
      text:
          'Type your password to unlock with $biometricsName from now on. The '
          'password keeps working too.',
      children: [
        PasswordField(
          controller: _password,
          label: 'Password',
          autofocus: true,
          onDone: _turnOn,
        ),
        if (problem case final problem?) ProblemText(problem),
        ActionButton(label: 'Turn on', busy: busy, onPressed: _turnOn),
      ],
    ),
  );
}
