import 'dart:typed_data';

import 'package:sodium/sodium_sumo.dart';

export 'package:sodium/sodium_sumo.dart' show SecureKey;

/// How hard Argon2id works to turn a password into a key.
final class Argon2Settings {
  const Argon2Settings({required this.memoryKib, required this.iterations});

  /// Chosen so that unlocking takes 0.5 to 1 second on a mid-range Android
  /// phone: about 0.8 seconds on a Xiaomi 14T. `tool/argon2_timing.dart`
  /// measures it on others.
  static const standard = Argon2Settings(memoryKib: 128 * 1024, iterations: 4);

  /// The only parallelism libsodium supports.
  static const parallelism = 1;

  final int memoryKib;
  final int iterations;
}

/// Every cryptographic step the vault takes, so that the choices in the plan's
/// Key handling section sit in one place.
final class VaultCrypto {
  VaultCrypto._(this._sodium);

  static Future<VaultCrypto> load() async =>
      VaultCrypto._(await SodiumSumoInit.init());

  static const keyBytes = 32;
  static const nonceBytes = 24;
  static const saltBytes = 16;

  /// What [seal] adds to the length of a message.
  static const tagBytes = 16;

  /// The length of what [authenticate] returns.
  static const macBytes = 32;

  final SodiumSumo _sodium;

  SecureKey newKey() => _sodium.secureRandom(keyBytes);

  Uint8List randomBytes(int length) => _sodium.randombytes.buf(length);

  /// Moves [bytes] into protected memory and wipes the original.
  SecureKey protect(Uint8List bytes) {
    final key = _sodium.secureCopy(bytes);
    bytes.fillRange(0, bytes.length, 0);
    return key;
  }

  /// Argon2id over the password's UTF-8 bytes, exactly as typed. It takes up
  /// to a second, so it runs on another isolate.
  Future<SecureKey> passwordKey(
    String password, {
    required Uint8List salt,
    required Argon2Settings settings,
  }) {
    final sodium = _sodium;
    return sodium.runIsolated(
      (_, _) => sodium.crypto.pwhash.callStr(
        outLen: keyBytes,
        password: password,
        salt: salt,
        opsLimit: settings.iterations,
        memLimit: settings.memoryKib * 1024,
        alg: CryptoPwhashAlgorithm.argon2id13,
      ),
    );
  }

  /// HKDF-SHA256 with no salt. [purpose] is its info string, which keeps keys
  /// made for different uses apart.
  SecureKey deriveKey(Uint8List secret, {required String purpose}) {
    final hkdf = _sodium.crypto.kdfHkdfSha256;
    final master = hkdf.extract(ikm: secret);
    try {
      return hkdf.expand(masterKey: master, context: purpose, outLen: keyBytes);
    } finally {
      master.dispose();
    }
  }

  /// HMAC-SHA512 cut to [macBytes], which shows that a message was written by
  /// someone who has [key].
  Uint8List authenticate(Uint8List message, {required SecureKey key}) =>
      _sodium.crypto.auth(message: message, key: key);

  bool isAuthentic(
    Uint8List message, {
    required Uint8List mac,
    required SecureKey key,
  }) => _sodium.crypto.auth.verify(tag: mac, message: message, key: key);

  /// XChaCha20-Poly1305: the encrypted message, then its 16-byte tag.
  Uint8List seal(
    SecureKey message, {
    required SecureKey key,
    required Uint8List nonce,
    required Uint8List associatedData,
  }) => message.runUnlockedSync(
    (bytes) => _sodium.crypto.aeadXChaCha20Poly1305IETF.encrypt(
      message: bytes,
      nonce: nonce,
      key: key,
      additionalData: associatedData,
    ),
  );

  /// Like [seal], for a message that isn't a key.
  Uint8List encrypt(
    Uint8List message, {
    required SecureKey key,
    required Uint8List nonce,
    required Uint8List associatedData,
  }) => _sodium.crypto.aeadXChaCha20Poly1305IETF.encrypt(
    message: message,
    nonce: nonce,
    key: key,
    additionalData: associatedData,
  );

  /// Undoes [encrypt]. Returns null if anything at all doesn't match.
  Uint8List? decrypt(
    Uint8List encrypted, {
    required SecureKey key,
    required Uint8List nonce,
    required Uint8List associatedData,
  }) {
    try {
      return _sodium.crypto.aeadXChaCha20Poly1305IETF.decrypt(
        cipherText: encrypted,
        nonce: nonce,
        key: key,
        additionalData: associatedData,
      );
    } on SodiumException {
      return null;
    }
  }

  /// Undoes [seal]. Returns null if anything at all doesn't match.
  SecureKey? unseal(
    Uint8List sealed, {
    required SecureKey key,
    required Uint8List nonce,
    required Uint8List associatedData,
  }) {
    try {
      return protect(
        _sodium.crypto.aeadXChaCha20Poly1305IETF.decrypt(
          cipherText: sealed,
          nonce: nonce,
          key: key,
          additionalData: associatedData,
        ),
      );
    } on SodiumException {
      return null;
    }
  }
}
