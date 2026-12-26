import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/journal_database.dart';
import 'biometric_seal.dart';
import 'keyring.dart';
import 'recovery_code.dart';
import 'vault_crypto.dart';

enum VaultStatus {
  /// There is no journal on this device yet.
  empty,

  /// There is a journal, and its key is not in memory.
  locked,

  /// The journal is open.
  unlocked,

  /// There is a journal, but keyring.enc is missing or can't be read. Setting
  /// up a new one now would make the old entries unreadable for good.
  damaged,
}

enum UnlockedWith { setup, password, recoveryCode, biometrics }

/// Guards the journal: holds its key while it is open, and nothing when it is
/// locked.
class Vault extends ChangeNotifier {
  Vault._(this._crypto, this._biometrics, this._settings, Directory folder)
    : _keyringFile = KeyringFile(folder),
      _journalFile = File('${folder.path}/journal.db'),
      _biometricFile = File('${folder.path}/biometric.key');

  /// Looks at what is in [folder], which holds everything the app stores.
  static Future<Vault> open({
    required Directory folder,
    required VaultCrypto crypto,
    required BiometricSeal biometrics,
    Argon2Settings settings = Argon2Settings.standard,
  }) async {
    await folder.create(recursive: true);
    final vault = Vault._(crypto, biometrics, settings, folder);
    await vault.reload();
    return vault;
  }

  static const autoLockChoices = [
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];
  static const _defaultAutoLock = Duration(minutes: 5);

  static const _journalKeyPurpose = 'privatium-sqlcipher-v1';
  static const _dataKeyIdRow = 'data_key_id';
  static const _autoLockRow = 'auto_lock_minutes';
  static const _biometricsDeclinedRow = 'biometrics_declined';

  final VaultCrypto _crypto;
  final BiometricSeal _biometrics;
  final Argon2Settings _settings;
  final KeyringFile _keyringFile;
  final File _journalFile;

  /// The key id and data key, sealed by [_biometrics]. It exists only while
  /// biometric unlock is on.
  final File _biometricFile;

  VaultStatus _status = VaultStatus.empty;
  VaultStatus get status => _status;

  /// Where keyring.enc is, or should be.
  String get keyringPath => _keyringFile.path;

  Keyring? _keyring;
  SecureKey? _dataKey;

  NewJournal? _newJournal;

  /// The journal that is being set up, once it has a password.
  NewJournal? get newJournal => _newJournal;

  bool _setupTimedOut = false;

  /// Whether the last try at setup was dropped by [lock].
  bool get setupTimedOut => _setupTimedOut;

  /// Whether there is a key in memory, so that the app shouldn't be left alone
  /// for long.
  bool get holdsKey => _status == VaultStatus.unlocked || _newJournal != null;

  JournalDatabase? _database;
  JournalDatabase get database =>
      _database ?? (throw StateError('The journal is locked.'));

  UnlockedWith? _unlockedWith;

  /// How the journal was opened, or null while it is locked.
  UnlockedWith? get unlockedWith => _unlockedWith;

  bool _lockedByHand = false;

  /// Whether someone pressed Lock, rather than the app locking by itself.
  bool get lockedByHand => _lockedByHand;

  Duration _autoLockAfter = _defaultAutoLock;

  /// How long the app may stay in the background before it locks.
  Duration get autoLockAfter => _autoLockAfter;

  bool _biometricsOn = false;
  bool get biometricsOn => _biometricsOn;

  Future<void> reload() async {
    _biometricsOn = _biometricFile.existsSync();
    if (_keyringFile.exists) {
      try {
        _keyring = await _keyringFile.read();
        _status = VaultStatus.locked;
      } on KeyringUnreadable catch (error) {
        debugPrint('$error');
        _status = VaultStatus.damaged;
      }
    } else {
      _status = _journalFile.existsSync()
          ? VaultStatus.damaged
          : VaultStatus.empty;
    }
    notifyListeners();
  }

  /// Makes the keys for a [newJournal], in memory only. Nothing is written until
  /// [create], once the recovery code has been confirmed, so stopping halfway
  /// can't leave behind a journal whose code nobody has seen.
  Future<void> prepare(String password) async {
    final dataKey = _crypto.newKey();
    final recoveryCode = _newRecoveryCode();
    final Keyring keyring;
    try {
      keyring = await Keyring.create(
        _crypto,
        dataKey: dataKey,
        password: password,
        recoveryCode: recoveryCode,
        settings: _settings,
      );
    } catch (_) {
      dataKey.dispose();
      rethrow;
    }
    _dropNewJournal();
    _newJournal = NewJournal._(dataKey, keyring, recoveryCode);
    _setupTimedOut = false;
    notifyListeners();
  }

  /// Forgets the [newJournal], to choose another password.
  void startOver() {
    _dropNewJournal();
    notifyListeners();
  }

