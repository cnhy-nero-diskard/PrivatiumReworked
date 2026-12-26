import 'package:material_ui/material_ui.dart';

import '../vault/vault.dart';
import '../widgets/biometrics.dart';
import 'change_password_screen.dart';
import 'new_recovery_code_screen.dart';
import 'turn_on_biometrics_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.vault});

  final Vault vault;

  void _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListenableBuilder(
          listenable: vault,
          builder: (context, _) => ListView(
            children: [
              const ListTile(
                title: Text('Lock automatically'),
                subtitle: Text('After this long in the background'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: SegmentedButton<Duration>(
                  segments: [
                    for (final choice in Vault.autoLockChoices)
                      ButtonSegment(
                        value: choice,
                        label: Text('${choice.inMinutes} min'),
                      ),
                  ],
                  selected: {vault.autoLockAfter},
                  onSelectionChanged: (choice) =>
                      vault.setAutoLockAfter(choice.single),
                ),
              ),
              BiometricSwitch(
                vault: vault,
                onTurnOn: () =>
                    _open(context, TurnOnBiometricsScreen(vault: vault)),
              ),
              ListTile(
                title: const Text('Change password'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, ChangePasswordScreen(vault: vault)),
              ),
              ListTile(
                title: const Text('New recovery code'),
                subtitle: const Text('Replaces the one you wrote down'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    _open(context, NewRecoveryCodeScreen(vault: vault)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
