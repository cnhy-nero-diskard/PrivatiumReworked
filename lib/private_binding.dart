import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Connects the app to the platform, and asks the keyboard on the way not to
/// learn from anything that is typed.
///
/// A text field can ask for that by itself, and PrivateTextField does. The
/// editor for entries can't, as flutter_quill has no setting for it, and
/// neither can the fields inside a date picker.
class PrivateBinding extends WidgetsFlutterBinding {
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
