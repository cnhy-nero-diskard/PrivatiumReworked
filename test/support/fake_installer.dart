import 'dart:async';
import 'dart:io';

import 'package:privatium/updates/app_installer.dart';

/// Stands in for Android's part of an update. It belongs to the device, so it
/// stays as it is when the app ends.
final class FakeInstaller implements AppInstaller {
  /// What the app has asked for, in order.
  final calls = <String>[];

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

  /// What is wrong with the next APK. Null if it is as it should be.
  NotInstalled? refuses;

  int _last = 0;

  @override
  Future<int> prepare(File apk, {required int build}) async {
    calls.add('prepare $build');
    if (refuses case final reason?) throw reason;
    return ++_last;
  }

  @override
  Future<void> commit(int id) async => calls.add('commit $id');

  @override
  Future<void> giveUp() async => calls.add('give up');

  void Function(int id, NotInstalled reason)? _onNotInstalled;

  @override
  void listen(void Function(int id, NotInstalled reason) onNotInstalled) =>
      _onNotInstalled = onNotInstalled;

  /// Doesn't install what the app has committed last, or what had this [id].
  void refuse(InstallProblem problem, {String? message, int? id}) =>
      _onNotInstalled!(id ?? _last, NotInstalled(problem, message));
}
