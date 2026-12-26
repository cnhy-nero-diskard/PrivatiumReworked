import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Locks a small secret so that only a fingerprint, a face or Touch ID opens
/// it again. The sealed bytes are useless on any other device.
abstract interface class BiometricSeal {
  /// Whether this device has biometrics set up that are strong enough.
  Future<bool> isAvailable();

  /// Seals [secret], replacing whatever was sealed before. Android asks for a
  /// fingerprint or face to do it. Throws a [BiometricException].
  Future<Uint8List> seal(Uint8List secret);

  /// Opens what [seal] returned. Always asks for a fingerprint, face or Touch
  /// ID, however recently one was given. The caller should wipe the result.
  /// Throws a [BiometricException].
  Future<Uint8List> open(Uint8List sealed);

  /// Destroys the key behind the seal, so nothing sealed before can be opened.
  /// On macOS the key is part of the sealed bytes, so deleting those does it.
  Future<void> forget();
}

enum BiometricProblem {
  /// The person chose not to, or the system closed the prompt.
  cancelled,

  /// Too many failed tries. The system blocks biometrics for a while.
  lockedOut,

  /// It didn't work this time, such as when a Mac's lid is closed. The seal may
  /// still open later.
  unavailable,

  /// The seal can never be opened again. This is what happens when a
  /// fingerprint or face is added, so that nobody can add their own to get in.
  invalidated,
}

final class BiometricException implements Exception {
  const BiometricException(this.problem);

  final BiometricProblem problem;

  @override
  String toString() => 'BiometricException: ${problem.name}';
}

/// Uses the Android Keystore or the Mac's Secure Enclave, through the native
/// code in BiometricSeal.kt and BiometricSeal.swift.
///
/// flutter_secure_storage could do this on Android, but by default it keeps the
/// key in memory after one fingerprint, which would defeat locking, and on
/// macOS its version only works in a build signed with an Apple identity.
final class DeviceBiometricSeal implements BiometricSeal {
  const DeviceBiometricSeal();

  static const _channel = MethodChannel('privatium/biometric_seal');

  @override
  Future<bool> isAvailable() async {
    try {
      final found = await LocalAuthentication().getAvailableBiometrics();
      // Android reports "strong" for the kind that can guard a key.
      return found.contains(BiometricType.strong) ||
          found.contains(BiometricType.fingerprint);
    } on PlatformException {
      return false;
    } on LocalAuthException {
      return false;
    }
  }

  @override
  Future<Uint8List> seal(Uint8List secret) => _call('seal', secret);

  @override
  Future<Uint8List> open(Uint8List sealed) async =>
      // Flutter's own copy can't be changed, and so can't be wiped.
      Uint8List.fromList(await _call('open', sealed));

  @override
  Future<void> forget() => _call<void>('forget');

  Future<T> _call<T>(String method, [Uint8List? bytes]) async {
    try {
      return await _channel.invokeMethod<T>(method, bytes) as T;
    } on PlatformException catch (error) {
      throw BiometricException(switch (error.code) {
        'cancelled' => BiometricProblem.cancelled,
        'locked_out' => BiometricProblem.lockedOut,
        'invalidated' => BiometricProblem.invalidated,
        // Also for a code of Flutter's own, which it uses when the native code
        // crashes. Only the native code can tell that a seal is lost.
        _ => BiometricProblem.unavailable,
      });
    }
  }
}
