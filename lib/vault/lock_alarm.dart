import 'package:flutter/services.dart';

/// Wakes the app when it is time to lock, on Android.
///
/// Android freezes an app a minute or so after it leaves the screen, and its
/// timers with it. The native half is LockAlarm.kt.
final class LockAlarm {
  const LockAlarm();

  static const _channel = MethodChannel('privatium/lock_alarm');

  /// Calls [onDue] when the alarm goes off. The app may be frozen again as soon
  /// as it is done.
  void listen(Future<void> Function() onDue) =>
      _channel.setMethodCallHandler((_) => onDue());

  /// Sets the alarm, in place of the last one.
  Future<void> set(Duration delay) =>
      _channel.invokeMethod('set', delay.inMilliseconds);

  Future<void> cancel() => _channel.invokeMethod('cancel');
}
