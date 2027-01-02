import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/widgets.dart';

import '../data/journal_database.dart';
import '../vault/keyring.dart';
import '../vault/recovery_code.dart';
import '../vault/vault.dart';
import 'journal_sync.dart';
import 'sealed_changes.dart';
import 'sealed_file.dart';
import 'storage.dart';
import 'sync_account.dart';
import 'sync_engine.dart';
import 'sync_files.dart';
import 'this_device.dart';

/// Keeps the journal the same on all of someone's devices.
///
/// By the plan's Timing, it syncs when the journal is opened and when someone
/// comes back to it, when they leave it, and when they press a button. There is
/// one sync at a time, and it never holds up what is being written.
final class Sync extends ChangeNotifier with WidgetsBindingObserver {
  Sync(
    this._vault,
    this._account, {
    this._thisDevice = thisDevice,
    this._now = DateTime.now,
  });

  /// Locking doesn't wait longer than this for what is still to be sealed.
  static const _sealWithin = Duration(seconds: 2);

  final Vault _vault;
  final SyncAccount _account;
  final Future<DeviceInfo> Function() _thisDevice;
  final DateTime Function() _now;

  /// Null while the journal is locked.
  _Session? _session;

  /// What [connect] is doing, until that is done.
  _Connecting? _connecting;

  /// The journal that this device is becoming part of.
  FoundJournal? _joining;

  bool _isAway = false;

  /// What is on its way since the journal was locked.
  ({SyncStorage storage, Future<void> done})? _sending;

