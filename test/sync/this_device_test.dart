import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/sync/this_device.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('privatium/device');

  /// Stands in for the native halves.
  void answer({Object? Function()? name, Object? Function()? version}) {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'name' => name?.call(),
        'version' => version?.call(),
        _ => throw MissingPluginException(),
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  Object? fail() => throw PlatformException(code: 'error');

  test('a device says its name and its version', () async {
    answer(
      name: () => 'Phone',
      version: () => {'version': '1.1.0', 'build': 4},
    );
    expect(
      await thisDevice(),
      const DeviceInfo(
        name: 'Phone',
        platform: 'android',
        version: '1.1.0',
        build: 4,
      ),
    );
  });

  test('what the system does not say is left out', () async {
    answer(name: fail, version: fail);
    expect(
      await thisDevice(),
      const DeviceInfo(name: 'Android device', platform: 'android'),
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    answer(name: () => ' ');
    expect(
      await thisDevice(),
      const DeviceInfo(name: 'Mac', platform: 'macos'),
    );
  });
}
