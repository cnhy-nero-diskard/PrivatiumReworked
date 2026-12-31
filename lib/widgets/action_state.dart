import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../data/imported.dart';
import '../data/journal.dart';
import '../data/journal_database.dart';
import '../sync/storage.dart';
import '../sync/sync.dart';
import '../sync/sync_engine.dart';
import '../vault/biometric_seal.dart';
import '../vault/journal_copy.dart';
import '../vault/keyring.dart';
import '../vault/recovery_code.dart';
import 'progress.dart';

/// For a page with buttons that can fail or take a while.
mixin ActionState<T extends StatefulWidget> on State<T> {
  /// Whether something started with [run] is still going.
  bool busy = false;

  /// What to say about the last thing that went wrong.
  String? problem;

  /// Does [action], and sets [problem] if it fails.
  Future<void> attempt(Future<void> Function() action) async {
    String? problem;
    try {
      await action();
    } catch (error, stack) {
      problem = say(error, stack);
    }
    if (mounted) setState(() => this.problem = problem);
  }

  /// What to tell someone about [error], if it is null they already know. A page
  /// can have better words for it than [explain].
  String? say(Object error, StackTrace stack) => explain(error, stack);

  /// Does [action] like [attempt], and is [busy] until it is done. A second
  /// press in the meantime does nothing.
  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await attempt(action);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

/// What to tell someone about [error], or null if they already know. If it is a
/// surprise, the log gets the [stack].
String? explain(Object error, [StackTrace? stack]) {
  switch (error) {
    case WrongPassword():
      return "That isn't the password.";
    case WrongOwnPassword():
      return "That isn't the password of the journal on this device.";
    case WrongRecoveryCode():
      return 'That code is for another journal, or a newer one has replaced it.';
    case RecoveryCodeException(:final message):
      return message;
    case JournalUnreadable():
      return "The journal file on this device is damaged, so this can't be "
          'read.';
    case JournalMissing():
      return 'The file with your journal is gone from this device.';
    case JournalTooNew() || KeyringUnreadable(isNewer: true):
      return 'A newer version of Privatium has changed this journal. Update '
          'the app on this device to open it.';
    case JournalNotCopied(isFull: true):
      return 'Privatium has to copy your journal before this version can change '
          'it, and there is too little space for that on this device. Free '
          'some, and try again. Your journal is still as it was.';
    case JournalNotCopied():
      return 'Privatium has to copy your journal before this version can change '
          "it, and that didn't work. Check that this device's storage isn't "
          'full, and try again. Your journal is still as it was.';
    case ImportException(:final message):
      return message;
    case NameTaken():
      return 'There is already one by that name.';
    case JournalUnavailable() || TimeoutException():
      return "The journal file can't be used right now. This device's storage "
          'may be full, or another app may have the file open.';
    case BiometricException(:final problem):
      return switch (problem) {
        BiometricProblem.cancelled => null,
        BiometricProblem.lockedOut =>
          'Too many tries. Use your password for now.',
        BiometricProblem.unavailable =>
          "Biometrics can't be used right now. Use your password.",
        BiometricProblem.invalidated =>
          'The key for biometric unlock no longer works, so biometric unlock is '
              'off. That happens when the fingerprints or faces on this device '
              'change. You can turn it on again in Settings.',
      };
    case StorageException(:final problem, :final reason):
      return switch (problem) {
        StorageProblem.offline =>
          "Google Drive can't be reached right now. Check your connection, and "
              'try again.',
        StorageProblem.signedOut =>
          'Privatium needs your permission for its folder in Google Drive. '
              'Sign in, and allow that.',
        StorageProblem.full =>
          'Your Google account has no room left. Until it does, what you write '
              'stays on this device.',
        StorageProblem.missing =>
          'Something in Google Drive has changed at the same time. Try again.',
        StorageProblem.refused => _refusal(reason ?? 'no reason'),
      };
    case OtherJournal():
      return 'There is another journal in your Google Drive now. Open it to put '
          'the two together.';
    case NoJournalFound():
      return 'There is no journal in that Google Drive yet. On the device that '
          'has yours, go to Settings > Sync first.';
    case KeyringUnreadable():
      return 'The journal in your Google Drive is damaged. Sync once more on a '
          'device that has it, and then try again.';
    case FileSystemException():
      return "Couldn't use this device's storage. It may be full.";
    default:
      // Without the error's message, which could quote what was typed.
      if (stack != null) debugPrint('${error.runtimeType}\n$stack');
      return 'Something went wrong. Try again.';
  }
}

/// These two are about how the app was set up with Google, which the README
/// describes.
String _refusal(String reason) {
  if (reason.contains('accessNotConfigured')) {
    return "The Google Drive API isn't turned on in the Google Cloud project of "
        'this app.';
  }
  if (reason.contains('DEVELOPER_ERROR')) {
    return "Google doesn't know this copy of the app. Its Google Cloud project "
        'needs an Android client with the package name of the app and the '
        'SHA-1 of the key that it is signed with.';
  }
  return 'Google said no ($reason).';
}

/// The main button of a page with [ActionState].
class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
    this.isSecond = false,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  /// Whether there is another button that is more important.
  final bool isSecond;

  @override
  Widget build(BuildContext context) {
    final onPressed = busy ? null : this.onPressed;
    final child = busy ? const WorkingIcon(label: 'Working') : Text(label);
    return isSecond
        ? FilledButton.tonal(onPressed: onPressed, child: child)
        : FilledButton(onPressed: onPressed, child: child);
  }
}

/// Shows [ActionState.problem], and has screen readers say it.
class ProblemText extends StatelessWidget {
  const ProblemText(this.problem, {super.key});

  final String problem;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      problem,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}
