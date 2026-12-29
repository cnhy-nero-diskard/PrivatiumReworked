import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/journal_database.dart';
import '../sync/journal_sync.dart';
import '../sync/sealed_file.dart';
import '../sync/sync_engine.dart' show OtherJournal, SyncedKeyring;
import 'biometric_seal.dart';
import 'drafts.dart';
import 'joined_files.dart';
import 'journal_copy.dart';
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

  /// The journal is becoming part of another one. That takes a moment, in which
  /// it can't be used.
  joining,

  /// There is a journal, but keyring.enc is missing or can't be read. Setting
  /// up a new one now would make the old entries unreadable for good.
  damaged,

  /// There is a key for a journal, but the file with the journal is gone or
  /// empty. Opening it would make a new one, as if there had never been anything
  /// in it.
  missing,
}

enum UnlockedWith { setup, password, recoveryCode, biometrics }

/// Guards the journal: holds its key while it is open, and nothing when it is
/// locked.
class Vault extends ChangeNotifier implements SyncedKeyring {
  Vault._(
    this._crypto,
    this._biometrics,
    this._settings,
    Directory folder,
    DateTime Function() now,
  ) : _keyringFile = KeyringFile(folder),
      _journalFile = File('${folder.path}/journal.db'),
      _startingFile = File('${folder.path}/starting'),
      _draftFiles = DraftFiles(folder),
      _biometricFile = File('${folder.path}/biometric.key'),
      _joinedFiles = JoinedFiles(folder),
      _journalCopy = JournalCopy(folder, now: now);

