import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/journal_database.dart';
import '../sync/sealed_file.dart';
import '../sync/sync.dart';
import '../sync/sync_engine.dart';
import '../sync/this_device.dart';
import '../vault/keyring.dart';
import '../vault/vault.dart';
import 'update_note.dart';

/// Knows whether there is a newer version of the app than this one. Sync is what
/// looks for that, see [SyncEngine].
///
/// It lives as long as the app does. The pages only show what it says, so nothing
/// ends because one of them closes.
final class Updater extends ChangeNotifier {
  Updater(
    this._vault,
    this._sync, {
    required this.isEnabled,
    this._installedVersion = installedVersion,
    this._now = DateTime.now,
  });

  /// How long [later] puts an update off.
  static const _laterFor = Duration(days: 7);

  // The rows in the journal's meta table
  static const _laterRow = 'update.later';

  /// Whether this build takes part. Only release builds do: any other is an app
  /// of its own, and what is in the folder can't take its place.
  final bool isEnabled;

  final Vault _vault;
  final Sync _sync;
  final Future<AppVersion?> Function() _installedVersion;
  final DateTime Function() _now;

  /// Null while the journal is locked.
  _Session? _session;

  Future<void> start() async {
    if (isEnabled) {
      _vault.addListener(_onVaultChange);
      _sync.addListener(notifyListeners);
      _onVaultChange();
    }
    installed = await _installedVersion();
    notifyListeners();
  }

  void stop() {
    _vault.removeListener(_onVaultChange);
    _sync.removeListener(notifyListeners);
    _session = null;
  }

  void _onVaultChange() {
    final database = _vault.status == VaultStatus.unlocked
        ? _vault.database
        : null;
    if (database == _session?.database) return;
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
    } catch (error) {
      // It has locked again, or else someone sees the update once more.
      debugPrint('${error.runtimeType}');
    }
    session.isRead = true;
    if (session == _session) notifyListeners();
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
}

/// Whether [problem] is one that is gone after an update.
bool isFromNewerVersion(Object problem) => switch (problem) {
  KeyringUnreadable(:final isNewer) => isNewer,
  UnreadableChanges(:final reason) => reason == SealedFileProblem.newerVersion,
  _ => false,
};
