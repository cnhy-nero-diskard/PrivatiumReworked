import 'dart:async';
import 'dart:io';

import 'package:privatium/updates/app_installer.dart';

/// Stands in for Android's part of an update. It belongs to the device, so it
/// stays as it is when the app ends.
final class FakeInstaller implements AppInstaller {
  /// What the app has asked for, in order.
  final calls = <String>[];

  @override
  Future<int> get systemLevel async => level;

  /// Which Android it is.
  int level = 36;

  /// Whether Android lets the app install anything.
  bool allows = true;

  /// What someone does in the setting before they come back.
  FutureOr<void> Function()? inSetting;

  @override
  Future<bool> get isAllowed async => allows;

  @override
  Future<bool> askToAllow() async {
    calls.add('ask');
    await inSetting?.call();
    return allows;
  }

  /// Looks at the APK, and may throw a [NotInstalled].
  FutureOr<void> Function(File apk)? onPrepare;

  int _last = 0;

  /// What Android has, and could still install.
  final sessions = <int>{};

  /// It does one thing after the other.
  Future<void> _busy = Future.value();

  Future<T> _inTurn<T>(Future<T> Function() work) {
    final result = _busy.then((_) => work());
    _busy = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<int> prepare(File apk, {required int build}) => _inTurn(() async {
    calls.add('prepare $build');
    await onPrepare?.call(apk);
    sessions.add(++_last);
    return _last;
  });

  /// From here on, Android can end the app at any time.
  FutureOr<void> Function()? onCommit;

  /// What happens when the app takes the install back.
  FutureOr<void> Function()? onGiveUp;

  @override
  Future<void> commit(int id) => _inTurn(() async {
    calls.add('commit $id');
    if (!sessions.contains(id)) throw const NotInstalled(InstallProblem.other);
    await onCommit?.call();
  });

  /// Only counts as a call if there is something to give up.
  @override
  Future<void> giveUp() => _inTurn(() async {
    if (sessions.isNotEmpty) {
      calls.add('give up');
      await onGiveUp?.call();
    }
    sessions.clear();
  });

  void Function(int id, NotInstalled reason)? _onNotInstalled;

  @override
  void listen(void Function(int id, NotInstalled reason) onNotInstalled) =>
      _onNotInstalled = onNotInstalled;

  /// Doesn't install what the app has committed last, or what had this [id].
  void refuse(InstallProblem problem, {String? message, int? id}) {
    sessions.remove(id ?? _last);
    _onNotInstalled!(id ?? _last, NotInstalled(problem, message));
  }
}
