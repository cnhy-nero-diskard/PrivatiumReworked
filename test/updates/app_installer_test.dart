import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/updates/app_installer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('privatium/app_update');
  const installer = AndroidInstaller();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final native = File(
    'android/app/src/main/kotlin/io/github/cnhynerodiskard/privatium/'
    'AppUpdate.kt',
  ).readAsStringSync();
  Set<String> inNative(String pattern) => {
    for (final match in RegExp(pattern, multiLine: true).allMatches(native))
      match[1]!,
  };

  /// What the app has asked for.
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) handler) =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return handler(call);
      });

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('it asks Android for each of these by its name', () async {
    answer(
      (call) => switch (call.method) {
        'systemLevel' => 36,
        'isAllowed' => false,
        'askToAllow' => true,
        'prepare' => 7,
        _ => null,
      },
    );
    expect(await installer.systemLevel, 36);
    expect(await installer.isAllowed, isFalse);
    expect(await installer.askToAllow(), isTrue);
    expect(await installer.prepare(File('/5.apk'), build: 5), 7);
    await installer.commit(7);
    await installer.giveUp();
    expect(calls, [
      isMethodCall('systemLevel', arguments: null),
      isMethodCall('isAllowed', arguments: null),
      isMethodCall('askToAllow', arguments: null),
      isMethodCall('prepare', arguments: {'apk': '/5.apk', 'build': 5}),
      isMethodCall('commit', arguments: 7),
      isMethodCall('giveUp', arguments: null),
    ]);
    // These are all that the native half knows.
    expect(native, contains('"${channel.name}"'));
    expect(inNative(r'"(\w+)" -> '), {for (final call in calls) call.method});
  });

  test('it says what is wrong with an APK', () async {
    final names = InstallProblem.values.asNameMap();
    final codes = {
      ...inNative(r'Refused\("(\w+)"\)'),
      ...inNative(r'Exception -> "(\w+)"'),
    };
    expect(codes, {
      'unreadable',
      'otherApp',
      'otherBuild',
      'otherKey',
      'gone',
      'noSpace',
    });
    for (final code in [...codes, 'failed']) {
      answer((_) => throw PlatformException(code: code, message: 'Why'));
      await expectLater(
        installer.prepare(File('/5.apk'), build: 5),
        throwsA(
          isA<NotInstalled>()
              .having((it) => it.message, 'message', 'Why')
              .having(
                (it) => it.problem,
                'problem',
                names[code] ?? InstallProblem.other,
              ),
        ),
      );
    }
  });

  test('it hears why Android has not installed one', () async {
    final heard = <(int, InstallProblem, String?)>[];
    installer.listen((id, it) => heard.add((id, it.problem, it.message)));
    addTearDown(() => channel.setMethodCallHandler(null));
    Future<void> say(
      int status, {
      String? message = 'INSTALL_FAILED',
      bool isUnverified = false,
    }) => messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        MethodCall('notInstalled', {
          'session': 7,
          'status': status,
          'message': message,
          'isUnverified': isUnverified,
        }),
      ),
      null,
    );
    // In the order of PackageInstaller.STATUS_FAILURE and the others.
    for (var status = 1; status <= 8; status++) {
      await say(status);
    }
    await say(3, isUnverified: true);
    expect(heard, [
      for (final problem in const [
        InstallProblem.other,
        InstallProblem.blocked,
        InstallProblem.cancelled,
        InstallProblem.other,
        InstallProblem.other,
        InstallProblem.noSpace,
        InstallProblem.systemTooOld,
        InstallProblem.other,
        InstallProblem.unverified,
      ])
        (7, problem, 'INSTALL_FAILED'),
    ]);

    // Android has the same number for more than one of them.
    heard.clear();
    const failure = 'INSTALL_FAILED_VERIFICATION_FAILURE: Install not allowed';
    for (final message in [
      'INSTALL_FAILED_ABORTED: User rejected permissions',
      null,
      failure,
      'INSTALL_FAILED_VERIFICATION_TIMEOUT',
    ]) {
      await say(3, message: message);
    }
    await say(3, message: failure, isUnverified: true);
    expect(
      [for (final (_, problem, _) in heard) problem],
      const [
        InstallProblem.cancelled,
        InstallProblem.cancelled,
        InstallProblem.blocked,
        InstallProblem.blocked,
        InstallProblem.unverified,
      ],
    );
    expect(native, contains('"notInstalled"'));
    expect(inNative(r'^ +"(\w+)" to '), {
      'session',
      'status',
      'message',
      'isUnverified',
    });
  });
}
