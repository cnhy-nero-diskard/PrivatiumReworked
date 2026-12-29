import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'sync_files.dart';

/// The native halves are in MainActivity.kt and MainFlutterWindow.swift.
const _channel = MethodChannel('privatium/device');

/// What this device is called in its settings, and which version of the app it
/// has. The others show that, also when there is something to say about it.
Future<DeviceInfo> thisDevice() async {
  String? name;
  try {
    name = await _channel.invokeMethod<String>('name');
  } on PlatformException {
    // It is only a name.
  }
  final installed = await installedVersion();
  final isAndroid = defaultTargetPlatform == TargetPlatform.android;
  return DeviceInfo(
    name: switch (name?.trim()) {
      null || '' => isAndroid ? 'Android device' : 'Mac',
      final name => name,
    },
    platform: isAndroid ? 'android' : 'macos',
    version: installed?.version,
    build: installed?.build,
  );
}

/// A version of the app: what people see, such as 1.1.0, and the build number,
/// which goes up with every release and decides what is newer.
typedef AppVersion = ({String version, int build});

/// Which version of the app this is, as the system knows it. Null if it doesn't
/// say, as nothing in the journal should have to wait for that.
Future<AppVersion?> installedVersion() async {
  try {
    final app = await _channel.invokeMapMethod<String, Object?>('version');
    return switch (app) {
      {'version': final String version, 'build': final int build} => (
        version: version,
        build: build,
      ),
      _ => null,
    };
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}
