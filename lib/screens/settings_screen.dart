import 'package:material_ui/material_ui.dart';

import '../appearance/appearance_settings.dart';
import '../data/journal.dart';
import '../sync/sync.dart';
import '../updates/updater.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/biometrics.dart';
import '../widgets/choices.dart';
import '../widgets/group.dart';
import '../widgets/list_page.dart';
import '../widgets/page_keys.dart';
import '../widgets/sync_status.dart';
import '../widgets/update_status.dart';
import '../widgets/versions.dart';
import 'appearance_screen.dart';
import 'change_password_screen.dart';
import 'import_screen.dart';
import 'new_recovery_code_screen.dart';
import 'send_update_screen.dart';
import 'shortcuts_screen.dart';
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([vault, sync, updater]),
    builder: (context, _) => ListPage(
      title: 'Settings',
      children: [
        Group(title: 'Security', children: _security(context)),
        Group(title: 'Journal', children: _journal(context)),
        Group(title: 'Preferences', children: _preferences(context)),
        // There is nothing to say if the system doesn't know the version.
        if (_about(context) case final rows when rows.isNotEmpty)
          Group(title: 'About', children: rows),
      ],
    ),
  );

  List<Widget> _security(BuildContext context) => [
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.lock_clock_outlined),
          title: const Text('Lock automatically'),
          subtitle: Text(switch (vault.autoLockAfter.inMinutes) {
            1 => 'After 1 minute in the background',
            final minutes => 'After $minutes minutes in the background',
          }),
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
      ],
    ),
    BiometricSwitch(
      vault: vault,
      onTurnOn: () => openPage(context, TurnOnBiometricsScreen(vault: vault)),
    ),
    OpenRow(
      icon: Icons.password,
      title: 'Change password',
      onOpen: () => openPage(context, ChangePasswordScreen(vault: vault)),
    ),
    OpenRow(
      icon: Icons.format_list_numbered,
      title: 'New recovery code',
      text: 'Replaces the one you wrote down',
      onOpen: () => openPage(context, NewRecoveryCodeScreen(vault: vault)),
    ),
  ];

  List<Widget> _journal(BuildContext context) => [
    OpenRow(
      icon: Icons.sync,
      title: 'Sync',
      text: sync.isOn ? syncStatus(context, sync) : 'Off',
      onOpen: () => openPage(
        context,
        SyncScreen(vault: vault, sync: sync, updater: updater),
      ),
    ),
    OpenRow(
      icon: Icons.file_download_outlined,
      title: 'Import',
      text: 'From Diaro or the old Privatium',
      onOpen: () =>
          openPage(context, ImportScreen(journal: Journal(vault.database))),
    ),
  ];

  List<Widget> _preferences(BuildContext context) => [
    OpenRow(
      icon: Icons.palette_outlined,
      title: 'Appearance',
      text: 'Theme, font and text size',
      onOpen: () =>
          openPage(context, AppearanceScreen(appearance: widget.appearance)),
    ),
    if (!isTouch(context))
      OpenRow(
        icon: Icons.keyboard_outlined,
        title: 'Keyboard shortcuts',
        text: 'For writing, finding and going around',
        onOpen: () => openPage(context, const ShortcutsScreen()),
      ),
  ];

  List<Widget> _about(BuildContext context) => [
    if (updater.installed case (:final version, :final build))
      if (updater.isEnabled)
        OpenRow(
          icon: Icons.info_outline,
          title: versionText(version, build),
          text: updateStatus(updater),
          onOpen: () => openPage(context, UpdateScreen(updater: updater)),
        )
      else
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(versionText(version, build)),
        ),
    if (updater.isEnabled && canSendUpdates)
      OpenRow(
        icon: Icons.send_outlined,
        title: 'Send update',
        text: 'To your other devices',
        onOpen: () => openPage(
          context,
          SendUpdateScreen(vault: vault, sync: sync, updater: updater),
        ),
      ),
  ];
}
