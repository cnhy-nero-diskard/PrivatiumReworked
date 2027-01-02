import 'package:flutter/services.dart' show rootBundle;

/// What is new in a version of the app, as plain text to show.
typedef VersionNews = ({String version, String news});

/// CHANGELOG.md, which has a section for each version of the app.
///
/// It is in the app itself, and in every APK. So an app can say what is new in
/// it, and a Mac what is new in the update that it sends.
final class Changelog {
  Changelog._(this.versions);

  /// Reads [text], which is CHANGELOG.md. What it has above the first version is
  /// about the file itself.
  factory Changelog.parse(String text) {
    final [_, ...sections] = text.replaceAll('\r\n', '\n').split(_heading);
    final versions = [for (final match in _heading.allMatches(text)) match[1]!];
    return Changelog._([
      for (final (at, version) in versions.indexed)
        (version: version, news: plain(sections[at])),
    ]);
  }

  /// The one of this app.
  static Future<Changelog> ofThisApp() async =>
      Changelog.parse(await rootBundle.loadString(asset));

  /// Its name among the assets of the app.
  static const asset = 'CHANGELOG.md';

  static final _heading = RegExp(
    r'^## (\d+\.\d+\.\d+)[^\S\n]*$',
    multiLine: true,
  );

  /// A section without Markdown. A line that is indented goes on from the one
  /// before. What is plain text already stays as it is.
  static String plain(String section) => section
      .trim()
      .replaceAll(RegExp(r'\n[^\S\n]+(?=\S)'), ' ')
      .replaceAll(RegExp(r'^[-*] +', multiLine: true), '• ');

  /// All there are, in the order of the file.
  final List<VersionNews> versions;

  /// What is new in [version]. Null if there is nothing about it.
  String? newsOf(String version) {
    for (final each in versions) {
      if (each.version == version && each.news.isNotEmpty) return each.news;
    }
    return null;
  }

  /// What is new in all versions after [version].
  List<VersionNews> since(String version) => [
    for (final each in versions)
      if (_compare(each.version, version) > 0) each,
  ];

  /// By the numbers in them, as 1.10.0 comes after 1.9.0.
  static int _compare(String a, String b) {
    final (left, right) = (_numbers(a), _numbers(b));
    for (var at = 0; at < 3; at++) {
      if (left[at] != right[at]) return left[at].compareTo(right[at]);
    }
    return 0;
  }

  static List<int> _numbers(String version) {
    final numbers = [
      for (final match in RegExp(r'\d+').allMatches(version))
        int.parse(match[0]!),
    ];
    return [for (var at = 0; at < 3; at++) numbers.elementAtOrNull(at) ?? 0];
  }
}
