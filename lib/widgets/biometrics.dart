import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../vault/vault.dart';
import 'action_state.dart';
import 'notice_card.dart';

/// What people call it on this kind of device.
String get biometricsName => defaultTargetPlatform == TargetPlatform.macOS
    ? 'Touch ID'
    : 'fingerprint or face';

/// Suggests biometric unlock, until it is turned on or declined.
class BiometricOffer extends StatefulWidget {
  const BiometricOffer({
    super.key,
    required this.vault,
    required this.onTurnOn,
  });

  final Vault vault;
  final VoidCallback onTurnOn;

  @override
  State<BiometricOffer> createState() => _BiometricOfferState();
}

class _BiometricOfferState extends State<BiometricOffer> {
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
    return NoticeCard(
      title: 'Unlock with $biometricsName?',
      picture: Icons.fingerprint,
      margin: EdgeInsets.zero,
      actions: [
        FilledButton.tonal(
          onPressed: widget.onTurnOn,
          child: const Text('Turn on'),
        ),
        TextButton(onPressed: _decline, child: const Text('Not now')),
      ],
      children: const [Text('Your password keeps working too.')],
    );
  }
}

/// Turns biometric unlock on and off.
class BiometricSwitch extends StatefulWidget {
  const BiometricSwitch({
    super.key,
    required this.vault,
    required this.onTurnOn,
  });

  final Vault vault;
  final VoidCallback onTurnOn;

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
      on ? widget.onTurnOn() : run(widget.vault.turnOffBiometrics);

  @override
  Widget build(BuildContext context) {
    final on = widget.vault.biometricsOn;
    return SwitchListTile(
      secondary: const Icon(Icons.fingerprint),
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
