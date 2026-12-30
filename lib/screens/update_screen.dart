import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../updates/updater.dart';
import '../widgets/action_state.dart';
import '../widgets/dialogs.dart';
import '../widgets/narrow_page.dart';
import '../widgets/quit_guard.dart';
import '../widgets/screen.dart';
import '../widgets/update_status.dart';

/// What there is to know about a newer version of the app, and how to get it.
class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key, required this.updater});

  final Updater updater;

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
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
    if (!_updater.isConnected) return 'You can turn it on in Settings > Sync.';
    final update = _updater.update;
    if (update == null) {
      return 'To send a version to your other devices, go to Settings > Send '
          'update on the Mac.';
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
      return 'The rest comes after the next sync, or when you try again.';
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

  @override
  Widget build(BuildContext context) {
    final heading = Theme.of(context).textTheme.titleMedium;
    return ListenableBuilder(
      listenable: _updater,
      builder: (context, _) => NarrowPage(
        appBar: AppBar(title: const Text('Update')),
        title: updateStatus(_updater),
        text: _text,
        children: [
          if (canGetUpdates && _updater.update != null) ..._steps,
          if (_updater.update case final update?
              when update.news.isNotEmpty) ...[
            Text("What's new", style: heading),
            Text(update.news),
          ],
          Text('How to update by hand', style: heading),
          Text(updateByHand),
        ],
      ),
    );
  }

  /// What there is to press.
  List<Widget> get _steps {
    if (_updater.installing != null) return const [LinearProgressIndicator()];
    if (_updater.isDownloading) {
      return [
        UpdateProgress(update: _updater.update!, arrived: _updater.arrived),
        OutlinedButton(onPressed: _updater.cancel, child: const Text('Cancel')),
      ];
    }
    if (_updater.needsPermission) {
      return [
        if (_unsaved case final problem?) ProblemText(problem),
        FilledButton(
          onPressed: _openSetting,
          child: const Text('Open the setting'),
        ),
      ];
    }
    final problem = switch (_updater.problem) {
      final error? => updateProblem(error),
      null => null,
    };
    return [
      if (problem != null) ProblemText(problem),
      FilledButton(
        onPressed: _updater.isReady ? _updater.install : _updater.download,
        child: Text(switch (_updater) {
          _ when problem != null => 'Try again',
          Updater(isReady: true) => 'Install',
          Updater(isWanted: true) => 'Try again',
          _ => 'Update',
        }),
      ),
      if (_updater.isWanted)
        TextButton(onPressed: _updater.cancel, child: const Text('Cancel')),
    ];
  }
}
