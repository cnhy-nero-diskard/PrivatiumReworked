import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Runs tool/release.sh in a made-up repository, with a GitHub of its own next to
/// it. Whatever it calls to check and build the app is a stand-in, which only
/// writes down how it was called.
void main() {
  late Directory folder;
  late String repository;
  late File calls;

  /// What the stand-ins do, as shell commands.
  late File behavior;

  String git(List<String> arguments, {String? where}) {
    final result = Process.runSync(
      'git',
      arguments,
      workingDirectory: where ?? repository,
      environment: _onlyThis(folder),
    );
    expect(result.exitCode, 0, reason: '$arguments: ${result.stderr}');
    return '${result.stdout}'.trim();
  }

  void write(String path, String text) => File('$repository/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  void commit(String message) {
    git(['add', '--all']);
    git(['commit', '--quiet', '--message', message]);
  }

  /// The version that is about to be released.
  void raise(String version, {String news = '- It is quicker.'}) {
    write('pubspec.yaml', 'name: made_up\nversion: $version\n');
    write(
      'CHANGELOG.md',
      '# What is new\n\n## ${version.split('+').first}\n\n$news\n\n'
          '## 1.0.0\n\n- The first version.\n',
    );
  }

  setUp(() {
    folder = Directory.systemTemp.createTempSync('privatium_release_');
    addTearDown(() => folder.deleteSync(recursive: true));
    repository = '${folder.path}/repository';
    calls = File('${folder.path}/calls')..createSync();
    behavior = File('${folder.path}/behavior')..createSync();

    void standIn(String path, String name) {
      File(path)
        ..createSync(recursive: true)
        ..writeAsStringSync(
          '#!/bin/sh\n'
          'call="$name \$*"\n'
          'echo "\$call" >> "${calls.path}"\n'
          '. "${behavior.path}"\n',
        );
      Process.runSync('chmod', ['+x', path]);
    }

    standIn('${folder.path}/bin/flutter', 'flutter');
    standIn('${folder.path}/bin/dart', 'dart');

    // Whatever this Git calls the first branch by itself.
    git(['init', '--quiet', '--bare', 'github'], where: folder.path);
    git([
      'symbolic-ref',
      'HEAD',
      'refs/heads/main',
    ], where: '${folder.path}/github');
    git(['clone', '--quiet', 'github', 'repository'], where: folder.path);
    git(['symbolic-ref', 'HEAD', 'refs/heads/main']);
    standIn('$repository/tool/check_identity.sh', 'tool/check_identity.sh');
    File('tool/release.sh').copySync('$repository/tool/release.sh');
    write('.gitignore', '/android/key.properties\n/.env.google\n/build/\n');
    raise('1.0.0+1');
    commit('The first version');
    git(['tag', 'v1.0.0']);
    raise('1.1.0+4');
    commit('Another version');
    git(['push', '--quiet', '--tags', 'origin', 'main']);
    write('android/key.properties', 'storeFile=made up\n');
    write('.env.google', 'made up\n');
  });

  /// Runs it, and returns what it says.
  ({int exitCode, String text}) release() {
    calls.writeAsStringSync('');
    final result = Process.runSync(
      '$repository/tool/release.sh',
      const [],
      environment: _onlyThis(folder),
    );
    return (
      exitCode: result.exitCode,
      text: '${result.stdout}${result.stderr}'.trim(),
    );
  }

  /// Expects it to stop with something that has all of [words] in it.
  void expectStop(List<String> words, {bool isChecked = false}) {
    final (:exitCode, :text) = release();
    expect(exitCode, 1, reason: text);
    for (final word in words) {
      expect(text, contains(word));
    }
    expect(git(['tag']), 'v1.0.0');
    expect(calls.readAsLinesSync(), isChecked ? isNotEmpty : isEmpty);
  }

  test('it does what the README asks for before a commit', () {
    final (:exitCode, :text) = release();
    expect(exitCode, 0, reason: text);
    expect(text, endsWith('1.1.0 (4) can be released.'));

    final readme = File('README.md').readAsStringSync();
    final start = readme.indexOf('\n## Run the required checks\n');
    final section = readme.substring(start, readme.indexOf('\n## ', start + 1));
    final commands = [
      for (final match in RegExp(
        r'^(?:(?:flutter|dart|tool/)\S* .+)$|`(flutter [^`]+)`',
        multiLine: true,
      ).allMatches(section))
        match[1] ?? match[0]!,
    ];
    expect(commands, hasLength(8));
    expect(calls.readAsLinesSync(), commands);
  });

  group('it stops', () {
    test('on another branch', () {
      git(['switch', '--quiet', '--create', 'an-idea']);
      expectStop(['made from main', 'an-idea']);
      git(['switch', '--quiet', '--detach']);
      expectStop(['made from main', 'no branch']);
    });

    test('if something is not committed', () {
      write('lib/new.dart', '');
      expectStop(["aren't committed", 'lib/']);
      File('$repository/lib/new.dart').deleteSync();
      write('pubspec.yaml', 'version: 1.2.0+5\n');
      expectStop(["aren't committed", 'pubspec.yaml']);
    });

    test('if GitHub has something else on main', () {
      write('one.txt', '');
      commit('Only here');
      expectStop(['GitHub is behind main, by 1']);

      git(['clone', '--quiet', 'github', 'elsewhere'], where: folder.path);
      final elsewhere = '${folder.path}/elsewhere';
      git(['switch', '--quiet', 'main'], where: elsewhere);
      File('$elsewhere/two.txt').createSync();
      git(['add', 'two.txt'], where: elsewhere);
      git(['commit', '--quiet', '-m', 'Only there'], where: elsewhere);
      git(['push', '--quiet', 'origin', 'main'], where: elsewhere);
      expectStop(['different ways, by 1 and 1']);

      git(['reset', '--quiet', '--hard', 'HEAD~1']);
      expectStop(['main is behind GitHub, by 1']);
    });

    test('without what Git does not have', () {
      File('$repository/.env.google').deleteSync();
      expectStop(['no .env.google', "can't sync"]);
      File('$repository/android/key.properties').deleteSync();
      expectStop(['no android/key.properties', "can't be signed"]);
    });

    /// Has a commit on main and on GitHub.
    void merge(String message) {
      commit(message);
      git(['push', '--quiet', 'origin', 'main']);
    }

    test('if the version is not one, or not a new one', () {
      raise('1.1');
      merge('No version');
      expectStop(['The version in pubspec.yaml is 1.1,']);
      raise('1.0.0+5');
      merge('An old version');
      expectStop(['a release 1.0.0 already']);
    });

    test('if the build number is not higher than all before', () {
      raise('1.1.0+1');
      merge('The same build number');
      expectStop(['build number is 1,', 'the last release had 1.']);

      // Also if only the APK is left of that one. As numbers, not as text.
      raise('1.1.0+9');
      merge('Another build number');
      File('${folder.path}/Privatium-releases/Privatium-1.0.9+10.apk')
          .createSync(recursive: true);
      expectStop(['build number is 9,', 'the last release had 10.']);
    });

    test('if nothing says what is new', () {
      raise('1.1.0+4', news: '');
      merge('No news');
      expectStop(["doesn't say what's new in 1.1.0"]);
      write('CHANGELOG.md', '## 1.1.00\n\n- Another one.\n');
      merge('No section');
      expectStop(["doesn't say what's new in 1.1.0"]);
    });

    test('at the first check that fails', () {
      release();
      final all = calls.readAsLinesSync();
      for (final (at, call) in all.indexed) {
        behavior.writeAsStringSync('[ "\$call" != "$call" ]\n');
        expectStop(['this has failed: $call'], isChecked: true);
        expect(calls.readAsLinesSync(), all.take(at + 1));
      }
    });

    test('if the checks have changed something', () {
      behavior.writeAsStringSync('echo made up > pubspec.lock\n');
      expectStop(['the checks have changed', 'pubspec.lock'], isChecked: true);
    });
  });
}

/// Neither the Git settings of whoever runs this, nor their home folder.
Map<String, String> _onlyThis(Directory folder) => {
  'PATH': '${folder.path}/bin:${Platform.environment['PATH']}',
  'HOME': folder.path,
  'GIT_CONFIG_GLOBAL': '/dev/null',
  'GIT_CONFIG_NOSYSTEM': '1',
  for (final who in ['AUTHOR', 'COMMITTER']) ...{
    'GIT_${who}_NAME': 'Made Up',
    'GIT_${who}_EMAIL': 'made.up@example.com',
  },
};
