import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Parts of package names that mean telemetry, crash reporting, ads, remote
/// config or AI, all of which the plan's Privacy rules forbid.
///
/// This catches the well-known ones by name. It can't prove that a package is
/// quiet, so a new dependency still needs a look at what it connects to.
const _forbidden = [
  'admob',
  'amplitude',
  'analytics',
  'anthropic',
  'appcenter',
  'appsflyer',
  'bugsnag',
  'clarity',
  'crashlytics',
  'datadog',
  'firebase',
  'gemini',
  'generative_ai',
  'instabug',
  'langchain',
  'launchdarkly',
  'mixpanel',
  'mobile_ads',
  'newrelic',
  'onesignal',
  'openai',
  'posthog',
  'remote_config',
  'rollbar',
  'sentry',
  'telemetry',
];

void main() {
  // Every package in the app, including the ones other packages pull in.
  final locked = _keysUnder('packages', File('pubspec.lock').readAsLinesSync());

  test('no package phones home', () {
    expect(locked, contains('drift'), reason: 'pubspec.lock was not read');
    expect([
      for (final name in locked)
        if (_forbidden.any(name.contains)) name,
    ], isEmpty);
  });

  test('every package the app asks for is in the README', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final readme = File('README.md').readAsStringSync();
    final direct = {
      ..._keysUnder('dependencies', pubspec),
      ..._keysUnder('dev_dependencies', pubspec),
    }.difference({'flutter', 'flutter_test', 'flutter_lints'});

    expect(direct, contains('drift'), reason: 'pubspec.yaml was not read');
    expect([
      for (final name in direct)
        if (!readme.contains('`$name`')) name,
    ], isEmpty);
  });
}

/// The names one level below the top-level [section] of a YAML file.
Set<String> _keysUnder(String section, List<String> lines) => lines
    .skipWhile((line) => line != '$section:')
    .skip(1)
    .takeWhile((line) => line.isEmpty || line.startsWith(' '))
    .map(RegExp(r'^  (\w+):').firstMatch)
    .nonNulls
    .map((match) => match[1]!)
    .toSet();
