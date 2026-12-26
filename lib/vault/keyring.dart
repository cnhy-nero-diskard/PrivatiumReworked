import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'recovery_code.dart';
import 'vault_crypto.dart';

/// The contents of keyring.enc: the data key, locked once with the password
/// and once with the recovery code. It never holds the key itself.
///
/// The file is JSON, with bytes in base64. Each lock ("wrap") is
/// XChaCha20-Poly1305 and is bound to the format name, the key id and which
/// wrap it is, so parts of two keyrings can't be mixed.
final class Keyring {
  const Keyring._({
    required this.keyId,
    required this._password,
    required this._recovery,
  });

  /// Locks [dataKey] with a password and a recovery code, under a new key id.
  static Future<Keyring> create(
    VaultCrypto crypto, {
    required SecureKey dataKey,
    required String password,
    required RecoveryCode recoveryCode,
    required Argon2Settings settings,
  }) async {
    final keyId = crypto.randomBytes(keyIdBytes);
    return Keyring._(
      keyId: keyId,
      password: await _PasswordWrap.seal(
        crypto,
        keyId,
        dataKey,
        password,
        settings,
      ),
      recovery: _RecoveryWrap.seal(crypto, keyId, dataKey, recoveryCode),
    );
  }

  /// Reads the text of keyring.enc. Throws [KeyringUnreadable] unless every
  /// part is there and has the right shape.
  factory Keyring.decode(String text) {
    final _Fields fields;
    try {
      fields = _Fields(jsonDecode(text));
    } on FormatException {
      throw const KeyringUnreadable('it is not JSON');
    }
    final found = fields.text('format');
    if (found != format) {
      throw KeyringUnreadable('its format is "$found"');
    }
    return Keyring._(
      keyId: fields.bytes('key_id', keyIdBytes),
      password: _PasswordWrap.decode(fields.child('password')),
      recovery: _RecoveryWrap.decode(fields.child('recovery')),
    );
  }

  static const format = 'privatium-keyring-v1';
  static const keyIdBytes = 16;

  /// Names the data key, here and in the header of every synced file.
  final Uint8List keyId;

  final _PasswordWrap _password;
  final _RecoveryWrap _recovery;

  /// Unlocks the data key. Throws [WrongPassword] if it isn't the password.
  Future<SecureKey> openWithPassword(VaultCrypto crypto, String password) =>
      _password.open(crypto, keyId, password);

  /// Unlocks the data key. Throws [WrongRecoveryCode] if it isn't the code.
  SecureKey openWithRecoveryCode(VaultCrypto crypto, RecoveryCode code) =>
      _recovery.open(crypto, keyId, code);

  /// The same keyring with a new password. The recovery code still works.
  Future<Keyring> withPassword(
    VaultCrypto crypto, {
    required SecureKey dataKey,
    required String password,
    required Argon2Settings settings,
  }) async => Keyring._(
    keyId: keyId,
    password: await _PasswordWrap.seal(
      crypto,
      keyId,
      dataKey,
      password,
      settings,
    ),
    recovery: _recovery,
  );

  /// The same keyring with a new recovery code. The password still works.
  Keyring withRecoveryCode(
    VaultCrypto crypto, {
    required SecureKey dataKey,
    required RecoveryCode recoveryCode,
  }) => Keyring._(
    keyId: keyId,
    password: _password,
    recovery: _RecoveryWrap.seal(crypto, keyId, dataKey, recoveryCode),
  );

  String encode() => const JsonEncoder.withIndent('  ').convert({
    'format': format,
    'key_id': base64Encode(keyId),
    'password': _password.toJson(),
    'recovery': _recovery.toJson(),
  });
}

/// The password or recovery code doesn't open this keyring.
sealed class WrongSecret implements Exception {
  const WrongSecret();
}

final class WrongPassword extends WrongSecret {
  const WrongPassword();
}

final class WrongRecoveryCode extends WrongSecret {
  const WrongRecoveryCode();
}

/// keyring.enc is there but can't be used. [reason] is for the log, and never
/// holds any of the file's contents beyond its format name.
final class KeyringUnreadable implements Exception {
  const KeyringUnreadable(this.reason);

  final String reason;

  @override
  String toString() => 'KeyringUnreadable: $reason';
}

/// keyring.enc on this device.
final class KeyringFile {
  KeyringFile(Directory folder) : _file = File('${folder.path}/keyring.enc');

  final File _file;

  String get path => _file.path;

  bool get exists => _file.existsSync();

  Future<Keyring> read() async {
    final List<int> bytes;
    try {
      bytes = await _file.readAsBytes();
    } on FileSystemException {
      throw const KeyringUnreadable('it could not be opened');
    }
    return Keyring.decode(utf8.decode(bytes, allowMalformed: true));
  }

  /// Replaces the file in one step, so that a crash or a full disk leaves
  /// either the old keyring or the new one, never half of one.
  Future<void> write(Keyring keyring) async {
    final next = File('${_file.path}.new');
    await next.writeAsString(keyring.encode(), flush: true);
    await next.rename(_file.path);
  }

  Future<void> delete() => _file.delete();
}

/// The data key locked with a key that Argon2id makes from the password.
final class _PasswordWrap {
  const _PasswordWrap(this.settings, this.salt, this.nonce, this.wrappedKey);