  void start() {
    WidgetsBinding.instance.addObserver(this);
    _vault.addListener(_onVaultChange);
    _onVaultChange();
  }

  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    _vault.removeListener(_onVaultChange);
    _session?.close();
    _session = null;
    _sending?.storage.close();
  }

  // What there is to show

  /// Whether this copy of the app can sync at all.
  bool get isAvailable => _account.isAvailable;

  /// Whether someone has signed in. Never while the journal is locked.
  bool get isOn => _session?.storage != null;

  /// Whether the journal has said if it syncs. Until then, [isOn] can be wrong.
  bool get isRead => _session?.isRead ?? false;

  bool get isRunning => _session?.running != null;

  /// How far it is, if it is getting or sending files right now.
  SyncProgress? get progress => _session?.progress;

  /// When everything was last in step, or null if it never was.
  DateTime? get lastDone => _session?.lastDone;

  /// Why the last sync has failed, or why joining another journal has. Null if
  /// all is well.
  Object? get failure => _session?.failure;

  /// What someone should know, although the last sync has worked.
  List<SyncProblem> get problems => [
    if (_session case final session?) ...[
      ...session.stuck,
      for (final MapEntry(:key, :value) in session.clocks.entries)
        WrongClock(key, value),
    ],
  ];

  /// The devices that share this journal, by their ids.
  Map<String, DeviceInfo> get devices => _session?.devices ?? const {};

  /// Which of the [devices] this is. Null until that is known.
  String? get deviceId => _session?.deviceId;

  /// What the shared folder has said about the newest version of the app. Null if
  /// there is nothing, and while this device doesn't sync.
  KnownUpdate? get update => isOn ? _session?.update : null;

  // When to sync

  void _onVaultChange() {
    final database = _vault.status == VaultStatus.unlocked
        ? _vault.database
        : null;
    if (database != _session?.database) {
      _session?.close();
      _session = database == null
          ? null
          : _Session(database, _vault.sealer, _vault.keyringChanges, _now);
      if (_session case final session?) unawaited(_begin(session));
      notifyListeners();
    } else if (_session case final session?
        when session.keyringChanges != _vault.keyringChanges) {
      // The others need the new password.
      session.keyringChanges = _vault.keyringChanges;
      unawaited(sync());
    }
  }

  Future<void> _begin(_Session session) async {
    final journal = session.journal;
    final found = _joining;
    try {
      if (found != null && _vault.isFor(found._keyring)) {
        await journal.rememberSignIn(found._signIn);
      }
      final signIn = await journal.signIn();
      session
        ..deviceId = await journal.deviceId()
        ..lastDone = await journal.lastDone()
        ..clocks = await journal.wrongClocks()
        ..devices = await _devicesOf(journal)
        ..update = await journal.update()
        ..isRead = true;
      if (session.isClosed) return;
      if (signIn != null && !isOn && isAvailable) {
        _open(session, signIn);
        unawaited(sync());
      }
    } catch (error, stack) {
      session.isRead = true;
      _fail(session, error, stack);
    }
    _changed(session);
  }

  /// What the devices have said about themselves, and for this one what it would
  /// say now. The others only get that with the next sync, such as after an
  /// update of the app.
  Future<Map<String, DeviceInfo>> _devicesOf(JournalSync journal) async {
    final devices = await journal.devices();
    final me = await journal.deviceId();
    return {...devices, if (devices.containsKey(me)) me: await _thisDevice()};
  }

  void _open(_Session session, String signIn) => session
    ..stopSync()
    ..signIn = signIn
    ..storage = _account.open(signIn)
    // What is open is only saved once someone has left.
    ..changes = session.database
        .tableUpdates(TableUpdateQuery.onTable(session.database.outbox))
        .listen((_) => _sendIfAway());

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isAway = state != AppLifecycleState.resumed;
    if (isAway == _isAway) return;
    _isAway = isAway;
    unawaited(_sync(isLeaving: isAway));
  }

  void _sendIfAway() {
    if (_isAway) unawaited(_sync(isLeaving: true));
  }

  /// Syncs, and once more if a sync is running already. This never fails, but
  /// see [failure].
  Future<void> sync() => _sync(isLeaving: false);

  /// Like [sync], and sends the whole journal along. That helps the others if a
  /// file is damaged.
  Future<void> sendEverything() {
    _session?.sendsAll = true;
    return sync();
  }

  Future<void> _sync({required bool isLeaving}) async {
    final session = _session;
    if (session == null || session.storage == null) return;
    session.wanted = (session.wanted ?? true) && isLeaving;
    if (session.running == null) {
      session.running = _run(session);
      _changed(session);
    }
    await session.running;
  }

  Future<void> _run(_Session session) async {
    // What was on its way when the journal was locked comes first.
    if (_sending case (:final storage, :final done)?) {
      storage.close();
      await done;
    }
    while (session.wanted != null) {
      final isLeaving = session.wanted!;
      session.wanted = null;
      await _runOnce(session, isLeaving: isLeaving);
    }
    // Right after the last look, or something could be wanted in between.
    session.running = null;
    _changed(session);
  }

  Future<void> _runOnce(_Session session, {required bool isLeaving}) async {
    final storage = session.storage;
    final journal = session.journal;
    bool isOver() => session.isClosed || session.storage != storage;
    final sendsAll = session.sendsAll && !isLeaving;
    try {
      if (isLeaving && !await journal.hasChanges()) return;
      final device = await _thisDevice();
      if (storage == null || isOver()) return;
      final engine = session.engine = SyncEngine(
        journal: journal,
        sealer: session.sealer,
        storage: storage,
        keyring: _vault,
        device: device,
        isLeaving: isLeaving,
        sendsAll: sendsAll,
        onProgress: (progress) {
          session.progress = progress;
          _changed(session);
        },
        onUpdate: (update) {
          session.update = update;
          _changed(session);
        },
        now: _now,
      );
      final problems = await engine.sync();
      final done = _now();
      await journal.rememberDone(done);
      await session.addClocks(problems.whereType<WrongClock>());
      session
        ..lastDone = done
        ..failure = null
        ..stuck = [
          for (final problem in problems)
            if (problem is! WrongClock) problem,
        ]
        ..deviceId = await journal.deviceId()
        ..devices = await journal.devices();
      if (sendsAll) session.sendsAll = false;
    } catch (error, stack) {
      // Someone may have locked the journal, or turned sync off.
      if (!isOver()) _fail(session, error, stack);
    } finally {
      session
        ..engine = null
        ..progress = null;
    }
  }

  void _fail(_Session session, Object error, StackTrace stack) {
    if (session.isClosed) return;
    session.failure = error;
    // The reasons of the storage are only ever about the app and the account.
    debugPrint(
      error is StorageException ? '$error' : '${error.runtimeType}\n$stack',
    );
  }

  void _changed(_Session session) {
    if (session == _session) notifyListeners();
  }

  /// Someone has seen that a clock is wrong.
  Future<void> dismissClocks() async {
    final session = _session;
    if (session == null) return;
    session.clocks = {};
    notifyListeners();
    await session.journal.rememberWrongClocks(const {});
  }

  /// Another way to the shared folder, for what takes longer than a sync, such
  /// as an update of the app. Syncs go on next to it.
  ///
  /// It is closed when the journal is locked or sync is turned off, if nobody has
  /// done that before. Null if this device doesn't sync.
  SyncStorage? openFolder() {
    final session = _session;
    if (session == null || !isOn) return null;
    final folder = _account.open(session.signIn!);
    session.folders.add(folder);
    return folder;
  }

  // Turning it on and off

  /// Asks someone to sign in, and starts to sync.
  ///
  /// If there is a journal in their account that isn't the one here, nothing
  /// has happened yet. It is returned, for [joinWithPassword] or
  /// [joinWithRecoveryCode]. Throws a [NoJournalFound] if there is none here
  /// either. If they decide not to sign in, or call [cancelConnect] before this
  /// is done, sync stays as it was.
  Future<FoundJournal?> connect() async {
    final connecting = _connecting = _Connecting();
    try {
      return await _connect(connecting);
    } catch (_) {
      // Nobody is waiting for it any more.
      if (connecting.isCancelled) return null;
      rethrow;
    } finally {
      if (_connecting == connecting) _connecting = null;
    }
  }

  Future<FoundJournal?> _connect(_Connecting connecting) async {
    final session = _session;
    bool isOver() => connecting.isCancelled || _session != session;
    // To look at the one that has turned up, nobody has to sign in again.
    final signIn = failure is OtherJournal
        ? session!.signIn
        : await _account.signIn();
    if (signIn == null || isOver()) return null;
    final storage = connecting.storage = _account.open(signIn);
    try {
      final folder = SyncFolder(await storage.list());
      if (folder.keyring == null) {
        if (session == null) throw const NoJournalFound();
      } else if (_keyringIn(await storage.read(SyncFileName.keyring))
          case final keyring?) {
        if (connecting.isCancelled) return null;
        if (!_vault.isFor(keyring)) return FoundJournal._(keyring, signIn);
      } else if (session == null) {
        throw const KeyringUnreadable('damaged in the shared folder');
      }
    } finally {
      storage.close();
    }
    if (session == null || isOver()) return null;
    await session.journal.rememberSignIn(signIn);
    if (session.isClosed) return null;
    if (connecting.isCancelled) {
      await session.journal.rememberSignIn(session.signIn);
      return null;
    }
    _open(session, signIn);
    unawaited(sync());
    return null;
  }

  /// Null if it is damaged. If there is a journal here, the sync sees to that.
  static Keyring? _keyringIn(List<int> file) {
    try {
      return Keyring.decode(utf8.decode(file, allowMalformed: true));
    } on KeyringUnreadable catch (error) {
      if (error.isNewer) rethrow;
      return null;
    }
  }

  /// Ends [connect], wherever it is, and nothing comes of it.
  void cancelConnect() {
    _connecting?.cancel();
    _account.cancel();
  }

  /// Opens the journal that [connect] has found, and starts to sync. If there is
  /// one on this device, that becomes part of it. See [Vault.joinWithPassword].
  Future<void> joinWithPassword(
    FoundJournal found,
    String password, {
    String? ownPassword,
  }) => _join(
    found,
    () => _vault.joinWithPassword(
      found._keyring,
      password,
      ownPassword: ownPassword,
    ),
  );

  Future<void> joinWithRecoveryCode(
    FoundJournal found,
    RecoveryCode code, {
    String? ownPassword,
  }) => _join(
    found,
    () => _vault.joinWithRecoveryCode(
      found._keyring,
      code,
      ownPassword: ownPassword,
    ),
  );

  Future<void> _join(FoundJournal found, Future<void> Function() join) async {
    final before = _session;
    _joining = found;
    try {
      await join();
    } catch (error) {
      // The page that has asked for this is gone if the journal was closed.
      if (_session case final session? when session != before) {
        session.failure = error;
        notifyListeners();
      }
      rethrow;
    } finally {
      _joining = null;
    }
  }

  /// Stops syncing on this device. Everything stays where it is, here and in the
  /// shared folder.
  Future<void> turnOff() async {
    final session = _session;
    if (session == null) return;
    await session.journal.rememberSignIn(null);
    session
      ..stopSync()
      ..failure = null
      ..stuck = const [];
    _changed(session);
  }

  // Leaving

  /// Locks the journal, and then sends what the others haven't got yet. That was
  /// sealed before, so it takes no key.
  Future<void> lock() async {
    final session = _session;
    SealedChanges? rest;
    // Without a connection, there is nothing to wait for.
    if (session != null && isOn && session.failure == null) {
      try {
        rest = await SealedChanges.of(
          session.journal,
          session.sealer,
        ).timeout(_sealWithin);
      } catch (error) {
        // They go with the next sync.
        debugPrint('${error.runtimeType}');
      }
    }
    if (rest != null && session?.storage != null) _send(rest, session!);
    await _vault.lock(byHand: true);
  }

  /// Takes over from [session], which ends now.
  void _send(SealedChanges rest, _Session session) {
    final storage = session.storage!;
    session.storage = null;
    Future<void> send() async {
      // The last file of a sync may still be on its way.
      session.engine?.stop();
      await session.running;
      try {
        await rest.send(storage);
      } on StorageException {
        // The rest goes with the next sync.
      } finally {
        storage.close();
        if (_sending?.storage == storage) _sending = null;
      }
    }

    _sending = (storage: storage, done: send());
  }

  /// Done when nothing is on its way any more since [lock].
  Future<void> get sent => _sending?.done ?? Future.value();
}

