import 'package:material_ui/material_ui.dart';

import '../sync/storage.dart';
import '../sync/sync.dart';
import '../sync/sync_engine.dart';
import '../updates/updater.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/dialogs.dart';
import '../widgets/journal_theme.dart';
import '../widgets/narrow_page.dart';
import '../widgets/page_keys.dart';
import '../widgets/sync_status.dart';
import '../widgets/versions.dart';
import 'join_screen.dart';
import 'update_screen.dart';

/// Turns sync on, and then shows how it is going. On a device without a journal,
/// this gets the one that another device has synced.
class SyncScreen extends StatefulWidget {
  const SyncScreen({
    super.key,
    required this.vault,
    required this.sync,
    required this.updater,
  });

  final Vault vault;
  final Sync sync;
  final Updater updater;

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> with ActionState {
  Sync get _sync => widget.sync;

  @override
  void dispose() {
    // Nobody is here any more to come back from the browser.
    if (busy) _sync.cancelConnect();
    super.dispose();
  }

  void _connect() => run(() async {
    final found = await _sync.connect();
    if (found == null || !mounted) return;
    openPage(
      context,
      JoinScreen(vault: widget.vault, sync: _sync, found: found),
    );
  });

  Future<void> _turnOff() async {
    final sure = await confirm(
      context,
      title: 'Stop syncing this device?',
      text:
          'Your journal stays on this device, and also in Google Drive for your '
          'other devices. You can connect it again at any time.',
      yes: 'Stop',
    );
    if (sure) await run(_sync.turnOff);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _sync,
    builder: (context, _) => _sync.isOn ? _on(context) : _off(context),
  );

  Widget _off(BuildContext context) {
    final isNew = widget.vault.status == VaultStatus.empty;
    return NarrowPage(
      appBar: AppBar(title: Text(isNew ? 'Get your journal' : 'Sync')),
      text: isNew
          ? 'If you already have a journal on another device, turn on sync '
                'there first. Then connect the same Google account here.'
          : 'Keeps your journal the same on all your devices. It goes through a '
                'hidden folder in your Google Drive that only Privatium uses. '
                'Everything is encrypted on this device first, so Google '
                "can't read it.",
      children: [
        if (_sync.isAvailable) ...[
          if (problem case final problem?) ProblemText(problem),
          if (busy && !isTouch(context))
            const Text('Sign in to Google in your browser, then come back.'),
          ActionButton(
            label: 'Connect Google Drive',
            busy: busy,
            onPressed: _connect,
          ),
          if (busy)
            TextButton(
              onPressed: _sync.cancelConnect,
              child: const Text('Cancel'),
            ),
        ] else
          const Text(
            "This copy of the app was built without what it needs to sign in to "
            'Google. The README says how to add that.',
          ),
      ],
    );
  }

  Widget _on(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sync')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: PageWidth.list),
        child: ListView(
          children: [
            ListTile(
              title: Text(syncStatus(context, _sync)),
              subtitle: const Text('Through your Google Drive, encrypted'),
            ),
            if (_sync.progress case final progress?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: LinearProgressIndicator(value: progress.part),
              ),
            for (final notice in syncNotices(_sync)) _notice(context, notice),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  if (problem case final problem?) ProblemText(problem),
                  ActionButton(
                    label: 'Sync now',
                    busy: _sync.isRunning,
                    onPressed: _sync.sync,
                  ),
                ],
              ),
            ),
            for (final MapEntry(key: id, value: device)
                in _sync.devices.entries)
              ListTile(
                leading: Icon(
                  device.platform == 'android'
                      ? Icons.phone_android
                      : Icons.computer,
                ),
                title: Text(device.name),
                subtitle: Text(
                  [
                    if (id == _sync.deviceId) 'This device',
                    versionText(device.version, device.build),
                  ].join(' · '),
                ),
              ),
            const Divider(),
            ListTile(
              title: const Text('Send everything again'),
              subtitle: const Text(
                'If another device says that something is damaged',
              ),
              enabled: !_sync.isRunning,
              onTap: _sync.sendEverything,
            ),
            ListTile(
              title: const Text('Stop syncing this device'),
              enabled: !busy,
              onTap: _turnOff,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _notice(BuildContext context, SyncNotice notice) {
    final (label, action) = switch (notice.about) {
      StorageException(problem: StorageProblem.signedOut) => (
        'Sign in',
        _connect,
      ),
      OtherJournal() => ('Open it', _connect),
      WrongClock() => ('OK', () => run(_sync.dismissClocks)),
      final problem
          when isFromNewerVersion(problem) && widget.updater.isEnabled =>
        (
          'How to update',
          () => openPage(context, UpdateScreen(updater: widget.updater)),
        ),
      _ => (null, null),
    };
    return Card.outlined(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(notice.title, style: Theme.of(context).textTheme.titleMedium),
            Text(notice.text),
            if (label != null)
              FilledButton.tonal(
                onPressed: busy ? null : action,
                child: Text(label),
              ),
          ],
        ),
      ),
    );
  }
}
