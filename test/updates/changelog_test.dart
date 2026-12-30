import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/updates/changelog.dart';

const _text = '''
# Changelog

About this file. ## 9.9.9 is no heading in here.

## 1.10.0

- The third.

## 1.9.0

- The second, which
  goes on in another line.
- And more.

Not in a list.

## 1.0.0
- The first.
''';

void main() {
  final changelog = Changelog.parse(_text);

  test('each version has a section, as plain text', () {
    expect(changelog.versions, [
      (version: '1.10.0', news: '• The third.'),
      (
        version: '1.9.0',
        news:
            '• The second, which goes on in another line.\n• And more.\n\n'
            'Not in a list.',
      ),
      (version: '1.0.0', news: '• The first.'),
    ]);
  });

  test('one of them can be read', () {
    expect(changelog.newsOf('1.0.0'), '• The first.');
    expect(changelog.newsOf('1.0'), isNull);
    expect(changelog.newsOf('9.9.9'), isNull);
    expect(changelog.newsOf('1.1.0'), isNull);
  });

  test('or all since another', () {
    List<String> since(String version) => [
      for (final each in changelog.since(version)) each.version,
    ];
    expect(since('1.0.0'), ['1.10.0', '1.9.0']);
    expect(since('1.9.0'), ['1.10.0']);
    expect(since('1.10.0'), isEmpty);
    expect(since('2.0.0'), isEmpty);
    // One that had no section.
    expect(since('1.9.5'), ['1.10.0']);
    expect(since('0.1.0'), hasLength(3));
  });

  test('a file with other line endings says the same', () {
    final other = Changelog.parse(_text.replaceAll('\n', '\r\n'));
    expect(other.versions, changelog.versions);
  });

  test('a section with nothing in it says nothing', () {
    final empty = Changelog.parse('## 1.1.0\n\n## 1.0.0\n\n- The first.\n');
    expect(empty.newsOf('1.1.0'), isNull);
    expect(empty.newsOf('1.0.0'), '• The first.');
    expect(Changelog.parse('').versions, isEmpty);
  });

  group('the one of this app', () {
    late Changelog changelog;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      changelog = await Changelog.ofThisApp();
    });

    test('is the file in the repository', () {
      final file = Changelog.parse(File('CHANGELOG.md').readAsStringSync());
      expect(changelog.versions, file.versions);
    });

    test('says what is new in the version of pubspec.yaml', () {
      final version = RegExp(
        r'^version: ([\d.]+)\+\d+$',
        multiLine: true,
      ).firstMatch(File('pubspec.yaml').readAsStringSync())![1]!;
      expect(
        changelog.newsOf(version),
        isNotNull,
        reason: 'CHANGELOG.md needs a section for $version',
      );
    });

    test('has the newest version first, and something about each', () {
      final names = [for (final each in changelog.versions) each.version];
      expect(names, containsAllInOrder(['1.0.1', '1.0.0']));
      for (final (at, version) in names.indexed) {
        expect([
          for (final each in changelog.since(version)) each.version,
        ], names.take(at));
        expect(changelog.newsOf(version), isNotNull, reason: version);
      }
    });

    test('has no formatting, which nothing would show', () {
      for (final (version: _, :news) in changelog.versions) {
        expect(news, isNot(matches(RegExp(r'[`*_#]|\]\(|https?:'))));
      }
    });
  });
}