  /// Writes keyring.enc and opens the [newJournal].
  Future<void> create() => _inTurn(() async {
    final journal = _newJournal;
    if (journal == null) throw StateError('There is no new journal.');
    if (_status != VaultStatus.empty ||
        _keyringFile.exists ||
        _journalFile.existsSync()) {
      throw StateError('There is already a journal here.');
    }
    await _keyringFile.write(journal._keyring);
    _keyring = journal._keyring;
    try {
      await _open(journal._dataKey.copy(), UnlockedWith.setup);
    } catch (_) {
      // Such as a full disk. Nothing has been written in the journal yet, so
      // take these files away again and let setup have another try.
      await _keyringFile.delete();
      if (_journalFile.existsSync()) await _journalFile.delete();
      rethrow;
    }
    _dropNewJournal();
  });

  /// Throws [WrongPassword] if it isn't the password.
  Future<void> unlockWithPassword(String password) async => _unlock(
    await _keyring!.openWithPassword(_crypto, password),
    UnlockedWith.password,
  );

  /// Throws [WrongRecoveryCode] if it is some other journal's code.
  Future<void> unlockWithRecoveryCode(RecoveryCode code) async => _unlock(
    _keyring!.openWithRecoveryCode(_crypto, code),
    UnlockedWith.recoveryCode,
  );

  /// Throws a [BiometricException] if the prompt doesn't end in an unlock. If
  /// the seal can't be opened any more, this also turns biometric unlock off.
  Future<void> unlockWithBiometrics() async {
    final SecureKey dataKey;
    try {
      dataKey = _readSealed(await _biometrics.open(await _readBiometricFile()));
    } on BiometricException catch (error) {
      if (error.problem == BiometricProblem.invalidated) {
        await turnOffBiometrics();
      }
      rethrow;
    }
    await _unlock(dataKey, UnlockedWith.biometrics);
  }

  /// Takes the journal off the screen at once, drops the key and closes the
  /// file. During setup, it drops the [newJournal] with its recovery code.
  Future<void> lock({bool byHand = false}) async {
    if (_newJournal != null) {
      // If create is using it, this waits, and then locks what it made.
      await _inTurn(() async {
        if (_newJournal == null) return;
        _setupTimedOut = true;
        startOver();
      });
    }
    if (_status != VaultStatus.unlocked) return;
    final database = _database!;
    _dataKey!.dispose();
    _dataKey = null;
    _database = null;
    _unlockedWith = null;
    _lockedByHand = byHand;
    _status = VaultStatus.locked;
    notifyListeners();
    await _inTurn(database.close);
  }

  /// Throws [WrongPassword] if [current] isn't the password.
  Future<void> changePassword({
    required String current,
    required String next,
  }) async {
    final dataKey = await _keyring!.openWithPassword(_crypto, current);
    await _setPassword(next, dataKey);
  }

  /// Sets a password without the old one, for someone who has just proved who
  /// they are with the recovery code.
  Future<void> replaceForgottenPassword(String next) async {
    if (_unlockedWith != UnlockedWith.recoveryCode) {
      throw StateError('Only the recovery code can replace the password.');
    }
    await _setPassword(next, _dataKey!.copy());
    if (_status == VaultStatus.unlocked) {
      _unlockedWith = UnlockedWith.password;
      notifyListeners();
    }
  }

  /// Makes a new recovery code to show. The old one works until
  /// [useRecoveryCode]. Throws [WrongPassword] if [password] is wrong.
  Future<RecoveryCode> newRecoveryCode({required String password}) async {
    (await _keyring!.openWithPassword(_crypto, password)).dispose();
    return _newRecoveryCode();
  }

  /// Makes [code] the recovery code, in place of the old one.
  Future<void> useRecoveryCode(RecoveryCode code) {
    // A copy, in case the app locks before it is this one's turn.
    final dataKey = _dataKey!.copy();
    return _inTurn(() async {
      try {
        await _replaceKeyring(
          _keyring!.withRecoveryCode(
            _crypto,
            dataKey: dataKey,
            recoveryCode: code,
          ),
        );
      } finally {
        dataKey.dispose();
      }
    });
  }

  Future<bool> biometricsAvailable() => _biometrics.isAvailable();

  /// Whether to suggest biometric unlock: the device has it, it is off, and
  /// nobody has said no to it before.
  Future<bool> shouldOfferBiometrics() async =>
      !_biometricsOn &&
      await database.readMeta(_biometricsDeclinedRow) == null &&
      await biometricsAvailable();

  Future<void> declineBiometrics() =>
      database.writeMeta(_biometricsDeclinedRow, 'yes');

