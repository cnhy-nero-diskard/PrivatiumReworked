import 'dart:typed_data';

import 'package:privatium/vault/biometric_seal.dart';

/// Stands in for the fingerprint sensor and the key it guards.
class FakeBiometricSeal implements BiometricSeal {
  bool available = true;

  /// What the next prompt runs into, or null if the finger is accepted.
  BiometricProblem? problem;

  /// A bug to run into instead.
  Error? error;

  /// How many times someone was asked for a fingerprint to open a seal.
  int prompts = 0;

  int? _mask;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<Uint8List> seal(Uint8List secret) async {
    if (problem case final problem?) throw BiometricException(problem);
    _mask = 0x5a;
    return _flip(secret);
  }

  @override
  Future<Uint8List> open(Uint8List sealed) async {
    prompts++;
    if (_mask == null) {
      throw const BiometricException(BiometricProblem.invalidated);
    }
    if (error case final error?) throw error;
    if (problem case final problem?) throw BiometricException(problem);
    return _flip(sealed);
  }

  @override
  Future<void> forget() async => _mask = null;

  Uint8List _flip(Uint8List bytes) =>
      Uint8List.fromList([for (final byte in bytes) byte ^ _mask!]);
}
