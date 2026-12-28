import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../vault/recovery_code.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/biometrics.dart';
import '../widgets/narrow_page.dart';
import '../widgets/password_or_code.dart';

/// Covers the journal while it is locked.
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key, required this.vault});

  final Vault vault;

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

  @override
  Future<void> openWithPassword(String password) =>
      widget.vault.unlockWithPassword(password);

  @override
  Future<void> openWithRecoveryCode(RecoveryCode code) =>
      widget.vault.unlockWithRecoveryCode(code);

  @override
  Widget build(BuildContext context) => NarrowPage(
    title: 'Your journal is locked',
    text: forgotPassword
        ? 'Type the 24 words of your recovery code, in order.'
        : null,
    children: [
      secretField(autofocus: !_promptAtOnce),
      if (problem case final problem?) ProblemText(problem),
      ActionButton(label: 'Unlock', busy: busy, onPressed: open),
      if (widget.vault.biometricsOn)
        OutlinedButton.icon(
          onPressed: _useBiometrics,
          icon: const Icon(Icons.fingerprint),
          label: Text('Use $biometricsName'),
        ),
      switchButton(),
    ],
  );
}
