import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/journal_database.dart';
import '../sync/sealed_file.dart';
import '../sync/storage.dart';
import '../sync/sync.dart';
import '../sync/sync_engine.dart';
import '../sync/this_device.dart';
import '../vault/keyring.dart';
import '../vault/vault.dart';
import 'app_installer.dart';
import 'update_download.dart';
import 'update_note.dart';

/// Knows whether there is a newer version of the app than this one, and gets it.
/// Sync is what looks for that, see [SyncEngine].
///
/// It lives as long as the app does. The pages only show what it says, so nothing
/// ends because one of them closes.
final class Updater extends ChangeNotifier {
  Updater(
    this._vault,
    this._sync,
    this._download, {
    required this.isEnabled,
    this._installer,
    this._installedVersion = installedVersion,
    this._now = DateTime.now,
  });

  /// How long [later] puts an update off.
  static const _laterFor = Duration(days: 7);

  // The rows in the journal's meta table
  static const _laterRow = 'update.later';
  static const _wantedRow = 'update.wanted';

  /// Whether this build takes part. Only release builds do: any other is an app
  /// of its own, and what is in the folder can't take its place.
  final bool isEnabled;

  final Vault _vault;
  final Sync _sync;
  final UpdateDownload _download;

  /// Null on a Mac, where the app is replaced by hand.
  final AppInstaller? _installer;
  final Future<AppVersion?> Function() _installedVersion;
  final DateTime Function() _now;

  /// Null while the journal is locked.
  _Session? _session;

  Future<void> start() async {
    if (isEnabled) {
      _vault.addListener(_onVaultChange);
      _sync.addListener(_onChange);
      _onVaultChange();
    }
    installed = await _installedVersion();
    _onChange();
  }

  void stop() {
    _vault.removeListener(_onVaultChange);
    _sync.removeListener(_onChange);
    _session?.getting?.stop();
    _session = null;
  }

  void _onVaultChange() {
    final database = _vault.status == VaultStatus.unlocked
        ? _vault.database
        : null;
    if (database == _session?.database) return;
    _session?.getting?.stop();
    _session = database == null ? null : _Session(database);
    if (_session case final session?) unawaited(_begin(session));
    notifyListeners();
  }

  Future<void> _begin(_Session session) async {
    try {
      if (await session.database.readMeta(_laterRow) case final row?) {
        final json = jsonDecode(row) as Map<String, Object?>;
        session.later = (
          build: json['build']! as int,
          until: DateTime.parse(json['until']! as String),
        );
      }
      if (await session.database.readMeta(_wantedRow) case final row?) {
        session.wanted = int.parse(row);
        // Android can end the app while someone is in the setting for that. If
        // they said no, it doesn't open again by itself.
        if (!await _installer!.isAllowed) await _want(session, null);
      }
    } catch (error) {
      // It has locked again, or else someone sees the update once more.
      debugPrint('${error.runtimeType}');
    }
    session.isRead = true;
    if (session == _session) _onChange();
  }

  /// Something may be different, here or in sync.
  void _onChange() {
    final session = _session;
    if (session != null) {
      // A sync that got through says that a download can too.
      if (session.wasSyncing && !_sync.isRunning) {
        session.isReachable = _sync.failure is! StorageException;
      }
      session.wasSyncing = _sync.isRunning;
      // Until all of that is known, there only seems to be no update.
      if (session.isRead && isConnected && installed != null) {
        _compare(session);
        if (session.isReachable &&
            session.wanted != null &&
            !session.needsPermission) {
          unawaited(_get(session));
        }
      }
    }
    notifyListeners();
  }

  /// Lets go of what is here of any other update than the newest one.
  void _compare(_Session session) {
    final update = this.update;
    if (session.hasCompared && session.note == update) return;
    session
      ..hasCompared = true
      ..note = update
      ..problem = null
      ..needsPermission = false
      ..isReady = update != null && _download.find(update) != null;
    if (session.getting case final getting? when getting.note != update) {
      getting.stop();
      session.getting = null;
    }
    unawaited(_download.dropAllBut(update));
    // It is all here, or it isn't the newest one any more.
    if (session.isReady || session.wanted != update?.build) {
      unawaited(_want(session, null));
    }
  }

  // What there is to show

  /// The version that is running. Null until it is known, or if the system
  /// doesn't say.
  AppVersion? installed;

  /// Whether an update could get here at all, as they come through sync.
  bool get isConnected => _sync.isOn;

  /// The newest version that was sent, if it is newer than this one.
  UpdateNote? get update => switch ((_sync.update?.note, installed)) {
    (final note?, (version: _, :final build)?)
        when isEnabled && note.build > build =>
      note,
    _ => null,
  };

  /// Whether to bring [update] up, and not only show it to who looks for it.
  bool get isOffered {
    final update = this.update;
    final session = _session;
    if (update == null || session == null || !session.isRead) return false;
    final later = session.later;
    if (later == null || later.build != update.build) return true;
    // If a clock was wrong, it could be off for years.
    final left = later.until.difference(_now());
    return left <= Duration.zero || left > _laterFor;
  }

  /// Puts [update] off for a week. An even newer one is brought up all the same.
  Future<void> later() async {
    final session = _session;
    final update = this.update;
    if (session == null || update == null) return;
    final until = _now().add(_laterFor);
    session.later = (build: update.build, until: until);
    notifyListeners();
    await session.database.writeMeta(
      _laterRow,
      jsonEncode({
        'build': update.build,
        'until': until.toUtc().toIso8601String(),
      }),
    );
  }

  bool get isDownloading => _session?.getting != null;

