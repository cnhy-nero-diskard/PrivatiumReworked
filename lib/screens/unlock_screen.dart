import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/journal_database.dart' show JournalTooNew;
import '../updates/updater.dart';
import '../vault/recovery_code.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/app_mark.dart';
import '../widgets/biometrics.dart';
import '../widgets/callout.dart';
import '../widgets/narrow_page.dart';
import '../widgets/password_or_code.dart';
import '../widgets/update_status.dart';

/// Covers the journal while it is locked.
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key, required this.vault, required this.updater});

  final Vault vault;
  final Updater updater;

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen>
    with ActionState, PasswordOrCode {
  late final AppLifecycleListener _lifecycle;

  /// Whether to open the biometric prompt without being asked. That happens
  /// once at most, and not for someone who has just pressed Lock.
  late bool _promptAtOnce =
      widget.vault.biometricsOn && !widget.vault.lockedByHand;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _promptIfInFront);
    WidgetsBinding.instance.addPostFrameCallback((_) => _promptIfInFront());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// The app can lock while another one is in use. The prompt then waits until
  /// someone comes back to this one.
  void _promptIfInFront() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (!mounted || !_promptAtOnce || state != AppLifecycleState.resumed) {
      return;
    }
    _promptAtOnce = false;
    unawaited(_useBiometrics());
  }

  /// Doesn't make the page [busy], so that the password works whatever happens
  /// to the prompt.
  Future<void> _useBiometrics() => attempt(widget.vault.unlockWithBiometrics);

  /// Whether the journal is from a newer version than this one. Nothing syncs
  /// while it is locked, so there is no update to lead to.
  bool _isTooNew = false;

  @override
  String? say(Object error, StackTrace stack) {
    _isTooNew = error is JournalTooNew;
    return super.say(error, stack);
  }

  @override
  Future<void> openWithPassword(String password) =>
      widget.vault.unlockWithPassword(password);

  @override
  Future<void> openWithRecoveryCode(RecoveryCode code) =>
      widget.vault.unlockWithRecoveryCode(code);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.updater,
    builder: (context, _) => NarrowPage(
      picture: const AppMark(),
      title: 'Your journal is locked',
      text: forgotPassword
          ? 'Type the 24 words of your recovery code, in order. If you have '
                'replaced the code, use the last one you confirmed. Once your '
                'journal is open, you can choose a new password.'
          : null,
      children: [
        ..._aboutUpdate,
        secretField(autofocus: !_promptAtOnce),
        if (problem case final problem?) ...[
          ProblemText(problem),
          if (_isTooNew) Callout(updateByHand),
        ],
        ActionButton(label: 'Unlock', busy: busy, onPressed: open),
        if (widget.vault.biometricsOn)
          OutlinedButton.icon(
            onPressed: _useBiometrics,
            icon: const Icon(Icons.fingerprint),
            label: Text('Use $biometricsName'),
          ),
        switchButton(),
      ],
    ),
  );

  /// It locks before an update is installed. If that doesn't happen, this is the
  /// first page to say why.
  List<Widget> get _aboutUpdate {
    if (widget.updater.installing case final version?) {
      return [
        // Android takes its question away if someone goes elsewhere meanwhile,
        // and doesn't say so.
        Callout(
          'Android asks whether to install version $version. When that is done, '
          'open Privatium again. If the question is gone, or you have changed '
          'your mind, just unlock your journal. Then nothing is installed.',
          icon: Icons.system_update,
        ),
      ];
    }
    final problem = widget.updater.problem;
    if (problem == null) return const [];
    return [
      ProblemText(
        updateProblem(
          problem,
          isFromGitHub: widget.updater.isProblemFromGitHub,
        )!,
      ),
      if (isUpToHand(problem)) Callout(updateByHand),
    ];
  }
}
