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
import 'changelog.dart';
import 'github_releases.dart';
import 'update_download.dart';
import 'update_note.dart';

/// Knows whether there is a newer version of the app than this one, and gets it.
/// Sync looks for that in the folder of the journal, see [SyncEngine]. On a phone,
/// this also looks on GitHub, see [GithubReleases].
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
    this._releases,
    this._installedVersion = installedVersion,
    this._changelog = Changelog.ofThisApp,
    this._now = DateTime.now,
  });

  /// How long [later] puts an update off.
  static const _laterFor = Duration(days: 7);

  /// How long to wait after GitHub responds.
  static const _lookEvery = Duration(hours: 24);

  // The rows in the journal's meta table
  static const _laterRow = 'update.later';
  static const _wantedRow = 'update.wanted';
  static const _seenRow = 'update.seen';
  static const _gitHubRow = 'update.github';
  static const _gitHubCheckedRow = 'update.githubCheckedAt';
  static const _lookRow = 'update.lookOnGitHub';

  /// Whether this build takes part. Only release builds do: any other is an app
  /// of its own, and what is in the folder can't take its place.
  final bool isEnabled;

  final Vault _vault;
  final Sync _sync;
  final UpdateDownload _download;

  /// Null on a Mac, where the app is replaced by hand.
  final AppInstaller? _installer;

  /// Opens a way to GitHub, for one thing at a time. Null if this device has none.
  final GithubReleases Function()? _releases;
  final Future<AppVersion?> Function() _installedVersion;
  final Future<Changelog> Function() _changelog;
  final DateTime Function() _now;

  /// Saves what is open, and locks and closes the journal, so that the system
  /// can end the app. Throws a [NotInstalled] if something is in the way. The app
  /// sets this, as only it knows what is on screen.
  late Future<void> Function() closeJournal;

  /// Null while the journal is locked.
  _Session? _session;

  /// What the system is about to install, which goes on while the journal is
  /// locked.
  _Install? _install;
  bool _takingBack = false;

  /// What went wrong last, and with which update. Someone may only see that on
  /// the unlock screen, or after the next unlock.
  ({UpdateNote note, Object reason, bool isFromGitHub})? _problem;

  Future<void> start() async {
    final installed = this.installed = await _installedVersion();
    if (isEnabled) {
      // What is left of an install, whether anything came of it or not.
      _installer?.listen(_onNotInstalled);
      unawaited(_takeBack());
      if (installed != null) unawaited(_download.dropUpTo(installed.build));
      _vault.addListener(_onVaultChange);
      _sync.addListener(_onChange);
      _onVaultChange();
    }
    notifyListeners();
  }

  void stop() {
    _vault.removeListener(_onVaultChange);
    _sync.removeListener(_onChange);
    _session?.close();
    _session = null;
  }

  void _onVaultChange() {
    final database = _vault.status == VaultStatus.unlocked
        ? _vault.database
        : null;
    if (database == _session?.database) return;
    _session?.close();
    _session = database == null ? null : _Session(database);
    if (_session case final session?) {
      // Or the system could end the app while someone is writing.
      if (_install != null) unawaited(_takeBack());
      unawaited(_begin(session));
    } else {
      _problem = null;
    }
    notifyListeners();
  }

  Future<void> _begin(_Session session) async {
    try {
      if (canLookOnGitHub) await _recallGitHub(session);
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
      if (installed case (:final version, build: _)?) {
        await _lookBack(session, version);
      }
    } catch (error) {
      // It has locked again, or else someone sees the update once more.
      debugPrint('${error.runtimeType}');
    }
    session.isRead = true;
    if (session != _session) return;
    // This goes on with what someone wants, also if it comes from GitHub.
    _onChange();
    if (_isDue(session)) await _look(session);
  }

  /// Reads what GitHub has said last, and whether to ask it at all. If that can't
  /// be read, nobody has said that the app may look there.
  Future<void> _recallGitHub(_Session session) async {
    final row = await session.database.readMeta(_gitHubRow);
    try {
      if (row != null) session.gitHub = _Answer.parse(row);
    } catch (error) {
      // It is as good as none.
      debugPrint('${error.runtimeType}');
    }
    try {
      if (await session.database.readMeta(_gitHubCheckedRow)
          case final checkedAt?) {
        session.gitHubCheckedAt = DateTime.parse(checkedAt);
      }
    } catch (error) {
      debugPrint('${error.runtimeType}');
    }
    session.gitHubCheckedAt ??= session.gitHub?.at;
    if (row != null && session.gitHub == null) {
      session.gitHubCheckedAt = null;
    }
    session.looksOnGitHub = await session.database.readMeta(_lookRow) != 'no';
  }

  /// Finds out what is new since this journal was last open, if that was in an
  /// older version than this one, which is [version].
  Future<void> _lookBack(_Session session, String version) async {
    final seen = await session.database.readMeta(_seenRow);
    if (seen == version) return;
    // Before anyone sees it, so that it is never there twice.
    await session.database.writeMeta(_seenRow, version);
    // A new journal, or one from before there were updates like this.
    if (seen == null) return;
    session.news = (await _changelog()).since(seen);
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
      // Until all of that is known, there only seems to be no update, or none that
      // is newer than the one from GitHub.
      if (session.isRead && _sync.isRead && isConnected && installed != null) {
        _compare(session);
        if (session.mayGoOn &&
            session.wanted != null &&
            !session.needsPermission) {
          unawaited(_get(session));
        }
      }
    }
    notifyListeners();
  }

  /// Lets go of what is here of any other update than the newest one. If the same
  /// file is somewhere else now, the rest of it comes from there.
  void _compare(_Session session) {
    // Android may still be reading the APK; compare again when it gives it back.
    if (_install != null || _takingBack) return;
    final update = this.update;
    final isFromGitHub = this.isFromGitHub;
    // Sync is off, and may still have the one that was here last.
    if (update == null && !_sync.isOn && !session.isFromGitHub) return;
    final before = session.note;
    if (session.hasCompared &&
        before == update &&
        session.isFromGitHub == isFromGitHub) {
      return;
    }
    // Someone may be in the setting for it right now.
    final isSameFile =
        before?.build == update?.build && before?.sha256 == update?.sha256;
    session
      ..hasCompared = true
      ..note = update
      ..isFromGitHub = isFromGitHub
      ..needsPermission = isSameFile && session.needsPermission
      ..isReady = update != null && _download.find(update) != null;
    if (_problem case final problem?
        when problem.note != update || problem.isFromGitHub != isFromGitHub) {
      _problem = null;
    }
    if (session.getting case final getting?
        when getting.note != update || getting.isFromGitHub != isFromGitHub) {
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

  /// What is new in this version, and in those that were skipped. Only there
  /// after an update, until someone has seen it or the journal locks.
  List<VersionNews> get news => _session?.news ?? const [];

  void closeNews() {
    _session?.news = const [];
    notifyListeners();
  }

  /// Whether the Mac can send an update to here.
  bool get isSyncing => _sync.isOn;

  /// Whether this device can hear of an update at all.
  bool get isConnected => _sync.isOn || looksOnGitHub;

  /// Whether anything has said which version is the newest. Until then, nobody can
  /// say that this one is.
  bool get hasAnswer => _sync.isOn || lookedAt != null;

  /// Whether this device could look on GitHub. A Mac never does, as releases are
  /// made there.
  bool get canLookOnGitHub =>
      isEnabled && _installer != null && _releases != null;

  /// Whether it does. That is up to whoever uses it, see [lookOnGitHub].
  bool get looksOnGitHub =>
      canLookOnGitHub && (_session?.looksOnGitHub ?? false);

  /// Whether the journal has said that already. Until then, it can't be changed.
  bool get isRead => _session?.isRead ?? false;

  bool get isLooking => _session?.looking != null;

  /// When GitHub last gave a readable note. Null if it never has, or isn't asked.
  DateTime? get lookedAt => _gitHub?.at;

  /// Why [lookNow] got no answer the last time. Null if it did.
  Object? get lookProblem => _session?.lookProblem;

  _Answer? get _gitHub => looksOnGitHub ? _session?.gitHub : null;

  /// The newest version that is in Google Drive or on GitHub, if it is newer than
  /// this one.
  UpdateNote? get update => switch ((_newest?.note, installed)) {
    (final note?, (version: _, :final build)?)
        when isEnabled && note.build > build =>
      note,
    _ => null,
  };

  /// Whether [update] is from GitHub.
  bool get isFromGitHub => update != null && _newest!.isFromGitHub;

  /// The one with the higher build number. If both have the same, GitHub doesn't
  /// have to know who gets it.
  ({UpdateNote note, bool isFromGitHub})? get _newest =>
      switch ((_sync.update?.note, _gitHub?.note)) {
        (final sent?, final released?) when released.build > sent.build => (
          note: released,
          isFromGitHub: true,
        ),
        (final sent?, _) => (note: sent, isFromGitHub: false),
        (null, final released?) => (note: released, isFromGitHub: true),
        (null, null) => null,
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
  /// yet. If that has stopped, it goes on after the next sync, or after the next
  /// unlock if it is from GitHub.
  bool get isWanted => _session?.wanted != null;

  /// Whether all of [update] is here, and is what was sent.
  bool get isReady => _session?.isReady ?? false;

  /// The version that the system is about to install. It takes a moment to get
  /// there, and then someone has to say yes. Null if there is none.
  String? get installing => _install?.note.version;

  /// Why [update] couldn't be downloaded or installed the last time. Null if that
  /// didn't fail. While the journal is locked, it is why nothing was installed.
  Object? get problem => _problem?.reason;

  /// Whether that was about an update from GitHub.
  bool get isProblemFromGitHub => _problem?.isFromGitHub ?? false;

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
    // Or someone would download all of it for nothing. And all that an older
    // Android says about this version is that it can't read it.
    final level = await installer.systemLevel;
    final note = update;
    if (session != _session || note == null) return;
    if ((note.android ?? 0) > level) {
      const reason = NotInstalled(InstallProblem.systemTooOld);
      _problem = (note: note, reason: reason, isFromGitHub: isFromGitHub);
      return _changed(session);
    }
    session.needsPermission = !await installer.isAllowed;
    if (session.needsPermission) return _changed(session);
    await _get(session, lookAfterMissing: true);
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
    if (isAllowed) {
      return session.isReady
          ? install()
          : _get(session, lookAfterMissing: true);
    }
    await _want(session, null);
    _changed(session);
  }

  Future<void> _get(_Session session, {bool lookAfterMissing = false}) async {
    final note = session.note;
    if (note == null || session.isReady || session.getting != null) return;
    final isFromGitHub = session.isFromGitHub;
    final source = isFromGitHub ? _releases!() : _folder();
    if (source == null) return;
    final getting = session.getting = _Getting(
      note,
      source,
      isFromGitHub: isFromGitHub,
    );
    _problem = null;
    notifyListeners();
    try {
      await _want(session, note.build);
      if (getting.isStopped) return;
      await _download.get(
        note,
        source,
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
      _problem = (note: note, reason: error, isFromGitHub: isFromGitHub);
      // The reasons of the storage are only ever about the app and the account.
      debugPrint(
        error is StorageException ? '$error' : '${error.runtimeType}\n$stack',
      );
      if (error is StorageException) {
        if (!isFromGitHub) {
          session.isReachable = false;
        } else {
          session.isGitHubReachable = false;
          // Someone has taken the release down, so there may be another one.
          if (error.problem == StorageProblem.missing &&
              (lookAfterMissing || _isDue(session))) {
            unawaited(_look(session));
          }
        }
      } else {
        // Trying again takes all of it once more, so that isn't up to the app.
        await _want(session, null);
      }
    } finally {
      source.close();
      if (session.getting == getting) session.getting = null;
      _changed(session);
    }
  }

  UpdateSource? _folder() => switch (_sync.openFolder()) {
    final folder? => FolderSource(folder),
    null => null,
  };

  // Looking on GitHub

  bool _isDue(_Session session) {
    final at = session.gitHubCheckedAt;
    if (at == null) return true;
    final past = _now().difference(at);
    // If a clock was wrong, it could be years until the next time.
    return past < Duration.zero || past >= _lookEvery;
  }

  /// Looks for a newer release, whenever that was last done. See [lookProblem].
  Future<void> lookNow() async {
    final session = _session;
    if (session == null || !session.isRead) return;
    session.lookProblem = null;
    session.lookProblem = await _look(session);
    _changed(session);
  }

  /// Asks GitHub which release is the newest. Returns why that didn't work, or
  /// null. Without an answer, all stays as it was.
  Future<Object?> _look(_Session session) async {
    if (session != _session || !looksOnGitHub || isLooking) return null;
    final looking = session.looking = _releases!();
    notifyListeners();
    try {
      final note = await looking.newest(
        onFirstResponse: () async {
          if (session.looking != looking) return;
          final checkedAt = _now();
          session.gitHubCheckedAt = checkedAt;
          await _write(
            session,
            _gitHubCheckedRow,
            checkedAt.toUtc().toIso8601String(),
          );
        },
      );
      // The journal has locked, or someone has turned this off.
      if (session.looking != looking) return null;
      final answer = session.gitHub = _Answer(note, _now());
      session.lookProblem = null;
      await _write(session, _gitHubRow, answer.text);
      return null;
    } catch (error) {
      if (session.looking != looking) return null;
      debugPrint(error is StorageException ? '$error' : '${error.runtimeType}');
      return error;
    } finally {
      looking.close();
      if (session.looking == looking) {
        session.looking = null;
        if (session == _session) _onChange();
      }
    }
  }

  /// Turns looking on GitHub on or off, on this device only. While it is off,
  /// nothing connects to GitHub, and there is no update from there.
  ///
  /// Throws if the journal can't keep that. It still counts until it is locked.
  Future<void> lookOnGitHub(bool isOn) async {
    final session = _session;
    if (session == null || !canLookOnGitHub || !session.isRead) return;
    session
      ..looksOnGitHub = isOn
      ..lookProblem = null;
    if (!isOn) {
      session.stopLooking();
      _compare(session);
    }
    _onChange();
    final database = session.database;
    await (isOn
        ? database.deleteMeta(_lookRow)
        : database.writeMeta(_lookRow, 'no'));
    if (isOn && _isDue(session)) await _look(session);
  }

  /// Ends the download, and deletes what is here of [update].
  Future<void> cancel() async {
    final session = _session;
    if (session == null) return;
    session.getting?.stop();
    session
      ..getting = null
      ..isReady = false;
    _problem = null;
    final forgotten = _want(session, null);
    notifyListeners();
    await forgotten;
    await _download.dropAllBut(null);
  }

  /// Hands [update] to the system, which asks before it installs it. Everything
  /// is saved and closed by then, as that ends the app.
  Future<void> install() async {
    final session = _session;
    final note = session?.note;
    if (session == null || note == null || !session.isReady) return;
    if (_install != null || _takingBack) return;
    final install = _install = _Install(
      note,
      isFromGitHub: session.isFromGitHub,
    );
    _problem = null;
    notifyListeners();
    try {
      final installer = _installer!;
      // Someone can have changed that since the download.
      session.needsPermission = !await installer.isAllowed;
      if (session.needsPermission) {
        _install = null;
        _onChange();
        return;
      }
      final apk = _download.find(note);
      if (apk == null) throw const NotInstalled(InstallProblem.gone);
      // If something is wrong with it, that shows while the journal is still
      // open.
      final id = install.id = await installer.prepare(apk, build: note.build);
      // The journal was locked and opened again meanwhile, which takes it back.
      if (_install != install || install.isTakenBack) return;
      await closeJournal();
      await installer.commit(id);
    } on NotInstalled catch (reason) {
      await _fail(install, reason);
    }
  }

  /// The result can come late, and be about something that was taken back.
  void _onNotInstalled(int id, NotInstalled reason) {
    if (_takingBack) return;
    if (_install case final install? when install.id == id) {
      unawaited(_fail(install, reason));
    }
  }

  Future<void> _fail(_Install install, NotInstalled reason) async {
    if (_install != install) return;
    debugPrint('$reason');
    _problem = (
      note: install.note,
      reason: reason,
      isFromGitHub: install.isFromGitHub,
    );
    if (_session case final session? when reason.isAboutApk) {
      session.isReady = false;
      unawaited(_download.dropAllBut(null));
    }
    await _takeBack();
  }

  /// Nothing is installed any more, whatever someone answers.
  Future<void> _takeBack() async {
    if (_takingBack) return;
    final install = _install;
    if (install != null) install.isTakenBack = true;
    _takingBack = true;
    try {
      await _installer?.giveUp();
    } on NotInstalled catch (reason) {
      debugPrint('$reason');
    } finally {
      if (_install == install) _install = null;
      _takingBack = false;
      _onChange();
    }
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

  List<VersionNews> news = const [];

  /// Which update not to bring up, and until when.
  ({int build, DateTime until})? later;

  /// The build number of the update that someone wants, until all of it is here.
  int? wanted;

  // What GitHub has said last, and whether to ask it. That is only so once the
  // journal doesn't say otherwise.
  _Answer? gitHub;
  DateTime? gitHubCheckedAt;
  bool looksOnGitHub = false;

  /// Someone is waiting for its answer right now.
  GithubReleases? looking;
  Object? lookProblem;

  /// The newest update, once it was compared with what is on this device.
  UpdateNote? note;
  bool isFromGitHub = false;
  bool hasCompared = false;

  // How far that one is
  _Getting? getting;
  bool isReady = false;
  bool needsPermission = false;

  /// Whether the shared folder could be reached the last time.
  bool isReachable = false;
  bool wasSyncing = false;

  /// Whether a download from GitHub hasn't failed since the journal was opened.
  bool isGitHubReachable = true;

  /// Whether a download that someone wants can go on by itself.
  bool get mayGoOn => isFromGitHub ? isGitHubReachable : isReachable;

  void stopLooking() {
    looking?.close();
    looking = null;
  }

  /// The journal is locked, or the app ends.
  void close() {
    getting?.stop();
    stopLooking();
  }
}

/// What GitHub has said about the newest release, and when.
final class _Answer {
  _Answer(this.note, this.at);

  /// Throws if [row] isn't the [text] of one.
  factory _Answer.parse(String row) {
    final json = jsonDecode(row) as Map<String, Object?>;
    return _Answer(
      UpdateNote.fromJson(json['note']! as Map<String, Object?>),
      DateTime.parse(json['at']! as String),
    );
  }

  final UpdateNote note;
  final DateTime at;

  String get text =>
      jsonEncode({'note': note.toJson(), 'at': at.toUtc().toIso8601String()});
}

/// A download that is going on.
final class _Getting {
  _Getting(this.note, this._source, {required this.isFromGitHub});

  final UpdateNote note;
  final UpdateSource _source;
  final bool isFromGitHub;
  int arrived = 0;
  bool isStopped = false;

  /// What comes of it doesn't matter any more.
  void stop() {
    isStopped = true;
    _source.close();
  }
}

/// An update on its way to the system.
final class _Install {
  _Install(this.note, {required this.isFromGitHub});

  final UpdateNote note;
  final bool isFromGitHub;

  /// What the system calls it. Null until it has it.
  int? id;

  /// Whether the journal was reopened while Android had this install.
  bool isTakenBack = false;
}

/// Whether [problem] is one that is gone after an update.
bool isFromNewerVersion(Object problem) => switch (problem) {
  KeyringUnreadable(:final isNewer) => isNewer,
  UnreadableChanges(:final reason) => reason == SealedFileProblem.newerVersion,
  _ => false,
};