  /// How many bytes of [update] are here, while it is being downloaded.
  int get arrived => _session?.getting?.arrived ?? 0;

  /// Whether someone has started to download [update], and not all of it is here
  /// yet. If that has stopped, it goes on after the next sync.
  bool get isWanted => _session?.wanted != null;

  /// Whether all of [update] is here, and is what was sent.
  bool get isReady => _session?.isReady ?? false;

  /// Why [update] couldn't be downloaded the last time. Null if that didn't fail.
  Object? get problem => _session?.problem;

  /// Whether the system has to let this app install updates first. [askToAllow]
  /// leads to that.
  bool get needsPermission => _session?.needsPermission ?? false;

  /// Gets [update] onto this device, or what is missing of it.
  ///
  /// It goes on whatever page is on screen. If the journal is locked or the app
  /// ends, it goes on after the next unlock.
  Future<void> download() async {
    final session = _session;
    final installer = _installer;
    if (session == null || installer == null || update == null) return;
    if (session.later != null) {
      session.later = null;
      unawaited(_write(session, _laterRow, null));
    }
    // Or someone would download all of it for nothing.
    session.needsPermission = !await installer.isAllowed;
    if (session.needsPermission) return _changed(session);
    await _get(session);
  }

  /// Leads to the setting that lets this app install updates. If that is allowed,
  /// the download begins. If not, the update is offered as before.
  Future<void> askToAllow() async {
    final session = _session;
    final note = session?.note;
    if (session == null || note == null || !session.needsPermission) return;
    // The system may end the app when that changes. Then it goes on after the
    // next unlock.
    await _want(session, note.build);
    final isAllowed = await _installer!.askToAllow();
    // It has locked in the meantime, or there is an even newer version.
    if (session != _session || session.note != note) return;
    session.needsPermission = false;
    if (isAllowed) return _get(session);
    await _want(session, null);
    _changed(session);
  }

  Future<void> _get(_Session session) async {
    final note = session.note;
    if (note == null || session.isReady || session.getting != null) return;
    final folder = _sync.openFolder();
    if (folder == null) return;
    final getting = session.getting = _Getting(note, folder);
    session.problem = null;
    notifyListeners();
    try {
      await _want(session, note.build);
      if (getting.isStopped) return;
      await _download.get(
        note,
        folder,
        onProgress: (arrived) {
          getting.arrived = arrived;
          _changed(session);
        },
      );
      if (getting.isStopped) return;
      session.isReady = true;
      await _want(session, null);
    } catch (error, stack) {
      if (getting.isStopped) return;
      session.problem = error;
      // The reasons of the storage are only ever about the app and the account.
      debugPrint(
        error is StorageException ? '$error' : '${error.runtimeType}\n$stack',
      );
      if (error is StorageException) {
        session.isReachable = false;
      } else {
        // Trying again takes all of it once more, so that isn't up to the app.
        await _want(session, null);
      }
    } finally {
      folder.close();
      if (session.getting == getting) session.getting = null;
      _changed(session);
    }
  }

  /// Ends the download, and deletes what is here of [update].
  Future<void> cancel() async {
    final session = _session;
    if (session == null) return;
    session.getting?.stop();
    session
      ..getting = null
      ..isReady = false
      ..problem = null;
    final forgotten = _want(session, null);
    notifyListeners();
    await forgotten;
    await _download.dropAllBut(null);
  }

  /// Keeps in the journal that the update with this [build] is wanted, until it
  /// is here.
  Future<void> _want(_Session session, int? build) async {
    if (session.wanted == build) return;
    session.wanted = build;
    await _write(session, _wantedRow, build?.toString());
  }

  /// If the journal is just being locked, the row stays as it was.
  Future<void> _write(_Session session, String row, String? value) async {
    try {
      await (value == null
          ? session.database.deleteMeta(row)
          : session.database.writeMeta(row, value));
    } catch (error) {
      debugPrint('${error.runtimeType}');
    }
  }

  void _changed(_Session session) {
    if (session == _session) notifyListeners();
  }

  /// Whether nobody can tell what was sent last. Then it has to be sent again.
  bool get isUnreadable => switch (_sync.update) {
    (note: null, md5: _) => isEnabled,
    _ => false,
  };

  /// Whether another device has written something that only a newer version than
  /// this one can read.
  bool get isBehind =>
      [?_sync.failure, ..._sync.problems].any(isFromNewerVersion);
}

/// What there is from when the journal is opened until it is locked.
final class _Session {
  _Session(this.database);

  final JournalDatabase database;

  /// Whether the rest is what the journal says.
  bool isRead = false;

  /// Which update not to bring up, and until when.
  ({int build, DateTime until})? later;

  /// The build number of the update that someone wants, until all of it is here.
  int? wanted;

  /// The newest update, once it was compared with what is on this device.
  UpdateNote? note;
  bool hasCompared = false;

  // How far that one is
  _Getting? getting;
  bool isReady = false;
  bool needsPermission = false;
  Object? problem;

  /// Whether the shared folder could be reached the last time.
  bool isReachable = false;
  bool wasSyncing = false;
}

/// A download that is going on.
final class _Getting {
  _Getting(this.note, this._folder);

  final UpdateNote note;
  final SyncStorage _folder;
  int arrived = 0;
  bool isStopped = false;

  /// What comes of it doesn't matter any more.
  void stop() {
    isStopped = true;
    _folder.close();
  }
}

/// Whether [problem] is one that is gone after an update.
bool isFromNewerVersion(Object problem) => switch (problem) {
  KeyringUnreadable(:final isNewer) => isNewer,
  UnreadableChanges(:final reason) => reason == SealedFileProblem.newerVersion,
  _ => false,
};
