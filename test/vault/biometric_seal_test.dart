import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/vault/biometric_seal.dart';

/// Checks the Dart half of the bridge to BiometricSeal.kt and
/// BiometricSeal.swift. The native halves need a real sensor.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const codec = StandardMethodCodec();
  const seal = DeviceBiometricSeal();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final calls = <MethodCall>[];

  /// Has the native side answer with [reply], as read-only bytes. That is how
  /// the engine hands over every message.
  void answer(ByteData Function() reply) {
    calls.clear();
    messenger.setMockMessageHandler('privatium/biometric_seal', (
      message,
    ) async {
      calls.add(codec.decodeMethodCall(message));
      return reply().asUnmodifiableView();
    });
  }

  tearDown(
    () => messenger.setMockMessageHandler('privatium/biometric_seal', null),
  );

  test('passes the bytes on, and returns some that can be wiped', () async {
    answer(() => codec.encodeSuccessEnvelope(Uint8List.fromList([4, 5, 6])));

    final sealed = await seal.seal(Uint8List.fromList([1, 2, 3]));
    expect(calls.single.method, 'seal');
    expect(calls.single.arguments, [1, 2, 3]);
    expect(sealed, [4, 5, 6]);

    final opened = await seal.open(sealed);
    expect(calls.last.method, 'open');
    expect(calls.last.arguments, [4, 5, 6]);
    expect(opened, [4, 5, 6]);
    opened.fillRange(0, 3, 0);
  });

  test('forgets', () async {
    answer(() => codec.encodeSuccessEnvelope(null));

    await seal.forget();
    expect(calls.single.method, 'forget');
  });

  for (final (code, problem) in [
    ('cancelled', BiometricProblem.cancelled),
    ('locked_out', BiometricProblem.lockedOut),
    ('unavailable', BiometricProblem.unavailable),
    ('invalidated', BiometricProblem.invalidated),
    // What Flutter answers when the native code crashes.
    ('error', BiometricProblem.unavailable),
  ]) {
    test('understands "$code"', () async {
      answer(() => codec.encodeErrorEnvelope(code: code));

      for (final call in [
        () => seal.seal(Uint8List(1)),
        () => seal.open(Uint8List(1)),
        seal.forget,
      ]) {
        await expectLater(
          call(),
          throwsA(
            isA<BiometricException>().having((e) => e.problem, 'p', problem),
          ),
        );
      }
    });
  }
}