/// One call of [Sync.connect].
final class _Connecting {
  bool isCancelled = false;

  /// The way to the folder, once someone has signed in.
  SyncStorage? storage;

  void cancel() {
    isCancelled = true;
    storage?.close();
  }
}

/// A journal in someone's account that this device can join.
final class FoundJournal {
  const FoundJournal._(this._keyring, this._signIn);

  final Keyring _keyring;
  final String _signIn;
}

/// There is no journal to join in someone's account.
final class NoJournalFound implements Exception {
  const NoJournalFound();

  @override
  String toString() => 'NoJournalFound';
}

/// What there is from when the journal is opened until it is locked.
final class _Session {
  _Session(
    this.database,
    this.sealer,
    this.keyringChanges,
    DateTime Function() now,
  ) : journal = JournalSync(database, now: now);

  final JournalDatabase database;
  final FileSealer sealer;
  final JournalSync journal;
  int keyringChanges;
  bool isClosed = false;

  // While someone is signed in
  String? signIn;
  SyncStorage? storage;
  StreamSubscription<void>? changes;

  /// What [Sync.openFolder] has given out.
  final folders = <SyncStorage>[];

  // While it is syncing
  Future<void>? running;
  SyncEngine? engine;
  SyncProgress? progress;

  /// Whether to sync once more, and if so, whether that is for someone who is
  /// leaving.
  bool? wanted;

  /// Whether the next sync has to send the whole journal.
  bool sendsAll = false;

  // To show
  bool isRead = false;
  DateTime? lastDone;
  Object? failure;
  List<SyncProblem> stuck = const [];
  Map<String, Duration> clocks = {};
  Map<String, DeviceInfo> devices = const {};
  String? deviceId;
  KnownUpdate? update;

  /// Keeps the most that each clock was wrong.
  Future<void> addClocks(Iterable<WrongClock> wrong) async {
    if (wrong.isEmpty) return;
    for (final WrongClock(:deviceId, :ahead) in wrong) {
      if (ahead > (clocks[deviceId] ?? Duration.zero)) {
        clocks = {...clocks, deviceId: ahead};
      }
    }
    await journal.rememberWrongClocks(clocks);
  }

  void stopSync() {
    engine?.stop();
    storage?.close();
    for (final folder in folders) {
      folder.close();
    }
    folders.clear();
    unawaited(changes?.cancel());
    signIn = null;
    storage = null;
    changes = null;
    wanted = null;
  }

  void close() {
    isClosed = true;
    stopSync();
  }
}
