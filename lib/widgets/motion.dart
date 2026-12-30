import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether "Reduce motion" is on in the settings of this Mac. Flutter asks Android
/// for that by itself, but not macOS.
///
/// PrivateBinding shortens every animation if it is on, and the app passes it on
/// to its pages, which can ask `MediaQuery.disableAnimationsOf` on any device.
final ValueNotifier<bool> macReducesMotion = ValueNotifier(false);

/// The native half is in MainFlutterWindow.swift. It also calls when someone
/// changes the setting.
const _channel = MethodChannel('privatium/motion');

/// Keeps [macReducesMotion] up to date from now on.
Future<void> followMotionSetting() async {
  if (defaultTargetPlatform != TargetPlatform.macOS) return;
  _channel.setMethodCallHandler((call) async {
    macReducesMotion.value = call.arguments == true;
  });
  try {
    macReducesMotion.value =
        await _channel.invokeMethod<bool>('reducesMotion') ?? false;
  } on PlatformException {
    // Then it moves, as it does for most people.
  } on MissingPluginException {
    // As above.
  }
}
