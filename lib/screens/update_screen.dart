import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../updates/updater.dart';
import '../widgets/action_state.dart';
import '../widgets/dialogs.dart';
import '../widgets/list_page.dart';
import '../widgets/progress.dart';
import '../widgets/quit_guard.dart';
import '../widgets/screen.dart';
import '../widgets/section.dart';
import '../widgets/status_card.dart';
import '../widgets/sync_status.dart' show momentText;
import '../widgets/update_status.dart';

/// What there is to know about a newer version of the app, and how to get it.
class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key, required this.updater});

  final Updater updater;

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> with ActionState {
  Updater get _updater => widget.updater;

  /// For as long as someone watches a download, the screen stays on.
  bool _isScreenKept = false;
  bool _wasDownloading = false;

  @override
  void initState() {
    super.initState();
    _updater.addListener(_onChange);
    _onChange();
  }

  @override
  void dispose() {
    _updater.removeListener(_onChange);
    _keepScreen(false);
    super.dispose();
  }

  void _onChange() {
    final isDownloading = _updater.isDownloading;
    _keepScreen(isDownloading);
    // Only for someone who is watching. It locks the journal, and they may have
    // gone on writing.
    if (_wasDownloading &&
        !isDownloading &&
        _updater.isReady &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        isOnTop(context)) {
      unawaited(_updater.install());
    }
    _wasDownloading = isDownloading;
  }

  void _keepScreen(bool on) {
    if (on == _isScreenKept) return;
    _isScreenKept = on;
    unawaited(keepScreenOn(on));
  }

  /// Why something that is open couldn't be saved.
  String? _unsaved;

  Future<void> _openSetting() async {
    // Android may end the app when that changes.
    final unsaved = await QuitGuard.saveAll();
    if (!mounted) return;
    setState(() => _unsaved = unsaved);
    if (unsaved == null) await _updater.askToAllow();
  }

  String get _text {
    if (!_updater.isConnected) {
      return _updater.canLookOnGitHub
          ? 'Privatium can look on GitHub, which you can turn on below. Or turn '
                'on sync in Settings > Sync, and your Mac can send a version to '
                'this phone.'
          : 'You can turn it on in Settings > Sync.';
    }
    final update = _updater.update;
    if (update == null) {
      return [
        if (_updater.looksOnGitHub)
          'A new version on GitHub shows up here by itself.',
        if (_updater.isSyncing)
          'To send a version to your other devices, go to Settings > Send '
              'update on the Mac.',
      ].join(' ');
    }
    if (_updater.isDownloading) {
      return 'You can go on writing. If the journal locks, the download goes on '
          'after the next unlock.';
    }
    if (_updater.installing != null) {
      return 'Your journal is saved and locked first. Then Android asks whether '
          'to install the update.';
    }
    if (_updater.needsPermission) {
      return "Android doesn't let Privatium install updates yet. You can allow "
          'that in the setting for unknown apps. Privatium only uses it for new '
          'versions of itself, and Android still asks before each one.';
    }
    if (_updater.isWanted) {
      final next = _updater.isFromGitHub ? 'unlock' : 'sync';
      return 'What has arrived is kept. The rest comes after the next $next, or '
          'when you go on with it here.';
    }
    if (_updater.isReady) {
      return 'Android asks before it installs the update. Your journal is saved '
          'and locked for that. Open Privatium again when Android is done.';
    }
    return [
      '$thisDeviceName still has version ${_updater.installed!.version}.',
      if (canGetUpdates) 'The new one has ${sizeText(update.size)}.',
    ].join(' ');
  }

  /// Why the update isn't here yet or wasn't installed. While something goes on,
  /// that is old news.
  String? get _problem =>
      _updater.update == null ||
          _updater.installing != null ||
          _updater.isDownloading ||
          _updater.needsPermission
      ? null
      : switch (_updater.problem) {
          final error? => updateProblem(
            error,
            isFromGitHub: _updater.isProblemFromGitHub,
          ),
          null => null,
        };

  (Status, IconData) get _status {
    if (!_updater.isConnected) {
      return (
        Status.unavailable,
        _updater.canLookOnGitHub ? Icons.update_disabled : Icons.sync_disabled,
      );
    }
    if (_updater.installing != null) {
      return (Status.working, Icons.system_update);
    }
    if (_updater.update == null) {
      if (_updater.isLooking) return (Status.working, Icons.update);
      if (_updater.isUnreadable) return (Status.failed, Icons.error_outline);
      if (_updater.isBehind) return (Status.idle, Icons.new_releases_outlined);
      return _updater.hasAnswer
          ? (Status.done, Icons.check_circle_outline)
          : (Status.idle, Icons.update);
    }
    if (_updater.isDownloading) return (Status.working, Icons.downloading);
    if (_problem != null) return (Status.failed, Icons.error_outline);
    if (_updater.isReady) return (Status.done, Icons.download_done);
    if (_updater.isWanted) return (Status.idle, Icons.pause_circle_outline);
    return (Status.idle, Icons.new_releases_outlined);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _updater,
    builder: (context, _) {
      final (status, icon) = _status;
      final hasSteps = canGetUpdates && _updater.update != null;
      return ListPage(
        title: 'Update',
        children: [
          StatusCard(
            status: status,
            icon: icon,
            title: updateStatus(_updater),
            actions: hasSteps ? _actions : const [],
            children: [
              if (_problem case final problem? when hasSteps)
                ProblemText(problem),
              Text(_text),
              if (hasSteps && _updater.installing != null)
                const WorkingBar(label: 'Installing')
              else if (hasSteps && _updater.isDownloading)
                UpdateProgress(
                  update: _updater.update!,
                  arrived: _updater.arrived,
                ),
              if (_unsaved case final problem?
                  when hasSteps && _updater.needsPermission)
                ProblemText(problem),
            ],
          ),
          if (_updater.update case final update? when update.news.isNotEmpty)
            Section(title: "What's new", children: [Text(update.news)]),
          if (_updater.canLookOnGitHub) _gitHub,
          Section(
            title: 'How to update by hand',
            children: [Text(updateByHand)],
          ),
        ],
      );
    },
  );

  /// Whether to look on GitHub, and what came of that.
  Widget get _gitHub {
    // Later, that would take away what Android is about to get.
    final isFixed = !_updater.isRead || busy || _updater.installing != null;
    return Section(
      title: 'GitHub',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Look for updates on GitHub'),
          subtitle: const Text(
            'Once a day, after you unlock your journal. GitHub sees the IP '
            'address of this phone, and that Privatium asks. So it can tell on '
            'which days you open your journal, but it sees nothing of what is '
            'in there.',
          ),
          value: _updater.looksOnGitHub,
          onChanged: isFixed
              ? null
              : (isOn) => attempt(() => _updater.lookOnGitHub(isOn)),
        ),
        if (problem case final problem?)
          ProblemText("That isn't kept for the next time. $problem"),
        if (_updater.looksOnGitHub) ...[
          _lastLook,
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ActionButton(
              label: 'Check now',
              busy: _updater.isLooking,
              isSecond: true,
              onPressed: _updater.lookNow,
            ),
          ),
        ],
      ],
    );
  }

  Widget get _lastLook => switch (_updater) {
    Updater(isLooking: true) => const Text('Looking on GitHub'),
    Updater(lookProblem: final error?) => ProblemText(lookProblem(error)),
    Updater(:final lookedAt?) => Semantics(
      liveRegion: true,
      child: Text('Last looked ${momentText(context, lookedAt)}'),
    ),
    _ => const Text("GitHub hasn't answered yet"),
  };

  /// What there is to press.
  List<Widget> get _actions {
    if (_updater.installing != null) return const [];
    final cancel = TextButton(
      onPressed: _updater.cancel,
      child: const Text('Cancel'),
    );
    if (_updater.isDownloading) return [cancel];
    if (_updater.needsPermission) {
      return [
        FilledButton(
          onPressed: _openSetting,
          child: const Text('Open the setting'),
        ),
      ];
    }
    return [
      FilledButton(
        onPressed: _updater.isReady ? _updater.install : _updater.download,
        child: Text(switch (_updater) {
          _ when _problem != null => 'Try again',
          Updater(isReady: true) => 'Install',
          Updater(isWanted: true) => 'Resume',
          _ => 'Update',
        }),
      ),
      if (_updater.isWanted) cancel,
    ];
  }
}
