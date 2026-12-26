import 'package:flutter/services.dart';

/// Keeps the app awake until it is time to lock, on Android, and wakes it then if
/// the whole phone sleeps.
///
/// Android freezes an app soon after it leaves the screen, and its timers with
/// it: after a minute or so, or on some phones after a few seconds. The native
/// half is LockAlarm.kt.
final class LockAlarm {
  const LockAlarm();

  static const _channel = MethodChannel('privatium/lock_alarm');

  /// Calls [onDue] when the alarm goes off. The app may be frozen again as soon
  /// as it is done.
  void listen(Future<void> Function() onDue) =>
      _channel.setMethodCallHandler((_) => onDue());

  /// Keeps the app awake, and sets the alarm in place of the last one.
  Future<void> set(Duration delay) =>
      _channel.invokeMethod('set', delay.inMilliseconds);

  Future<void> cancel() => _channel.invokeMethod('cancel');
}