  /// Throws [WrongPassword] if [password] isn't the password, and a
  /// [BiometricException] if the rest doesn't work out.
  Future<void> turnOnBiometrics({required String password}) async {
    final dataKey = await _keyring!.openWithPassword(_crypto, password);
    final secret = Uint8List(Keyring.keyIdBytes + VaultCrypto.keyBytes)
      ..setAll(0, _keyring!.keyId);
    dataKey
      ..runUnlockedSync((bytes) => secret.setAll(Keyring.keyIdBytes, bytes))
      ..dispose();
    try {
      final sealed = await _biometrics.seal(secret);
      await _biometricFile.writeAsBytes(sealed, flush: true);
    } finally {
      secret.fillRange(0, secret.length, 0);
    }
    _biometricsOn = true;
    notifyListeners();
  }

  Future<void> turnOffBiometrics() async {
    if (_biometricFile.existsSync()) await _biometricFile.delete();
    _biometricsOn = false;
    notifyListeners();
    try {
      await _biometrics.forget();
    } on BiometricException {
      // What it could open is already gone.
    }
  }

  Future<void> setAutoLockAfter(Duration value) async {
    _autoLockAfter = value;
    notifyListeners();
    await database.writeMeta(_autoLockRow, '${value.inMinutes}');
  }

  Future<void> _unlock(SecureKey dataKey, UnlockedWith how) =>
      _inTurn(() async {
        if (_status != VaultStatus.locked) {
          // Another way in was quicker, such as a fingerprint while the
          // password was being checked.
          dataKey.dispose();
          return;
        }
        await _open(dataKey, how);
      });

  /// Opens the journal with [dataKey], which now belongs to the vault.
  Future<void> _open(SecureKey dataKey, UnlockedWith how) async {
    final JournalDatabase database;
    try {
      final key = dataKey.runUnlockedSync(
        (bytes) => _crypto.deriveKey(bytes, purpose: _journalKeyPurpose),
      );
      try {
        database = await key.runUnlockedAsync(
          (bytes) => JournalDatabase.open(_journalFile, key: bytes),
        );
      } finally {
        key.dispose();
      }
      try {
        await _readSettings(database);
      } catch (_) {
        await database.close();
        rethrow;
      }
    } catch (_) {
      dataKey.dispose();
      rethrow;
    }
    _dataKey = dataKey;
    _database = database;
    _unlockedWith = how;
    _lockedByHand = false;
    _status = VaultStatus.unlocked;
    notifyListeners();
  }

  Future<void> _readSettings(JournalDatabase database) async {
    if (await database.readMeta(_dataKeyIdRow) == null) {
      final id = [
        for (final byte in _keyring!.keyId)
          byte.toRadixString(16).padLeft(2, '0'),
      ];
      await database.writeMeta(_dataKeyIdRow, id.join());
    }
    final minutes = int.tryParse(await database.readMeta(_autoLockRow) ?? '');
    _autoLockAfter = autoLockChoices.firstWhere(
      (choice) => choice.inMinutes == minutes,
      orElse: () => _defaultAutoLock,
    );
  }

  void _dropNewJournal() {
    _newJournal?._dataKey.dispose();
    _newJournal = null;
  }

  Future<void> _setPassword(String password, SecureKey dataKey) =>
      _inTurn(() async {
        try {
          await _replaceKeyring(
            await _keyring!.withPassword(
              _crypto,
              dataKey: dataKey,
              password: password,
              settings: _settings,
            ),
          );
        } finally {
          dataKey.dispose();
        }
      });

  Future<void> _replaceKeyring(Keyring keyring) async {
    await _keyringFile.write(keyring);
    _keyring = keyring;
  }

  Future<Uint8List> _readBiometricFile() async {
    try {
      return await _biometricFile.readAsBytes();
    } on PathNotFoundException {
      throw const BiometricException(BiometricProblem.invalidated);
    }
  }

  /// Checks that [secret] is this journal's data key, and wipes it.
  SecureKey _readSealed(Uint8List secret) {
    const length = Keyring.keyIdBytes + VaultCrypto.keyBytes;
    if (secret.length != length ||
        !listEquals(secret.sublist(0, Keyring.keyIdBytes), _keyring!.keyId)) {
      secret.fillRange(0, secret.length, 0);
      throw const BiometricException(BiometricProblem.invalidated);
    }
    return _crypto.protect(Uint8List.sublistView(secret, Keyring.keyIdBytes));
  }

  RecoveryCode _newRecoveryCode() =>
      RecoveryCode(_crypto.randomBytes(RecoveryCode.entropyBytes));

  Future<void> _lastTurn = Future.value();

  /// Runs [action] once the ones before it are done, so that opening, closing
  /// and rewriting files never overlap.
  Future<T> _inTurn<T>(Future<T> Function() action) {
    final turn = _lastTurn.then((_) => action());
    _lastTurn = turn.then((_) {}, onError: (_) {});
    return turn;
  }
}

/// A journal that has keys but isn't written yet. See [Vault.prepare].
final class NewJournal {
  NewJournal._(this._dataKey, this._keyring, this.recoveryCode);

  final SecureKey _dataKey;
  final Keyring _keyring;
  final RecoveryCode recoveryCode;
}
