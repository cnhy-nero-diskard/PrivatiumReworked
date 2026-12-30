import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Those of the plan's Privacy rules that are settings of a platform, or that
/// any line of the code could break. No other test would notice.
void main() {
  String read(String path) => File(path).readAsStringSync();

  Set<String> found(String pattern, String text) => {
    for (final match in RegExp(pattern).allMatches(text)) match[1]!,
  };

  final code = [
    for (final folder in ['lib', 'android/app/src', 'macos/Runner'])
      for (final file in Directory(folder).listSync(recursive: true))
        if (RegExp(r'\.(dart|kt|swift|xml|plist)$').hasMatch(file.path))
          read(file.path),
  ].join('\n');

  test('the code names no other host than those sync needs', () {
    expect(
      found(
          r'\b(?!android\.|java\.)((?:[a-z0-9-]+\.)+(?:com|co|net|org|io|dev|app|ai))\b',
          code,
        )
        // In comments and file headers, and as an example of what to type.
        ..removeAll([
          'developer.android.com',
          'github.com',
          'schemas.android.com',
          'www.apple.com',
          'abcd.supabase.co',
        ]),
      {'accounts.google.com', 'oauth2.googleapis.com', 'www.googleapis.com'},
    );
  });

  test('the app only asks Google for its own hidden folder', () {
    expect(found(r'googleapis\.com/auth/([a-z.]+)', code), {'drive.appdata'});
  });

  test('Android is asked for no more than the app needs', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    expect(found(r'uses-permission android:name="([\w.]+)"', manifest), {
      'android.permission.INTERNET',
      'android.permission.USE_BIOMETRIC',
      'android.permission.FOREGROUND_SERVICE',
      'android.permission.FOREGROUND_SERVICE_SPECIAL_USE',
      'android.permission.REQUEST_INSTALL_PACKAGES',
    });
    expect(manifest, contains('android:allowBackup="false"'));
  });

  test('other apps on Android can only start the first screen', () {
    String? value(String name, String part) =>
        RegExp('android:$name="([^"]+)"').firstMatch(part)?[1];
    final parts = found(
      r'<((?:activity|receiver|service|provider)\s[^>]*)>',
      read('android/app/src/main/AndroidManifest.xml'),
    );
    expect(
      {for (final part in parts) value('name', part): value('exported', part)},
      {
        '.MainActivity': 'true',
        r'.LockAlarm$Receiver': 'false',
        r'.AppUpdate$Receiver': 'false',
        '.LockService': 'false',
      },
    );
  });

  test('every screen on Android is kept out of screenshots', () {
    final activity = read(
      'android/app/src/main/kotlin/io/github/cnhynerodiskard/privatium/'
      'MainActivity.kt',
    );
    expect(
      activity,
      contains('window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)'),
    );
    expect(
      activity,
      isNot(contains('clearFlags(WindowManager.LayoutParams.FLAG_SECURE')),
    );
  });

  test(
    'a debug build for Android leaves the app with the real journal alone',
    () {
      // `flutter run` uninstalls an app that was signed with another key.
      expect(
        read('android/app/build.gradle.kts'),
        contains(
          'if (name != "release") {\n'
          '                applicationIdSuffix = ".debug"',
        ),
      );
    },
  );

  test('so does one for macOS', () {
    final names = {
      for (final match in RegExp(
        r'^PRODUCT_BUNDLE_IDENTIFIER(?:\[config=(\w+)\])? = (.+)$',
        multiLine: true,
      ).allMatches(read('macos/Runner/Configs/AppInfo.xcconfig')))
        match[1] ?? 'Release': match[2],
    };
    const release = 'io.github.cnhynerodiskard.privatium';
    expect(names, {
      'Release': release,
      'Debug': '$release.debug',
      'Profile': '$release.debug',
    });
    // Nothing further down may say something else.
    final project = read('macos/Runner.xcodeproj/project.pbxproj');
    expect(found(r'PRODUCT_BUNDLE_IDENTIFIER = ([\w.]+);', project), {
      '$release.RunnerTests',
    });
    expect(
      read('macos/Runner/Info.plist'),
      contains(r'<string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>'),
    );
  });

  test('the window on macOS is kept out of screen sharing', () {
    expect(
      read('macos/Runner/MainFlutterWindow.swift'),
      contains('self.sharingType = .none'),
    );
  });

  test('a release build for macOS lets no other program look into it', () {
    expect(
      found(r'<key>([\w.-]+)</key>', read('macos/Runner/Release.entitlements')),
      {
        'com.apple.security.app-sandbox',
        'com.apple.security.cs.disable-library-validation',
        'com.apple.security.files.user-selected.read-only',
        'com.apple.security.network.client',
        'com.apple.security.network.server',
      },
    );
    final settings = RegExp(
      r'buildSettings = \{[^}]*Runner/Release\.entitlements[^}]*\}',
    ).firstMatch(read('macos/Runner.xcodeproj/project.pbxproj'))![0];
    // Without these, Xcode adds com.apple.security.get-task-allow.
    expect(settings, contains('CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO;'));
    expect(settings, contains('OTHER_CODE_SIGN_FLAGS = "--options=runtime";'));
  });
}
