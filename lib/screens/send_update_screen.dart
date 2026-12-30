import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../imports/import_file.dart';
import '../sync/storage.dart';
import '../sync/sync.dart';
import '../sync/sync_engine.dart' show OtherJournal;
import '../updates/update_note.dart';
import '../updates/update_sender.dart';
import '../updates/updater.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/narrow_page.dart';
import '../widgets/progress.dart';
import '../widgets/section.dart';
import '../widgets/update_status.dart';
import '../widgets/versions.dart';

/// Sends a new version of the app to the other devices, from the Mac that has
/// built it.
class SendUpdateScreen extends StatefulWidget {
  const SendUpdateScreen({
    super.key,
    required this.vault,
    required this.sync,
    required this.updater,
  });

  final Vault vault;
  final Sync sync;
  final Updater updater;

  @override
  State<SendUpdateScreen> createState() => _SendUpdateScreenState();
}

class _SendUpdateScreenState extends State<SendUpdateScreen> with ActionState {
  /// What was chosen, if it can be sent.
  UpdateFile? _file;

  /// The way to the folder, for as long as something is being sent.
  SyncStorage? _folder;

  /// How many bytes have arrived so far.
  int _sent = 0;
  bool _isCancelled = false;

  /// What the other devices know about now.
  UpdateNote? _done;

  @override
  void dispose() {
    _folder?.close();
    ImportFile.cancel();
    super.dispose();
  }

  void _choose() => run(() async {
    // That closes the one from before.
    setState(() => _file = null);
    final file = await ImportFile.choose();
    if (file == null) return;
    final update = await UpdateFile.read(file);
    if (mounted) setState(() => _file = update);
  });

  void _send(UpdateFile file) => run(() async {
    final folder = widget.sync.openFolder();
    if (folder == null) return;
    setState(() {
      _folder = folder;
      _sent = 0;
      _isCancelled = false;
    });
    try {
      await UpdateSender(folder, widget.vault.sealer).send(
        file,
        onProgress: (sent) {
          if (mounted) setState(() => _sent = sent);
        },
      );
      _done = file.note;
      // This Mac gets to know about it in the same way as the others.
      unawaited(widget.sync.sync());
    } on StorageException {
      // The same file can be sent again.
      if (!_isCancelled) rethrow;
    } catch (_) {
      _file = null;
      rethrow;
    } finally {
      folder.close();
      _folder = null;
    }
  });

  void _cancel() {
    _isCancelled = true;
    _folder?.close();
  }

  @override
  String? say(Object error, StackTrace stack) => switch (error) {
    AlreadySent(:final last, isSame: true) =>
      '${versionText(last.version, last.build)} is there for your other devices '
          'already, and it is the same as this file.',
    AlreadySent(:final last) =>
      '${versionText(last.version, last.build)} was the last one that you have '
          'sent. Only one with a higher build number can come after it.',
    UpdateFileChanged() =>
      "What has arrived isn't the file that you had chosen. It must have "
          "changed in the meantime. Your other devices weren't told about it. "
          'Choose it again.',
    OtherJournal() =>
      'There is another journal in your Google Drive now, so nothing was sent. '
          'To put the two together, go to Settings > Sync.',
    StorageException(problem: StorageProblem.full) =>
      'Your Google account has no room left for it.',
    _ => super.say(error, stack),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.sync,
    builder: (context, _) => PopScope(
      canPop: _folder == null,
      child: NarrowPage(
        appBar: AppBar(title: const Text('Send update')),
        title: _title,
        text: _text,
        children: [
          if (_file case final file? when _done == null) ..._shown(file.note),
          if (problem case final problem?) ProblemText(problem),
          if (_done == null && widget.sync.isOn) ..._buttons,
        ],
      ),
    ),
  );

  String? get _title => switch ((_done, _file)) {
    (final done?, _) =>
      '${versionText(done.version, done.build)} is there for your other devices',
    (_, final file?) => versionText(file.note.version, file.note.build),
    _ => null,
  };

  String get _text {
    if (_done case final done?) {
      final installed = widget.updater.installed;
      return [
        'They find it with their next sync.',
        if (installed != null && installed.build < done.build)
          'This Mac still has version ${installed.version}. $updateByHand',
      ].join('\n\n');
    }
    if (!widget.sync.isOn) {
      return 'Updates are sent through sync, which is off. You can turn it on '
          'in Settings > Sync.';
    }
    if (_file case final file?) return sizeText(file.note.size);
    return 'This sends a new version of Privatium to your other devices, '
        'through the folder that they sync with. Choose the APK of the '
        'release. Nothing is sent before you have seen what is in it.';
  }

  List<Widget> _shown(UpdateNote note) => [
    if (note.news.isNotEmpty) ...[
      const SectionTitle("What's new"),
      Text(note.news),
    ],
  ];

  List<Widget> get _buttons {
    final file = _file;
    if (file == null) {
      return [
        ActionButton(label: 'Choose an APK', busy: busy, onPressed: _choose),
      ];
    }
    if (_folder == null) {
      return [
        ActionButton(
          label: 'Send to my other devices',
          busy: busy,
          onPressed: () => _send(file),
        ),
        TextButton(
          onPressed: busy ? null : _choose,
          child: const Text('Choose another one'),
        ),
      ];
    }
    final size = file.note.size;
    // From here on, it is only the note, and that is there or it isn't.
    final hasArrived = _sent >= size;
    return [
      WorkingBar(
        label: 'Sending the update',
        value: _sent == 0 || hasArrived ? null : _sent / size,
      ),
      Text(
        hasArrived
            ? 'Telling your other devices about it'
            : 'Sent ${sizeText(_sent)} of ${sizeText(size)}',
      ),
      OutlinedButton(
        onPressed: hasArrived ? null : _cancel,
        child: const Text('Cancel'),
      ),
    ];
  }
}