  /// Looks at what is in [folder], which holds everything the app stores.
  static Future<Vault> open({
    required Directory folder,
    required VaultCrypto crypto,
    required BiometricSeal biometrics,
    Argon2Settings settings = Argon2Settings.standard,
    DateTime Function() now = DateTime.now,
  }) async {
    await folder.create(recursive: true);
    final vault = Vault._(crypto, biometrics, settings, folder, now);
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

  /// There from before keyring.enc is written until there is a journal to go with
  /// it. If the app is stopped in between, it tells that nothing was lost.
  final File _startingFile;

  final DraftFiles _draftFiles;

  /// The key id and data key, sealed by [_biometrics]. It exists only while
  /// biometric unlock is on.
  final File _biometricFile;

  final JoinedFiles _joinedFiles;
  final JournalCopy _journalCopy;

  VaultStatus _status = VaultStatus.empty;
  VaultStatus get status => _status;

  /// Where keyring.enc is, or should be.
  String get keyringPath => _keyringFile.path;

  /// Where the journal is, or should be.
  String get journalPath => _journalFile.path;

  Keyring? _keyring;
  SecureKey? _dataKey;

  FileSealer? _sealer;

  /// Seals what the journal's devices send each other. It can only be used while
  /// the journal is open.
  FileSealer get sealer =>
      _sealer ?? (throw StateError('The journal is locked.'));

  NewJournal? _newJournal;

  /// The journal that is being set up, once it has a password.
  NewJournal? get newJournal => _newJournal;

  bool _setupTimedOut = false;

  /// Whether the last try at setup was dropped by [lock].
  bool get setupTimedOut => _setupTimedOut;

  /// Whether there is a key in memory, so that the app shouldn't be left alone
  /// for long.
  bool get holdsKey =>
      _status == VaultStatus.unlocked ||
      _status == VaultStatus.joining ||
      _newJournal != null;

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
    await _joinedFiles.drop();
    await _joinedFiles.finish();
    _biometricsOn = _biometricFile.existsSync();
    if (_keyringFile.exists) {
      try {
        _keyring = await _keyringFile.read();
        _status = _isJournalGone ? VaultStatus.missing : VaultStatus.locked;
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

  /// Whether there was a journal that isn't there now. SQLite takes an empty file
  /// for a new one.
  bool get _isJournalGone {
    final FileStat(:type, :size) = _journalFile.statSync();
    final isThere = type != FileSystemEntityType.notFound && size > 0;
    return !isThere && !_startingFile.existsSync();
  }

  /// Gives up on the journal that is [VaultStatus.missing]. The next unlock makes
  /// an empty one, with the same key. So it can still get everything that the
  /// other devices have.
  Future<void> startEmpty() => _inTurn(() async {
    if (_status != VaultStatus.missing) return;
    await _startingFile.writeAsBytes(const [], flush: true);
    _status = VaultStatus.locked;
    notifyListeners();
  });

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
    await _begin(journal._keyring, journal._dataKey.copy(), UnlockedWith.setup);
    _dropNewJournal();
  });

  /// Writes keyring.enc and opens a journal with nothing in it.
  Future<void> _begin(
    Keyring keyring,
    SecureKey dataKey,
    UnlockedWith how,
  ) async {
    if (_status != VaultStatus.empty ||
        _keyringFile.exists ||
        _journalFile.existsSync()) {
      dataKey.dispose();
      throw StateError('There is already a journal here.');
    }
    try {
      await _startingFile.writeAsBytes(const [], flush: true);
      await _keyringFile.write(keyring);
    } catch (_) {
      dataKey.dispose();
      if (_startingFile.existsSync()) await _startingFile.delete();
      rethrow;
    }
    _keyring = keyring;
    try {
      await _open(dataKey, how);
    } catch (_) {
      // Such as a full disk. Nothing has been written in the journal yet, so
      // take these files away again and let setup have another try.
      await _keyringFile.delete();
      if (_journalFile.existsSync()) await _journalFile.delete();
      if (_startingFile.existsSync()) await _startingFile.delete();
      rethrow;
    }
  }

  // Together with other devices

  /// Whether [keyring] is for the journal that is open.
  bool isFor(Keyring keyring) =>
      _status == VaultStatus.unlocked &&
      listEquals(keyring.keyId, _keyring!.keyId);

  int _keyringChanges = 0;

  /// Goes up when the password or the recovery code was changed here, which the
  /// other devices have to hear about.
  int get keyringChanges => _keyringChanges;

  @override
  Uint8List sharedKeyring() {
    final dataKey = _dataKey ?? (throw StateError('The journal is locked.'));
    return utf8.encode(_keyring!.signed(_crypto, dataKey).encode());
  }

  @override
  Future<void> mergeKeyring(Uint8List shared) => _inTurn(() async {
    final dataKey = _dataKey ?? (throw StateError('The journal is locked.'));
    final there = Keyring.decode(utf8.decode(shared, allowMalformed: true));
    if (!isFor(there)) throw const OtherJournal();
    // Also if someone has tampered with it.
    if (!there.isGenuine(_crypto, dataKey)) return;
    final merged = _keyring!.mergedWith(there, _crypto, dataKey);
    if (merged.encode() != _keyring!.encode()) await _replaceKeyring(merged);
  });

  /// Opens the journal that [keyring] is for, which another device has made. Its
  /// entries come with the next sync.
  ///
  /// If there is a journal on this device already, that becomes part of the other
  /// one. From then on it opens like that one, and no longer with its own
  /// password or recovery code. This takes [ownPassword], or anyone who finds
  /// the journal open could give themselves a way in, and shut out the others.
  ///
  /// Throws [WrongPassword] if it isn't the other journal's password, and
  /// [WrongOwnPassword] if the other one isn't right.
  Future<void> joinWithPassword(
    Keyring keyring,
    String password, {
    String? ownPassword,
  }) => _join(
    keyring,
    () => keyring.openWithPassword(_crypto, password),
    UnlockedWith.password,
    ownPassword: ownPassword,
  );

  /// Like [joinWithPassword], but throws [WrongRecoveryCode].
  Future<void> joinWithRecoveryCode(
    Keyring keyring,
    RecoveryCode code, {
    String? ownPassword,
  }) => _join(
    keyring,
    () async => keyring.openWithRecoveryCode(_crypto, code),
    UnlockedWith.recoveryCode,
    ownPassword: ownPassword,
  );

  Future<void> _join(
    Keyring keyring,
    Future<SecureKey> Function() open,
    UnlockedWith how, {
    required String? ownPassword,
  }) async {
    final dataKey = await open();
    if (!keyring.isGenuine(_crypto, dataKey)) {
      dataKey.dispose();
      throw const KeyringUnreadable('its check is wrong');
    }
    if (_status != VaultStatus.unlocked) {
      return _inTurn(() => _begin(keyring, dataKey, how));
    }
    final SecureKey oldKey;
    try {
      oldKey = await _keyring!.openWithPassword(_crypto, ownPassword ?? '');
    } catch (error) {
      dataKey.dispose();
      if (error is WrongPassword) throw const WrongOwnPassword();
      rethrow;
    }
    if (_status != VaultStatus.unlocked) {
      dataKey.dispose();
      oldKey.dispose();
      throw StateError('The journal is locked.');
    }
    final database = _database!;
    final openedWith = _unlockedWith!;
    _close(VaultStatus.joining);
    await _inTurn(() async {
      try {
        // After whatever was still being written.
        await database.close();
        await _prepareJoined(keyring, oldKey, dataKey);
        await _joinedFiles.use();
      } catch (_) {
        // The journal is still as it was, so go on with that.
        dataKey.dispose();
        try {
          await _joinedFiles.drop();
        } on FileSystemException {
          // Nothing reads what is left there, and the next time it is replaced.
        }
        await _reopen(oldKey, openedWith);
        rethrow;
      }
      try {
        await _resealDrafts(
          FileSealer(_crypto, oldKey, _keyring!.keyId),
          FileSealer(_crypto, dataKey, keyring.keyId),
        );
      } on FileSystemException {
        // They stay as they are, and the journal counts for more.
      } finally {
        oldKey.dispose();
      }
      try {
        // Its key is the one of the journal that was here.
        await turnOffBiometrics();
        await _joinedFiles.finish();
      } catch (_) {
        // Both files are there, but not where they belong. Trying again gets
        // them there, and so does the next start.
        dataKey.dispose();
        _status = VaultStatus.damaged;
        notifyListeners();
        rethrow;
      }
      _keyring = keyring;
      await _reopen(dataKey, how);
    });
  }

  /// Opens the journal that [_join] has closed. If that fails, it is locked.
  Future<void> _reopen(SecureKey dataKey, UnlockedWith how) async {
    _status = VaultStatus.locked;
    try {
      await _open(dataKey, how);
    } catch (_) {
      notifyListeners();
      rethrow;
    }
  }

  /// Makes a copy of the journal that has the key of the one it is joining, and
  /// in which every record is new to the others.
  Future<void> _prepareJoined(
    Keyring keyring,
    SecureKey oldKey,
    SecureKey newKey,
  ) async {
    await _joinedFiles.prepare(keyring);
    final key = _journalKey(oldKey);
    final next = _journalKey(newKey);
    try {
      final database = await key.runUnlockedAsync(
        (key) => next.runUnlockedAsync(
          (next) => JournalDatabase.openWithNewKey(
            _joinedFiles.journal,
            key: key,
            newKey: next,
          ),
        ),
      );
      try {
        await JournalSync(database).startOver();
        await database.writeMeta(_dataKeyIdRow, _idOf(keyring));
      } finally {
        await database.close();
      }
      // This is about to replace the only copy of what someone wrote.
      final again = await next.runUnlockedAsync(
        (next) => JournalDatabase.open(_joinedFiles.journal, key: next),
      );
      try {
        await again.check();
      } finally {
        await again.close();
      }
    } finally {
      key.dispose();
      next.dispose();
    }
  }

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

  final _pages = <DraftPage>{};

  /// From now on, what is on [page] is kept if it can't be saved when the journal
  /// locks by itself.
  void addPage(DraftPage page) => _pages.add(page);
  void removePage(DraftPage page) => _pages.remove(page);

  /// Seals what the pages haven't saved, while there still is a key.
  List<_Draft> _sealDrafts() {
    final drafts = <_Draft>[];
    for (final page in _pages) {
      try {
        if (page.draft case final draft?) {
          final name = DraftFiles.newName();
          drafts.add((
            page: page,
            name: name,
            sealed: _sealer!.seal(name, SealedType.draft, draft),
          ));
        }
      } catch (error) {
        // Whatever it is, it must not keep the journal open.
        debugPrint('${error.runtimeType}');
      }
    }
    return drafts;
  }

  /// Keeps those of [drafts] that can't be saved now either. Until that is known
  /// it keeps all of them, as the system can end the app at any time.
  Future<void> _keepDrafts(List<_Draft> drafts) async {
    for (final (page: _, :name, :sealed) in drafts) {
      await _draftFiles.keep(name, sealed);
    }
    for (final (:page, :name, sealed: _) in drafts) {
      if (await page.lastSave) await _draftFiles.drop(name);
    }
  }

  /// Whether something that was kept when the journal locked couldn't even be
  /// written in a file. It is gone once the app is.
  bool get hasDraftsOnlyInMemory => _draftFiles.hasOnlyInMemory;

  /// Hands everything that was kept when the journal locked to [save], and
  /// forgets it once that has worked. Null if there was nothing.
  ///
  /// [save] throws a [FormatException] if it can't make anything of it.
  Future<RecoveredDrafts?> recoverDrafts(
    Future<void> Function(Map<String, Object?> draft) save,
  ) async {
    var saved = 0;
    var lost = 0;
    Object? failure;
    for (final (name, sealed) in await _draftFiles.all()) {
      try {
        await save(sealer.open(name, SealedType.draft, sealed));
        saved++;
      } on SealedFileException {
        lost++;
      } on FormatException {
        lost++;
      } catch (error) {
        failure ??= error;
        // There may be room for it by now.
        await _draftFiles.keep(name, sealed);
        continue;
      }
      await _draftFiles.drop(name);
    }
    if (saved == 0 && lost == 0 && failure == null) return null;
    return (
      saved: saved,
      lost: lost,
      failure: failure,
      isOnlyInMemory: _draftFiles.hasOnlyInMemory,
    );
  }

  /// For when the journal gets another key.
  Future<void> _resealDrafts(FileSealer from, FileSealer to) async {
    for (final (name, sealed) in await _draftFiles.all()) {
      try {
        final draft = from.open(name, SealedType.draft, sealed);
        await _draftFiles.keep(name, to.seal(name, SealedType.draft, draft));
      } on SealedFileException {
        // Nobody can read it, and recoverDrafts says so.
      }
    }
  }

  /// Takes the journal off the screen at once, drops the key and closes the
  /// file. During setup, it drops the [newJournal] with its recovery code.
  ///
  /// Whoever does this [byHand] was told if something couldn't be saved. If
  /// nobody was, that is kept for [recoverDrafts].
  Future<void> lock({bool byHand = false}) async {
    if (_newJournal != null) {
      // If create is using it, this waits, and then locks what it made.
      await _inTurn(() async {
        if (_newJournal == null) return;
        _setupTimedOut = true;
        startOver();
      });
    }
    // That ends with a journal that is open.
    if (_status == VaultStatus.joining) await _inTurn(() async {});
    if (_status != VaultStatus.unlocked) return;
    final database = _database!;
    _lockedByHand = byHand;
    final drafts = byHand ? const <_Draft>[] : _sealDrafts();
    _close(VaultStatus.locked);
    await _inTurn(() async {
      try {
        await _keepDrafts(drafts);
      } finally {
        await database.close();
      }
    });
  }

  /// Drops everything that is there while the journal is open, except for its
  /// file. That still has to be closed.
  void _close(VaultStatus status) {
    _sealer!.close();
    _sealer = null;
    _dataKey!.dispose();
    _dataKey = null;
    _database = null;
    _unlockedWith = null;
    _status = status;
    notifyListeners();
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
        await _changeKeyring(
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

  /// Counts once it is written, and stays as it was if that fails. Of several in
  /// a row, the last one that could be written counts.
  Future<void> setAutoLockAfter(Duration value) async {
    // The one that is open now. If it locks before it is this one's turn, it
    // closes after that.
    final database = this.database;
    await _inTurn(() async {
      await database.writeMeta(_autoLockRow, '${value.inMinutes}');
      if (_database != database) return;
      _autoLockAfter = value;
      notifyListeners();
    });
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
      // It can have gone since the app looked.
      if (_isJournalGone) {
        _status = VaultStatus.missing;
        notifyListeners();
        throw const JournalMissing();
      }
      final key = _journalKey(dataKey);
      try {
        database = await key.runUnlockedAsync(
          (bytes) => JournalDatabase.open(
            _journalFile,
            key: bytes,
            beforeUpgrade: (tables) =>
                _journalCopy.make(_journalFile, tables: tables),
          ),
        );
      } finally {
        key.dispose();
      }
      try {
        await _readSettings(database);
        if (_startingFile.existsSync()) await _startingFile.delete();
        await _journalCopy.dropOld();
      } catch (_) {
        await database.close();
        rethrow;
      }
    } catch (_) {
      dataKey.dispose();
      rethrow;
    }
    _dataKey = dataKey;
    _sealer = FileSealer(_crypto, dataKey, _keyring!.keyId);
    _database = database;
    _unlockedWith = how;
    _lockedByHand = false;
    _status = VaultStatus.unlocked;
    notifyListeners();
  }

  /// The key that SQLCipher gets.
  SecureKey _journalKey(SecureKey dataKey) => dataKey.runUnlockedSync(
    (bytes) => _crypto.deriveKey(bytes, purpose: _journalKeyPurpose),
  );

  /// The key id of [keyring] in hex.
  static String _idOf(Keyring keyring) =>
      [for (final byte in keyring.keyId) byte.toRadixString(16).padLeft(2, '0')]
          .join();

  Future<void> _readSettings(JournalDatabase database) async {
    if (await database.readMeta(_dataKeyIdRow) == null) {
      await database.writeMeta(_dataKeyIdRow, _idOf(_keyring!));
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
          await _changeKeyring(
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

  Future<void> _changeKeyring(Keyring keyring) async {
    await _replaceKeyring(keyring);
    _keyringChanges++;
    notifyListeners();
  }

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

typedef _Draft = ({DraftPage page, String name, Uint8List sealed});

/// A journal that has keys but isn't written yet. See [Vault.prepare].
final class NewJournal {
  NewJournal._(this._dataKey, this._keyring, this.recoveryCode);

  final SecureKey _dataKey;
  final Keyring _keyring;
  final RecoveryCode recoveryCode;
}
