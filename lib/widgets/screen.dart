import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('privatium/screen');

/// Keeps the screen of a phone on for something that takes minutes, until it is
/// let go again. Once it is off, the journal would lock after a while and end
/// what was going on. The native half is in MainActivity.kt.
Future<void> keepScreenOn(bool on) async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  await _channel.invokeMethod<void>('keepOn', on);
}
