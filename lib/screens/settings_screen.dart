import 'package:material_ui/material_ui.dart';

import '../appearance/appearance_settings.dart';
import '../data/journal.dart';
import '../sync/sync.dart';
import '../updates/updater.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/biometrics.dart';
import '../widgets/choices.dart';
import '../widgets/journal_theme.dart';
import '../widgets/page_keys.dart';
import '../widgets/sync_status.dart';
import '../widgets/update_status.dart';
import '../widgets/versions.dart';
import 'appearance_screen.dart';
import 'change_password_screen.dart';
import 'import_screen.dart';
import 'new_recovery_code_screen.dart';
import 'send_update_screen.dart';
import 'sync_screen.dart';
import 'turn_on_biometrics_screen.dart';
import 'update_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.vault,
    required this.sync,
    required this.updater,
    required this.appearance,
  });

  final Vault vault;
  final Sync sync;
  final Updater updater;
  final AppearanceSettings appearance;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with ActionState {
  Vault get vault => widget.vault;
  Sync get sync => widget.sync;
  Updater get updater => widget.updater;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: PageWidth.list),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Choices(
                      choices: {
                        for (final choice in Vault.autoLockChoices)
                          choice: '${choice.inMinutes} min',
                      },
                      // What is written, whatever was pressed.
                      chosen: vault.autoLockAfter,
                      onChosen: (choice) =>
                          attempt(() => vault.setAutoLockAfter(choice)),
                    ),
                    if (problem case final problem?)
                      ProblemText("That wasn't changed. $problem"),
                  ],
                ),
              ),
              BiometricSwitch(
                vault: vault,
                onTurnOn: () =>
                    openPage(context, TurnOnBiometricsScreen(vault: vault)),
              ),
              ListTile(
                title: const Text('Change password'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    openPage(context, ChangePasswordScreen(vault: vault)),
              ),
              ListTile(
                title: const Text('New recovery code'),
                subtitle: const Text('Replaces the one you wrote down'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    openPage(context, NewRecoveryCodeScreen(vault: vault)),
              ),
              ListenableBuilder(
                listenable: sync,
                builder: (context, _) => ListTile(
                  title: const Text('Sync'),
                  subtitle: Text(sync.isOn ? syncStatus(context, sync) : 'Off'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openPage(
                    context,
                    SyncScreen(vault: vault, sync: sync, updater: updater),
                  ),
                ),
              ),
              ListTile(
                title: const Text('Import'),
                subtitle: const Text('From Diaro or the old Privatium'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openPage(
                  context,
                  ImportScreen(journal: Journal(vault.database)),
                ),
              ),
              ListTile(
                title: const Text('Appearance'),
                subtitle: const Text('Theme, font and text size'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openPage(
                  context,
                  AppearanceScreen(appearance: widget.appearance),
                ),
              ),
              ListenableBuilder(
                listenable: updater,
                builder: (context, _) => switch (updater.installed) {
                  null => const SizedBox.shrink(),
                  (:final version, :final build) when updater.isEnabled =>
                    ListTile(
                      title: Text(versionText(version, build)),
                      subtitle: Text(updateStatus(updater)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () =>
                          openPage(context, UpdateScreen(updater: updater)),
                    ),
                  (:final version, :final build) => ListTile(
                    title: Text(versionText(version, build)),
                  ),
                },
              ),
              if (updater.isEnabled && canSendUpdates)
                ListTile(
                  title: const Text('Send update'),
                  subtitle: const Text('To your other devices'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openPage(
                    context,
                    SendUpdateScreen(
                      vault: vault,
                      sync: sync,
                      updater: updater,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
