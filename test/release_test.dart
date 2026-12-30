import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _apk = 'build/app/outputs/flutter-apk/app-release.apk';
const _app = 'build/macos/Build/Products/Release/Privatium.app';

/// Runs tool/release.sh in a made-up repository, with a GitHub of its own next to
/// it. Whatever it calls to check, build and look at the app is a stand-in. These
/// apps are text files that say `<version> <key>`.
void main() {
  /// The stand-ins. macOS takes a moment to look at every new script, so these
  /// are only written once.
  late Directory tools;

  late Directory folder;
  late String repository;

  /// What the script has asked for, one per line.
  late File calls;

  /// What else the stand-ins do, as shell commands. They can change the `$full`
  /// version and the `$key` of what is built.
  late File behavior;

  File kept(String version) =>
      File('${folder.path}/Privatium-releases/Privatium-$version.apk');

  String git(List<String> arguments, {String? where}) {
    final result = Process.runSync(
      'git',
      arguments,
      workingDirectory: where ?? repository,
      environment: _onlyThis(folder, tools),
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

  /// Has a commit on main and on GitHub.
  void merge(String message) {
    commit(message);
    git(['push', '--quiet', 'origin', 'main']);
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

  setUpAll(() {
    tools = Directory.systemTemp.createTempSync('privatium_tools_');
    void script(String path, String text) {
      File('${tools.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync('#!/bin/sh\n$text');
      Process.runSync('chmod', ['+x', '${tools.path}/$path']);
    }

    // Writes down how it was called, and makes an app if it was for that.
    script('stand_in', '''
case \$0 in */bin/*) call="\${0##*/} \$*" ;; *) call="\$0 \$*" ;; esac
echo "\$call" >> "\$HOME/calls"
full=\$(sed -n 's/^version: //p' pubspec.yaml) key=ab12
. "\$HOME/behavior"
case \$call in
  'flutter build apk --release '*) to=$_apk ;;
  'flutter build macos --release '*) to=$_app/Contents/Info.plist ;;
  *) exit 0 ;;
esac
mkdir -p "\$(dirname "\$to")"
echo "\$full \$key" > "\$to"
''');
    script('bin/plutil', r'''
read -r full key < "$6"
case $2 in
  CFBundleShortVersionString) echo "${full%+*}" ;;
  CFBundleVersion) echo "${full#*+}" ;;
esac
''');
    for (final name in ['flutter', 'dart']) {
      Link('${tools.path}/bin/$name').createSync('${tools.path}/stand_in');
    }
    script('sdk/build-tools/9.0.0/apksigner', 'exit 1\n');
    script('sdk/build-tools/10.0.0/aapt2', r'''
read -r full key < "$3"
echo "package: name='x' versionCode='${full#*+}' versionName='${full%+*}' y='16'"
echo "sdkVersion:'28'"
''');
    script('sdk/build-tools/10.0.0/apksigner', r'''
read -r full key < "$3"
[ -n "$key" ] || { echo 'DOES NOT VERIFY' >&2; exit 1; }
echo "WARNING: Something about Java" >&2
echo "Signer #1 certificate SHA-256 digest: $key$key"
echo "Signer #1 certificate SHA-1 digest: $key"
''');
  });

  tearDownAll(() => tools.deleteSync(recursive: true));

  setUp(() {
    folder = Directory.systemTemp.createTempSync('privatium_release_');
    addTearDown(() => folder.deleteSync(recursive: true));
    repository = '${folder.path}/repository';
    calls = File('${folder.path}/calls')..createSync();
    behavior = File('${folder.path}/behavior')..createSync();

    // Whatever this Git calls the first branch by itself.
    final github = '${folder.path}/github';
    git(['init', '--quiet', '--bare', 'github'], where: folder.path);
    git(['symbolic-ref', 'HEAD', 'refs/heads/main'], where: github);
    git(['clone', '--quiet', 'github', 'repository'], where: folder.path);
    git(['symbolic-ref', 'HEAD', 'refs/heads/main']);
    Link('$repository/tool/check_identity.sh')
        .createSync('${tools.path}/stand_in', recursive: true);
    Link('$repository/tool/release.sh')
        .createSync(File('tool/release.sh').absolute.path);
    write('.gitignore', '/android/key.properties\n/.env.google\n/build/\n');
    raise('1.0.0+1');
    commit('The first version');
    git(['tag', 'v1.0.0']);
    git(['push', '--quiet', 'origin', 'v1.0.0']);
    raise('1.1.0+4');
    merge('Another version');
    write('android/key.properties', 'storeFile=made up\n');
    write('.env.google', 'made up\n');
    kept('1.0.0+1')
      ..createSync(recursive: true)
      ..writeAsStringSync('1.0.0+1 ab12\n');
  });

  /// Runs it, and returns what it says. If it asks something, it gets [answer].
  ({int exitCode, String text}) release({String answer = ''}) {
    calls.writeAsStringSync('');
    final result = Process.runSync('sh', [
      '-c',
      r'printf %s "$1" | "$2"',
      'sh',
      answer,
      '$repository/tool/release.sh',
    ], environment: _onlyThis(folder, tools));
    return (
      exitCode: result.exitCode,
      text: '${result.stdout}${result.stderr}'.trim(),
    );
  }

  /// Expects it to stop with something that has all of [words] in it, and to
  /// leave nothing that looks like a release.
  void expectStop(
    List<String> words, {
    bool isChecked = false,
    String answer = '',
  }) {
    final (:exitCode, :text) = release(answer: answer);
    expect(exitCode, 1, reason: text);
    for (final word in words) {
      expect(text, contains(word));
    }
    expect(git(['tag']), 'v1.0.0');
    expect(kept('1.1.0+4').existsSync(), isFalse);
    expect(calls.readAsLinesSync(), isChecked ? isNotEmpty : isEmpty);
  }

  test('a release is kept and tagged, on this Mac only', () {
    final onGitHub = git(['ls-remote', 'origin']);
    final (:exitCode, :text) = release();
    expect(exitCode, 0, reason: text);
    // Only a name for the commit, without the one of whoever made it.
    expect(git(['cat-file', '-t', 'v1.1.0']), 'commit');
    expect(git(['rev-parse', 'v1.1.0']), git(['rev-parse', 'HEAD']));
    expect(git(['ls-remote', 'origin']), onGitHub);
    expect(git(['status', '--porcelain']), isEmpty);

    // What is left to do, in the order to do it.
    final apk = kept('1.1.0+4');
    final places = [
      for (final step in [
        '1.1.0 (4)',
        'git push origin v1.1.0',
        'Send update',
        apk.path,
        'rm -r /Applications/Privatium.app',
        'ditto $_app /Applications/Privatium.app',
      ])
        text.indexOf(step),
    ];
    expect(places, everyElement(isNonNegative));
    expect(places, [...places]..sort());

    Directory('$repository/build').deleteSync(recursive: true);
    expect(apk.readAsStringSync(), '1.1.0+4 ab12\n');
    expect(apk.parent.listSync(), hasLength(2));
    // There is no second one of the same.
    expect(release().text, contains('a release 1.1.0 already'));
  });

  test('it does what the README asks for before a commit', () {
    final (:exitCode, :text) = release();
    expect(exitCode, 0, reason: text);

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
    expect(calls.readAsLinesSync(), [
      ...commands,
      'flutter build apk --release --target-platform android-arm64',
      'flutter build macos --release --dart-define-from-file=.env.google',
      'tool/check_identity.sh release $_apk',
      'tool/check_identity.sh release $_app',
    ]);
  });

  test('nothing of a rehearsal gets into it', () {
    // Flutter builds lib/main.dart, unless it is told otherwise.
    release();
    expect(
      calls.readAsStringSync(),
      isNot(contains(RegExp(r' (-t|--target)[ =]'))),
    );
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File) continue;
      expect(file.readAsStringSync(), isNot(contains('rehears')));
    }
  });

  test('without an earlier release, it asks about the key', () {
    kept('1.0.0+1').deleteSync();
    for (final answer in ['', 'no\n', 'y\n']) {
      expectStop(
        ['no APK of an earlier release', 'AB:12', 'There is no release.'],
        isChecked: true,
        answer: answer,
      );
    }
    final (:exitCode, :text) = release(answer: 'yes\n');
    expect(exitCode, 0, reason: text);
    expect(git(['tag']), 'v1.0.0\nv1.1.0');
    expect(kept('1.1.0+4').existsSync(), isTrue);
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
      kept('1.0.9+10').createSync();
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

    test('at the first check or build that fails', () {
      // This gets as far as the key.
      behavior.writeAsStringSync('key=cd34\n');
      release();
      final all = calls.readAsLinesSync();
      expect(all, hasLength(12));
      for (final (at, call) in all.indexed) {
        behavior.writeAsStringSync('[ "\$call" != "$call" ] || exit 1\n');
        expectStop(['this has failed: $call'], isChecked: true);
        expect(calls.readAsLinesSync(), all.take(at + 1));
      }
    });

    test('if the checks have changed something', () {
      behavior.writeAsStringSync('echo made up > pubspec.lock\n');
      expectStop(['the checks have changed', 'pubspec.lock'], isChecked: true);
    });

    test('if an app is another version than the source', () {
      for (final (platform, app) in [('apk', _apk), ('macos', _app)]) {
        behavior.writeAsStringSync(
          'case \$call in "flutter build $platform --release "*) '
          'full=1.0.9+3 ;; esac\n',
        );
        expectStop(['$app is 1.0.9+3, and not 1.1.0+4.'], isChecked: true);
      }
    });

    test('if it is signed with another key than the last release', () {
      behavior.writeAsStringSync('key=cd34\n');
      expectStop([
        'another key',
        kept('1.0.0+1').path,
        'Phones would refuse',
      ], isChecked: true);

      // The last one counts, by its number and not as text.
      kept('1.0.8+3').writeAsStringSync('1.0.8+3 cd34\n');
      kept('1.0.9+2').writeAsStringSync('1.0.9+2 ab12\n');
      kept('copy').writeAsStringSync('1.0.7+1 ab12\n');
      expect(release().exitCode, 0);
    });

    test('if Android would not accept one of the two', () {
      behavior.writeAsStringSync('key=\n');
      expectStop(["wouldn't accept", _apk, 'DOES NOT VERIFY'], isChecked: true);
      behavior.writeAsStringSync('');
      kept('1.0.0+1').writeAsStringSync('');
      expectStop(["wouldn't accept", kept('1.0.0+1').path], isChecked: true);
    });
  });
}

/// Neither the Git settings of whoever runs this, nor their home folder.
Map<String, String> _onlyThis(Directory home, Directory tools) => {
  'PATH': '${tools.path}/bin:${Platform.environment['PATH']}',
  'HOME': home.path,
  'ANDROID_HOME': '${tools.path}/sdk',
  'PRIVATIUM_RELEASES': '',
  'GIT_CONFIG_GLOBAL': '/dev/null',
  'GIT_CONFIG_NOSYSTEM': '1',
  for (final who in ['AUTHOR', 'COMMITTER']) ...{
    'GIT_${who}_NAME': 'Made Up',
    'GIT_${who}_EMAIL': 'made.up@example.com',
  },
};