  static Future<_PasswordWrap> seal(
    VaultCrypto crypto,
    Uint8List keyId,
    SecureKey dataKey,
    String password,
    Argon2Settings settings,
  ) async {
    final salt = crypto.randomBytes(VaultCrypto.saltBytes);
    final nonce = crypto.randomBytes(VaultCrypto.nonceBytes);
    final key = await crypto.passwordKey(
      password,
      salt: salt,
      settings: settings,
    );
    try {
      return _PasswordWrap(
        settings,
        salt,
        nonce,
        crypto.seal(
          dataKey,
          key: key,
          nonce: nonce,
          associatedData: _associatedData(keyId, _name),
        ),
      );
    } finally {
      key.dispose();
    }
  }

  factory _PasswordWrap.decode(_Fields fields) {
    fields.require('kdf', _kdf);
    fields.require('parallelism', Argon2Settings.parallelism);
    return _PasswordWrap(
      Argon2Settings(
        // Limits, so that a tampered file can't make a phone run out of memory
        // or hang. The lower ends are the smallest that Argon2 accepts.
        memoryKib: fields.number('memory_kib', min: 8, max: 1024 * 1024),
        iterations: fields.number('iterations', min: 1, max: 100),
      ),
      fields.bytes('salt', VaultCrypto.saltBytes),
      fields.bytes('nonce', VaultCrypto.nonceBytes),
      fields.bytes('wrapped_key', _wrappedKeyBytes),
    );
  }

  static const _name = 'password';
  static const _kdf = 'argon2id';

  final Argon2Settings settings;
  final Uint8List salt;
  final Uint8List nonce;
  final Uint8List wrappedKey;

  Future<SecureKey> open(
    VaultCrypto crypto,
    Uint8List keyId,
    String password,
  ) async {
    final key = await crypto.passwordKey(
      password,
      salt: salt,
      settings: settings,
    );
    try {
      return crypto.unseal(
            wrappedKey,
            key: key,
            nonce: nonce,
            associatedData: _associatedData(keyId, _name),
          ) ??
          (throw const WrongPassword());
    } finally {
      key.dispose();
    }
  }

  Map<String, Object> toJson() => {
    'kdf': _kdf,
    'memory_kib': settings.memoryKib,
    'iterations': settings.iterations,
    'parallelism': Argon2Settings.parallelism,
    'salt': base64Encode(salt),
    'nonce': base64Encode(nonce),
    'wrapped_key': base64Encode(wrappedKey),
  };
}

/// The data key locked with a key that HKDF makes from the recovery code.
final class _RecoveryWrap {
  const _RecoveryWrap(this.nonce, this.wrappedKey);

  factory _RecoveryWrap.seal(
    VaultCrypto crypto,
    Uint8List keyId,
    SecureKey dataKey,
    RecoveryCode code,
  ) {
    final nonce = crypto.randomBytes(VaultCrypto.nonceBytes);
    final key = crypto.deriveKey(code.entropy, purpose: _purpose);
    try {
      return _RecoveryWrap(
        nonce,
        crypto.seal(
          dataKey,
          key: key,
          nonce: nonce,
          associatedData: _associatedData(keyId, _name),
        ),
      );
    } finally {
      key.dispose();
    }
  }

  factory _RecoveryWrap.decode(_Fields fields) {
    fields.require('kdf', _kdf);
    return _RecoveryWrap(
      fields.bytes('nonce', VaultCrypto.nonceBytes),
      fields.bytes('wrapped_key', _wrappedKeyBytes),
    );
  }

  static const _name = 'recovery';
  static const _kdf = 'hkdf-sha256';
  static const _purpose = 'privatium-recovery-v1';

  final Uint8List nonce;
  final Uint8List wrappedKey;

  SecureKey open(VaultCrypto crypto, Uint8List keyId, RecoveryCode code) {
    final key = crypto.deriveKey(code.entropy, purpose: _purpose);
    try {
      return crypto.unseal(
            wrappedKey,
            key: key,
            nonce: nonce,
            associatedData: _associatedData(keyId, _name),
          ) ??
          (throw const WrongRecoveryCode());
    } finally {
      key.dispose();
    }
  }

  Map<String, Object> toJson() => {
    'kdf': _kdf,
    'nonce': base64Encode(nonce),
    'wrapped_key': base64Encode(wrappedKey),
  };
}

const _wrappedKeyBytes = VaultCrypto.keyBytes + VaultCrypto.tagBytes;

/// The format name, the 16 bytes of the key id, then the wrap's name.
Uint8List _associatedData(Uint8List keyId, String wrap) => Uint8List.fromList([
  ...ascii.encode(Keyring.format),
  ...keyId,
  ...ascii.encode(wrap),
]);

/// Reads values out of decoded JSON, and throws [KeyringUnreadable] for any
/// that are missing or out of shape.
final class _Fields {
  _Fields(Object? json, [this._path = ''])
    : _json = json is Map<String, Object?>
          ? json
          : throw KeyringUnreadable('${_path}object is missing');

  final Map<String, Object?> _json;
  final String _path;

  _Fields child(String name) => _Fields(_json[name], '$_path$name ');

  String text(String name) => _get<String>(name);

  void require(String name, Object expected) {
    if (_json[name] != expected) _fail(name);
  }

  int number(String name, {required int min, required int max}) {
    final value = _get<int>(name);
    return value >= min && value <= max ? value : _fail(name);
  }

  Uint8List bytes(String name, int length) {
    final Uint8List value;
    try {
      value = base64Decode(_get<String>(name));
    } on FormatException {
      return _fail(name);
    }
    return value.length == length ? value : _fail(name);
  }

  T _get<T>(String name) {
    final value = _json[name];
    return value is T ? value : _fail(name);
  }

  Never _fail(String name) =>
      throw KeyringUnreadable('$_path$name is missing or wrong');
}
