import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/private_binding.dart';

void main() {
  /// What reaches the platform when [call] is sent about a text field.
  Object? sent(MethodCall call) {
    final platform = _Recorder();
    final codec = SystemChannels.textInput.codec;
    NoLearningMessenger(platform)
        .send('flutter/textinput', codec.encodeMethodCall(call));
    final passedOn = codec.decodeMethodCall(platform.messages.single.$2);
    expect(platform.messages.single.$1, 'flutter/textinput');
    expect(passedOn.method, call.method);
    return passedOn.arguments;
  }

  final field = const TextInputConfiguration(inputType: TextInputType.multiline)
      .toJson();

  test('the keyboard is told not to learn, whatever a field asks for', () {
    expect(field['enableIMEPersonalizedLearning'], isTrue);
    final private = {...field, 'enableIMEPersonalizedLearning': false};

    expect(sent(MethodCall('TextInput.setClient', [7, field])), [7, private]);
    expect(sent(MethodCall('TextInput.updateConfig', field)), private);
  });

  test('the app starts with it, before anything else', () {
    expect(PrivateBinding().defaultBinaryMessenger, isA<NoLearningMessenger>());
    expect(
      File('lib/main.dart').readAsStringSync(),
      contains('Future<void> main() async {\n  PrivateBinding();\n'),
    );
  });

  test('the rest passes through as it is', () {
    expect(sent(const MethodCall('TextInput.show')), isNull);
    final state = const TextEditingValue(text: 'Salt').toJSON();
    expect(sent(MethodCall('TextInput.setEditingState', state)), state);

    final platform = _Recorder();
    final messenger = NoLearningMessenger(platform);
    final other = ByteData(3);
    messenger
      ..send('another/channel', other)
      ..send('flutter/textinput', null);
    expect(platform.messages, hasLength(2));
    expect(platform.messages.first.$1, 'another/channel');
    expect(platform.messages.first.$2, same(other));
    expect(platform.messages.last, ('flutter/textinput', null));
  });
}

class _Recorder extends Fake implements BinaryMessenger {
  final messages = <(String, ByteData?)>[];

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    messages.add((channel, message));
    return null;
  }
}
