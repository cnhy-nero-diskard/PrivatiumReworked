import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../vault/recovery_code.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/biometrics.dart';
import '../widgets/narrow_page.dart';
import '../widgets/private_text_field.dart';

/// Covers the journal while it is locked.
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key, required this.vault});

  final Vault vault;

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> with ActionState {
  final _password = TextEditingController();
  final _recoveryCode = TextEditingController();
  late final AppLifecycleListener _lifecycle;

  bool _forgotPassword = false;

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
    _password.dispose();
    _recoveryCode.dispose();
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

  void _unlock() => run(
    () async => _forgotPassword
        ? await widget.vault.unlockWithRecoveryCode(
            RecoveryCode.parse(_recoveryCode.text),
          )
        : await widget.vault.unlockWithPassword(_password.text),
  );

  void _switch() => setState(() {
    _forgotPassword = !_forgotPassword;
    problem = null;
  });

  @override
  Widget build(BuildContext context) => NarrowPage(
    title: 'Your journal is locked',
    text: _forgotPassword
        ? 'Type the 24 words of your recovery code, in order.'
        : null,
    children: [
      if (_forgotPassword)
        PrivateTextField(
          key: const ValueKey('recovery code'),
          controller: _recoveryCode,
          label: 'Recovery code',
          lines: 5,
          autofocus: true,
          onDone: _unlock,
        )
      else
        PasswordField(
          key: const ValueKey('password'),
          controller: _password,
          label: 'Password',
          autofocus: !_promptAtOnce,
          onDone: _unlock,
        ),
      if (problem case final problem?) ProblemText(problem),
      ActionButton(label: 'Unlock', busy: busy, onPressed: _unlock),
      if (widget.vault.biometricsOn)
        OutlinedButton.icon(
          onPressed: _useBiometrics,
          icon: const Icon(Icons.fingerprint),
          label: Text('Use $biometricsName'),
        ),
      TextButton(
        onPressed: busy ? null : _switch,
        child: Text(
          _forgotPassword ? 'Use your password' : 'Forgot your password?',
        ),
      ),
    ],
  );
}
