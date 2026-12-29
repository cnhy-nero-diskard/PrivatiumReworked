import 'dart:async';

import 'package:flutter/foundation.dart';

import '../sync/sealed_file.dart';
import '../sync/sync.dart';
import '../sync/sync_engine.dart';
import '../sync/this_device.dart';
import '../vault/keyring.dart';
import 'update_note.dart';

/// Knows whether there is a newer version of the app than this one. Sync is what
/// looks for that, see [SyncEngine].
///
/// It lives as long as the app does. The pages only show what it says, so nothing
/// ends because one of them closes.
final class Updater extends ChangeNotifier {
  Updater(
    this._sync, {
    required this.isEnabled,
    this._installedVersion = installedVersion,
  });

  /// Whether this build takes part. Only release builds do: any other is an app
  /// of its own, and what is in the folder can't take its place.
  final bool isEnabled;

  final Sync _sync;
  final Future<AppVersion?> Function() _installedVersion;

  Future<void> start() async {
    _sync.addListener(notifyListeners);
    installed = await _installedVersion();
    notifyListeners();
  }

  void stop() => _sync.removeListener(notifyListeners);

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

/// Whether [problem] is one that is gone after an update.
bool isFromNewerVersion(Object problem) => switch (problem) {
  KeyringUnreadable(:final isNewer) => isNewer,
  UnreadableChanges(:final reason) => reason == SealedFileProblem.newerVersion,
  _ => false,
};
