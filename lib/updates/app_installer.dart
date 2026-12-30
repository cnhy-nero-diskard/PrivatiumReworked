import 'dart:io';

import 'package:flutter/services.dart';

/// Hands a new version of the app to the system, which asks before it installs
/// it.
abstract interface class AppInstaller {
  /// The API level of the system. An app says by that what it needs.
  Future<int> get systemLevel;

  /// Whether the system lets this app install anything.
  Future<bool> get isAllowed;

  /// Leads to the setting for that. Says whether it is allowed, once someone
  /// comes back.
  ///
  /// The system may end the app when that changes.
  Future<bool> askToAllow();

  /// Confirms that [apk] is this app with this [build] number, newer than what
  /// is installed and signed with the same key, and copies it to the system.
  /// Nothing happens with it before [commit], which takes the id that this
  /// returns.
  ///
  /// This and [commit] throw a [NotInstalled].
  Future<int> prepare(File apk, {required int build});

  /// Has the system ask, and then install it. That ends the app at any time, so
  /// everything has to be saved and closed before this.
  Future<void> commit(int id);

  /// Takes back all that the system has and hasn't installed yet, also from
  /// before the app has started.
  Future<void> giveUp();

  /// Calls [onNotInstalled] when the system doesn't install what [commit] gave
  /// it. If it does, nobody is there any more to be told.
  void listen(void Function(int id, NotInstalled reason) onNotInstalled);
}

/// Why an update wasn't installed.
enum InstallProblem {
  // What is in the way in this app, which has to be closed first

  /// Something that is open can't be saved.
  notSaved,

  /// What couldn't be saved at an earlier lock is only in memory.
  onlyInMemory,

  /// The file with the journal is still in use.
  notClosed,

  // What this app finds out about the APK. The system never gets such a one.

  /// It belongs to another app, such as a debug build.
  otherApp,

  /// It isn't the version that was announced, or not newer than this one.
  otherBuild,

  /// It isn't signed with the key of this app.
  otherKey,

  /// The system can't make anything of it.
  unreadable,

  /// It isn't there any more.
  gone,

  // What the system says
  noSpace,

  /// Someone said no.
  cancelled,

  /// By Android, Play Protect or whoever runs the phone.
  blocked,

  /// Google doesn't know who has made it, or there was no connection to ask.
  unverified,

  /// It needs a newer version of the system. If its note says so, it isn't even
  /// downloaded.
  systemTooOld,

  /// Anything else. The system has a message about it.
  other,
}

/// The app is still the one that it was.
final class NotInstalled implements Exception {
  const NotInstalled(this.problem, [this.message]);

  final InstallProblem problem;

  /// What the system says about it, which can be of use to who has made the app.
  /// For [InstallProblem.notSaved], what the page says.
  final String? message;

  /// Whether another try needs another APK.
  bool get isAboutApk => switch (problem) {
    InstallProblem.otherApp ||
    InstallProblem.otherBuild ||
    InstallProblem.otherKey ||
    InstallProblem.unreadable ||
    InstallProblem.gone => true,
    _ => false,
  };

  @override
  String toString() => 'NotInstalled: ${problem.name}, $message';
}

/// The native half is AppUpdate.kt.
final class AndroidInstaller implements AppInstaller {
  const AndroidInstaller();

  static const _channel = MethodChannel('privatium/app_update');

  @override
  Future<int> get systemLevel => _ask('systemLevel');

  @override
  Future<bool> get isAllowed => _ask('isAllowed');

  @override
  Future<bool> askToAllow() => _ask('askToAllow');

  @override
  Future<int> prepare(File apk, {required int build}) =>
      _ask('prepare', {'apk': apk.path, 'build': build});

  @override
  Future<void> commit(int id) => _ask('commit', id);

  @override
  Future<void> giveUp() => _ask('giveUp');

  static Future<T> _ask<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments) as T;
    } on PlatformException catch (error) {
      final problem = InstallProblem.values.asNameMap()[error.code];
      throw NotInstalled(problem ?? InstallProblem.other, error.message);
    }
  }

  @override
  void listen(void Function(int id, NotInstalled reason) onNotInstalled) =>
      _channel.setMethodCallHandler((call) async {
        final result = call.arguments as Map<Object?, Object?>;
        onNotInstalled(
          result['session']! as int,
          NotInstalled(
            _problemOf(
              result['status']! as int,
              result['message'] as String?,
              isUnverified: result['isUnverified']! as bool,
            ),
            result['message'] as String?,
          ),
        );
      });

  /// These are the numbers of PackageInstaller.STATUS_FAILURE and the others
  /// like it.
  static InstallProblem _problemOf(
    int status,
    String? message, {
    required bool isUnverified,
  }) => switch (status) {
    // It looks as if someone had said no, but nobody was asked.
    3 when isUnverified => InstallProblem.unverified,
    // So does this, but it was Play Protect that has said no.
    3 when message?.startsWith('INSTALL_FAILED_VERIFICATION_') ?? false =>
      InstallProblem.blocked,
    3 => InstallProblem.cancelled,
    2 => InstallProblem.blocked,
    6 => InstallProblem.noSpace,
    7 => InstallProblem.systemTooOld,
    _ => InstallProblem.other,
  };
}
