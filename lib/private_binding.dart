import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'widgets/motion.dart';

/// Connects the app to the platform. On the way, it asks the keyboard not to
/// learn from anything that is typed, and keeps that out of the device's log.
///
/// A text field can ask the keyboard by itself, and PrivateTextField does. The
/// editor for entries can't, as flutter_quill has no setting for it, and
/// neither can the fields inside a date picker.
class PrivateBinding extends WidgetsFlutterBinding {
  /// Without this, Flutter logs the message of every error that nothing in the
  /// app has caught. That can quote an entry: a message from the database has
  /// all the values that it couldn't save.
  @override
  void initInstances() {
    super.initInstances();
    FlutterError.onError = (details) {
      if (!details.silent) _log(details.exception, details.stack);
    };
    platformDispatcher.onError = (error, stack) {
      _log(error, stack);
      return true;
    };
  }

  /// Also what macOS says about it, which Flutter doesn't ask.
  @override
  bool get disableAnimations =>
      super.disableAnimations || macReducesMotion.value;

  static void _log(Object error, StackTrace? stack) =>
      debugPrint('${error.runtimeType}\n${stack ?? ''}');

  @override
  BinaryMessenger createBinaryMessenger() =>
      NoLearningMessenger(super.createBinaryMessenger());
}

/// Passes on every message, with learning turned off in the ones that tell the
/// keyboard about a text field.
class NoLearningMessenger extends BinaryMessenger {
  const NoLearningMessenger(this._platform);

  final BinaryMessenger _platform;

  @override
  Future<ByteData?>? send(String channel, ByteData? message) => _platform.send(
    channel,
    channel == SystemChannels.textInput.name && message != null
        ? _withoutLearning(message)
        : message,
  );

  ByteData _withoutLearning(ByteData message) {
    final codec = SystemChannels.textInput.codec;
    final call = codec.decodeMethodCall(message);
    final field = switch ((call.method, call.arguments)) {
      ('TextInput.setClient', [_, final Map<String, Object?> field]) => field,
      ('TextInput.updateConfig', final Map<String, Object?> field) => field,
      _ => null,
    };
    if (field == null) return message;
    field['enableIMEPersonalizedLearning'] = false;
    return codec.encodeMethodCall(call);
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) =>
      _platform.setMessageHandler(channel, handler);

  @override
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    PlatformMessageResponseCallback? callback,
    // Every messenger still has to have it.
    // ignore: deprecated_member_use
  ) => _platform.handlePlatformMessage(channel, data, callback);
}
