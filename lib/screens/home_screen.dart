import 'package:material_ui/material_ui.dart';

import '../vault/vault.dart';
import '../widgets/biometrics.dart';
import 'change_password_screen.dart';
import 'settings_screen.dart';
import 'turn_on_biometrics_screen.dart';

/// What the open journal shows. Entries arrive with M2.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.vault});

  final Vault vault;

  void _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Privatium'),
      actions: [
        IconButton(
          tooltip: 'Lock',
          icon: const Icon(Icons.lock_outline),
          onPressed: () => vault.lock(byHand: true),
        ),
        IconButton(
          tooltip: 'Settings',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => _open(context, SettingsScreen(vault: vault)),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (vault.unlockedWith == UnlockedWith.recoveryCode)
              Card.outlined(
                margin: const EdgeInsets.only(bottom: 16),
                child: ListTile(
                  title: const Text('Forgot your password?'),
                  subtitle: const Text(
                    'You used your recovery code. Choose a new password so you '
                    "don't need the code next time.",
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(
                    context,
                    ChangePasswordScreen(vault: vault, forgotten: true),
                  ),
                ),
              ),
            BiometricOffer(
              vault: vault,
              onTurnOn: () =>
                  _open(context, TurnOnBiometricsScreen(vault: vault)),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Text(
                'Your journal is open, and still empty.',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
