import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'sync_files.dart';

/// The native halves are in MainActivity.kt and MainFlutterWindow.swift.
const _channel = MethodChannel('privatium/device');

/// What this device is called in its settings. The others show that when there is
/// something to say about it.
Future<DeviceInfo> thisDevice() async {
  String? name;
  try {
    name = await _channel.invokeMethod<String>('name');
  } on PlatformException {
    // It is only a name.
  }
  final isAndroid = defaultTargetPlatform == TargetPlatform.android;
  return DeviceInfo(
    name: switch (name?.trim()) {
      null || '' => isAndroid ? 'Android device' : 'Mac',
      final name => name,
    },
    platform: isAndroid ? 'android' : 'macos',
  );
}
