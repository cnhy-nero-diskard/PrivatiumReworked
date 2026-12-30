/// What a version of the app is called, such as "Version 1.1.0 (4)". Up to 1.0.1,
/// a device doesn't say which one it has.
String versionText(String? version, int? build) => switch ((version, build)) {
  (final version?, final build?) => 'Version $version ($build)',
  (final version?, null) => 'Version $version',
  _ => 'Version unknown',
};
