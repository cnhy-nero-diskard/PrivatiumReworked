import 'package:material_ui/material_ui.dart';

import '../sync/storage.dart';
import '../sync/sync.dart';
import '../sync/sync_engine.dart';
import '../updates/updater.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/callout.dart';
import '../widgets/dialogs.dart';
import '../widgets/group.dart';
import '../widgets/list_page.dart';
import '../widgets/narrow_page.dart';
import '../widgets/notice_card.dart';
import '../widgets/one_line.dart';
import '../widgets/page_keys.dart';
import '../widgets/progress.dart';
import '../widgets/status_card.dart';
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

  /// Whether sync is being connected, which someone can cancel.
  bool _isConnecting = false;

  /// Whether that asks Google for permission. To open the journal that has taken
  /// the place of this one, nobody has to sign in again.
  bool _isSigningIn = false;

  void _connect() => run(() async {
    setState(() {
      _isConnecting = true;
      _isSigningIn = _sync.failure is! OtherJournal;
    });
    final FoundJournal? found;
    try {
      found = await _sync.connect();
    } finally {
      if (mounted) setState(() => _isConnecting = false);
    }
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
      appBar: AppBar(title: OneLine(isNew ? 'Get your journal' : 'Sync')),
      picture: PagePicture(isNew ? Icons.cloud_download_outlined : Icons.sync),
      title: isNew ? null : 'Sync is off',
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
          if (_isConnecting && !_isSigningIn) const Callout(_openingJournal),
          if (_isConnecting && _isSigningIn && !isTouch(context))
            const Callout(_inBrowser, icon: Icons.open_in_browser),
          ActionButton(
            label: 'Connect Google Drive',
            busy: busy,
            onPressed: _connect,
          ),
          if (_isConnecting) _cancelButton,
        ] else
          const Callout(
            "This copy of the app was built without what it needs to sign in to "
            'Google. The README says how to add that.',
            icon: Icons.cloud_off,
          ),
      ],
    );
  }

  static const _inBrowser =
      'Sign in to Google in your browser, then come back.';

  static const _openingJournal = 'Opening the journal in your Google Drive…';

  Widget get _cancelButton =>
      TextButton(onPressed: _sync.cancelConnect, child: const Text('Cancel'));

  Widget _on(BuildContext context) {
    final notices = syncNotices(_sync);
    // The card at the top is about this one.
    final failure = notices
        .where((notice) => identical(notice.about, _sync.failure))
        .firstOrNull;
    return ListPage(
      title: 'Sync',
      children: [
        _status(context, failure),
        if (problem case final problem?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: ProblemText(problem),
          ),
        for (final notice in notices)
          if (notice != failure) _notice(context, notice),
        // Whatever sync is doing, and after it has failed.
        if (_sync.devices.isNotEmpty)
          Group(
            title: 'Devices',
            children: [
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
            ],
          ),
        Group(
          title: 'If something is wrong',
          children: [
            ListTile(
              leading: const Icon(Icons.cloud_upload_outlined),
              title: const Text('Send everything again'),
              subtitle: const Text(
                'If another device says that something is damaged',
              ),
              enabled: !_sync.isRunning,
              onTap: _sync.sendEverything,
            ),
            ListTile(
              leading: const Icon(Icons.sync_disabled),
              title: const Text('Stop syncing this device'),
              subtitle: const Text('Your journal stays here'),
              enabled: !busy,
              onTap: _turnOff,
            ),
          ],
        ),
      ],
    );
  }

  /// How sync is right now. [failure] is what someone should do something about,
  /// if the last one has failed.
  Widget _status(BuildContext context, SyncNotice? failure) {
    final last = lastSync(context, _sync);
    final (status, icon, title, texts) = switch (_sync) {
      Sync(isRunning: true, :final progress) => (
        Status.working,
        Icons.sync,
        'Syncing…',
        [progress == null ? 'Looking for changes' : syncStatus(context, _sync)],
      ),
      _ when failure != null => (
        Status.failed,
        Icons.sync_problem,
        failure.title,
        [failure.text, last],
      ),
      Sync(failure: _?) => (
        Status.unavailable,
        Icons.cloud_off,
        "Google Drive can't be reached",
        [
          'What you write stays on this device for now. Privatium tries again '
              'whenever you come back to it.',
          last,
        ],
      ),
      Sync(:final lastDone) => (
        lastDone == null ? Status.idle : Status.done,
        lastDone == null ? Icons.sync : Icons.cloud_done_outlined,
        last,
        ['Through your Google Drive, encrypted'],
      ),
    };
    final (label, action) = _sync.isRunning || failure == null
        ? (null, null)
        : _answer(failure);
    return StatusCard(
      status: status,
      icon: icon,
      title: title,
      actions: [
        if (label != null)
          FilledButton(onPressed: busy ? null : action, child: Text(label)),
        ActionButton(
          label: 'Sync now',
          busy: _sync.isRunning,
          isSecond: label != null,
          onPressed: _sync.sync,
        ),
        if (_isConnecting) _cancelButton,
      ],
      children: [
        for (final text in texts) Text(text),
        if (_sync.isRunning)
          WorkingBar(label: 'Syncing', value: _sync.progress?.part),
        if (_isConnecting && !_isSigningIn) const Text(_openingJournal),
        if (_isConnecting && _isSigningIn && !isTouch(context))
          const Text(_inBrowser),
      ],
    );
  }

  /// What someone can do about [notice] here, if there is anything.
  (String?, VoidCallback?) _answer(SyncNotice notice) => switch (notice.about) {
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

  Widget _notice(BuildContext context, SyncNotice notice) {
    final (label, action) = _answer(notice);
    return NoticeCard(
      title: notice.title,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        if (label != null)
          FilledButton.tonal(
            onPressed: busy ? null : action,
            child: Text(label),
          ),
      ],
      children: [Text(notice.text)],
    );
  }
}
