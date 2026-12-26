import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../vault/vault.dart';
import 'action_state.dart';

/// What people call it on this kind of device.
String get biometricsName => defaultTargetPlatform == TargetPlatform.macOS
    ? 'Touch ID'
    : 'fingerprint or face';

/// Suggests biometric unlock, until it is turned on or declined.
class BiometricOffer extends StatefulWidget {
  const BiometricOffer({super.key, required this.vault});

  final Vault vault;

  @override
  State<BiometricOffer> createState() => _BiometricOfferState();
}

class _BiometricOfferState extends State<BiometricOffer> with ActionState {
  bool _offer = false;

  @override
  void initState() {
    super.initState();
    unawaited(_decide());
  }

  Future<void> _decide() async {
    final offer = await widget.vault.shouldOfferBiometrics();
    if (mounted) setState(() => _offer = offer);
  }

  void _decline() {
    setState(() => _offer = false);
    unawaited(widget.vault.declineBiometrics());
  }

  @override
  Widget build(BuildContext context) {
    if (!_offer || widget.vault.biometricsOn) return const SizedBox.shrink();
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(
              'Unlock with $biometricsName?',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text('Your password keeps working too.'),
            if (problem case final problem?) ProblemText(problem),
            OverflowBar(
              spacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: busy
                      ? null
                      : () => run(widget.vault.turnOnBiometrics),
                  child: const Text('Turn on'),
                ),
                TextButton(onPressed: _decline, child: const Text('Not now')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Turns biometric unlock on and off.
class BiometricSwitch extends StatefulWidget {
  const BiometricSwitch({super.key, required this.vault});

  final Vault vault;

  @override
  State<BiometricSwitch> createState() => _BiometricSwitchState();
}

class _BiometricSwitchState extends State<BiometricSwitch> with ActionState {
  bool _available = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    final available = await widget.vault.biometricsAvailable();
    if (mounted) setState(() => _available = available);
  }

  void _set(bool on) =>
      run(on ? widget.vault.turnOnBiometrics : widget.vault.turnOffBiometrics);

  @override
  Widget build(BuildContext context) {
    final on = widget.vault.biometricsOn;
    return SwitchListTile(
      title: Text('Unlock with $biometricsName'),
      subtitle: switch (problem) {
        final problem? => ProblemText(problem),
        null when !_available && !on => const Text(
          "This device doesn't have it set up.",
        ),
        null => null,
      },
      value: on,
      onChanged: busy || !(_available || on) ? null : _set,
    );
  }
}
