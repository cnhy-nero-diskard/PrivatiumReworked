import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/updates/changelog.dart';
import 'package:privatium/updates/update_note.dart';

const _apk = 'build/app/outputs/flutter-apk/app-release.apk';
const _app = 'build/macos/Build/Products/Release/Privatium.app';

/// Runs tool/release.sh in a made-up repository, with a GitHub of its own next to
/// it. Whatever it calls to check, build, look at and publish the app is a
/// stand-in, so nothing can get to the real GitHub. These apps are text files that
/// say `<version> <key>`.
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
  File keptNote(String version) =>
      File('${folder.path}/Privatium-releases/Privatium-$version.json');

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
    // GitHub, apart from what Git does there. The release is in `published`.
    script('bin/gh', r'''
call="gh $*" there=$HOME/published
echo "$call" >> "$HOME/calls"
. "$HOME/behavior"
# All of the files among what it was called with.
upload() {
  mkdir -p "$there/files"
  for each in "$@"; do
    case $each in *.apk | *.json) cp "$each" "$there/files" ;; esac
  done
}
tag=${3:-}
case $call in
  'gh repo view '*) echo https://github.com/made-up/app ;;
  'gh release view '*)
    [ -d "$there" ] || { echo 'release not found' >&2; exit 1; }
    case $5 in
      isDraft) cat "$there/is_draft" ;;
      assets)
        ls "$there/files" | while read -r name; do
          echo "$name https://github.com/made-up/app/releases/download/$tag/$name"
        done ;;
    esac ;;
  'gh release create '*)
    git ls-remote --exit-code origin "refs/tags/$tag" > /dev/null || exit 1
    mkdir "$there"
    for notes in "$@"; do :; done
    cp "$notes" "$there/notes"
    echo false > "$there/is_draft"
    upload "$@" ;;
  'gh release upload '*) upload "$@" ;;
  'gh release edit '*--draft=false*) echo false > "$there/is_draft" ;;
  *) exit 1 ;;
esac
''');
    script('bin/curl', r'''
call="curl $*"
echo "$call" >> "$HOME/calls"
. "$HOME/behavior"
while [ "$1" != --output ]; do shift; done
cp "$HOME/published/files/${3##*/}" "$2"
''');
    script('sdk/build-tools/9.0.0/apksigner', 'exit 1\n');
    script('sdk/build-tools/10.0.0/aapt2', r'''
read -r full key < "$3"
echo "package: name='x' versionCode='${full#*+}' versionName='${full%+*}' y='16'"
echo "minSdkVersion:'28'"
echo "targetSdkVersion:'36'"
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
    write(
      'lib/updates/github_releases.dart',
      '// This version finds releases.\n',
    );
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
    expect(keptNote('1.1.0+4').existsSync(), isFalse);
    expect(calls.readAsLinesSync(), isChecked ? isNotEmpty : isEmpty);
    expect(calls.readAsStringSync(), isNot(contains('gh ')));
  }

  /// What is on GitHub: the commits and tags, and a file of the release.
  String onGitHub() => git(['ls-remote', 'origin']);
  File published(String name) => File('${folder.path}/published/$name');
  File publishedApk() => published('files/Privatium-1.1.0+4.apk');
  File publishedNote() => published('files/update.json');

  /// What it has asked of GitHub that changes something there.
  List<String> changes() => [
    for (final call in calls.readAsLinesSync())
      if (call.startsWith('gh ') && !call.contains(' view ')) call,
  ];

  /// Expects all [steps] to be in [text], one after the other.
  void expectInOrder(String text, List<String> steps) {
    var at = 0;
    for (final step in steps) {
      final place = text.indexOf(step, at);
      expect(place, isNonNegative, reason: 'No "$step" after that in $text');
      at = place + step.length;
    }
  }

  test('without a yes, a release is kept and tagged on this Mac only', () {
    final before = onGitHub();
    final apk = kept('1.1.0+4');
    for (final (at, answer) in ['', 'no\n', 'y\n'].indexed) {
      final (:exitCode, :text) = release(answer: answer);
      expect(exitCode, 0, reason: text);
      // Only a name for the commit, without the one of whoever made it.
      expect(git(['cat-file', '-t', 'v1.1.0']), 'commit');
      expect(git(['rev-parse', 'v1.1.0']), git(['rev-parse', 'HEAD']));
      expect(onGitHub(), before);
      expect(changes(), isEmpty);
      expect(git(['status', '--porcelain']), isEmpty);

      // It is only made once, and then what is left to do, in the order to do it.
      expectInOrder(text, [
        at == 0 ? '1.1.0 (4) is built' : 'a release 1.1.0 already',
        'Should it go on GitHub now?',
        "isn't on GitHub. Run this again",
        'Send update',
        apk.path,
        'rm -r /Applications/Privatium.app',
        'ditto $_app /Applications/Privatium.app',
      ]);
      expect(
        calls.readAsStringSync(),
        at == 0 ? contains('flutter') : isNot(contains('flutter')),
      );
    }

    Directory('$repository/build').deleteSync(recursive: true);
    expect(apk.readAsStringSync(), '1.1.0+4 ab12\n');
    expect(apk.parent.listSync(), hasLength(3));
  });

  test('the note of a release is one that the app can read', () {
    const news =
        '- It says "hello", and \'bye\' with a \\ and a \$HOME.\n'
        '- On a Mac, ⌘/ shows all keys,\n'
        '  and `this` goes on.\n'
        '\n'
        '- 100 % of it – really.';
    raise('1.1.0+4', news: news);
    merge('More to say');
    final (:exitCode, :text) = release();
    expect(exitCode, 0, reason: text);

    final json = jsonDecode(keptNote('1.1.0+4').readAsStringSync());
    final apk = kept('1.1.0+4').readAsBytesSync();
    final note = UpdateNote.fromJson(json as Map<String, Object?>);
    expect(
      note,
      UpdateNote(
        version: '1.1.0',
        build: 4,
        size: apk.length,
        sha256: '${sha256.convert(apk)}',
        news: news,
        android: 28,
      ),
    );
    // Neither more nor less than what goes through Google Drive.
    expect(json, note.toJson());
    // As the Mac would say it, which reads the changelog in the APK.
    expect(
      Changelog.plain(note.news),
      Changelog.parse('## 1.1.0\n\n$news\n').newsOf('1.1.0'),
    );
  });

  test('a release for any Android has a note as well', () {
    final aapt = File('${tools.path}/sdk/build-tools/10.0.0/aapt2');
    final before = aapt.readAsStringSync();
    addTearDown(() => aapt.writeAsStringSync(before));
    for (final (says, android) in [
      ('', null),
      // What an older one calls it.
      ("sdkVersion:'29'", 29),
    ]) {
      aapt.writeAsStringSync(
        before.replaceFirst("echo \"minSdkVersion:'28'\"", 'echo "$says"'),
      );
      final (:exitCode, :text) = release();
      expect(exitCode, 0, reason: text);
      final note = UpdateNote.fromJson(
        jsonDecode(keptNote('1.1.0+4').readAsStringSync())
            as Map<String, Object?>,
      );
      expect(note.android, android);
      git(['tag', '--delete', 'v1.1.0']);
      kept('1.1.0+4').deleteSync();
    }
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
    final asked = calls.readAsLinesSync();
    final first = asked.indexWhere((call) => call.startsWith('gh '));
    expect(asked.skip(first), everyElement(startsWith('gh ')));
    expect(asked.take(first), [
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
    // That was about the key, and not about GitHub.
    expect(changes(), isEmpty);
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
      expectStop(['a release 1.0.0 already', '1.0.0+1. Raise the version']);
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

  group('on GitHub,', () {
    /// Expects it to end well, with the whole release there.
    String expectPublished({String answer = 'yes\n', bool hasNote = true}) {
      final (:exitCode, :text) = release(answer: answer);
      expect(exitCode, 0, reason: text);
      expect(
        git(['ls-remote', 'origin', 'refs/tags/v1.1.0']),
        '${git(['rev-parse', 'v1.1.0'])}\trefs/tags/v1.1.0',
      );
      expect(published('is_draft').readAsStringSync(), 'false\n');
      expect(
        publishedApk().readAsBytesSync(),
        kept('1.1.0+4').readAsBytesSync(),
      );
      if (hasNote) {
        expect(
          publishedNote().readAsBytesSync(),
          keptNote('1.1.0+4').readAsBytesSync(),
        );
      } else {
        expect(publishedNote().existsSync(), isFalse);
      }
      expect(text, contains('github.com/made-up/app/releases/tag/v1.1.0'));
      return text;
    }

    /// Expects it to fail with something that has all of [words] in it, and that
    /// the release that was made is still there to go on with.
    void expectFailure(List<String> words, {String answer = 'yes\n'}) {
      final (:exitCode, :text) = release(answer: answer);
      expect(exitCode, 1, reason: text);
      for (final word in words) {
        expect(text, contains(word));
      }
      expect(git(['tag']), 'v1.0.0\nv1.1.0');
      expect(kept('1.1.0+4').readAsStringSync(), '1.1.0+4 ab12\n');
    }

    /// Has [call] fail, after it has done [first].
    void fail(String call, {String first = ''}) => behavior.writeAsStringSync(
      'case \$call in "$call"*) $first exit 1 ;; esac\n',
    );

    /// That nothing is built a second time, as that would be another file.
    void expectNotBuilt() =>
        expect(calls.readAsStringSync(), isNot(contains('flutter')));

    test('a release has the APK that was kept, and what is new', () {
      final text = expectPublished();
      expectInOrder(text, [
        '1.1.0 (4) is built',
        'Should it go on GitHub now?',
        'releases/tag/v1.1.0',
        'within a day, or at once with "Check now"',
        'Settings > About',
        'Open that page in its browser',
        'Send update',
        kept('1.1.0+4').path,
        'rm -r /Applications/Privatium.app',
        'ditto $_app /Applications/Privatium.app',
      ]);

      final notes = published('notes').readAsStringSync();
      expect(
        notes,
        startsWith('- It is quicker.\n\n## Install it on Android\n\n'),
      );
      expect(notes, contains("**Don't uninstall Privatium"));
      expect(
        notes,
        contains(
          '(https://github.com/made-up/app/blob/v1.1.0/README.md'
          '#release-builds)',
        ),
      );
      final sum = sha256.convert(kept('1.1.0+4').readAsBytesSync());
      expect(notes, endsWith('`$sum`\n'));

      expect(
        changes().single,
        startsWith('gh release create v1.1.0 ${kept('1.1.0+4').path} '),
      );
      expect(
        changes().single,
        contains(
          '/update.json --verify-tag '
          '--latest --title Privatium 1.1.0 --notes-file ',
        ),
      );
      // What arrives is looked at as by anyone, without the sign-in of whoever
      // has published it, and isn't left behind.
      final asked = calls.readAsLinesSync();
      for (final (call, path) in [
        (
          asked[asked.length - 2],
          'releases/download/v1.1.0/Privatium-1.1.0+4.apk',
        ),
        // The very address that the app asks.
        (asked.last, 'releases/latest/download/update.json'),
      ]) {
        final arrived = RegExp(
          r'^curl --fail --silent --show-error --location --output (\S+) '
          '${RegExp.escape('https://github.com/made-up/app/$path')}\$',
        ).firstMatch(call)![1]!;
        expect(File(arrived).parent.existsSync(), isFalse);
      }
      expect(git(['status', '--porcelain']), isEmpty);
    });

    test('a release can wait, and is then what it was when it was made', () {
      release();
      raise('1.1.0+4', news: '- This came later.');
      merge('Something else');
      Directory('$repository/build').deleteSync(recursive: true);
      File('$repository/.env.google').deleteSync();
      File('$repository/android/key.properties').deleteSync();

      final text = expectPublished();
      expectNotBuilt();
      expect(git(['rev-parse', 'v1.1.0']), git(['rev-parse', 'HEAD~1']));
      expect(
        published('notes').readAsStringSync(),
        startsWith('- It is quicker.\n'),
      );
      expect(
        publishedNote().readAsStringSync(),
        allOf(contains('It is quicker.'), isNot(contains('came later'))),
      );
      // Or someone would delete the app on the Mac, and have no other.
      expectInOrder(text, [
        "isn't in the build folder any more",
        'git switch --detach v1.1.0',
        'flutter build macos --release --dart-define-from-file=.env.google',
        'rm -r /Applications/Privatium.app',
      ]);
    });

    test('it goes on if the tag did not get there', () {
      final before = onGitHub();
      git(['config', 'remote.origin.pushurl', '${folder.path}/nowhere']);
      expectFailure(['Run this again to go on from here']);
      expect(onGitHub(), before);
      expect(changes(), isEmpty);

      git(['config', '--unset', 'remote.origin.pushurl']);
      expectPublished();
      expectNotBuilt();
    });

    test('it goes on if only the tag got there', () {
      fail('gh release create ');
      expectFailure(['Run this again to go on from here']);
      expect(onGitHub(), contains('refs/tags/v1.1.0'));
      expect(publishedApk().existsSync(), isFalse);

      behavior.writeAsStringSync('');
      expectPublished();
      expectNotBuilt();
    });

    test('it goes on if the files were cut off', () {
      // What is left of that is a draft, which nobody else can see.
      fail(
        'gh release create ',
        first:
            'mkdir -p "\$there/files"; echo true > "\$there/is_draft"; '
            'echo half > "\$there/files/Privatium-1.1.0+4.apk";',
      );
      expectFailure(['Run this again to go on from here']);

      fail('gh release upload ');
      expectFailure(['Run this again to go on from here']);
      expect(published('is_draft').readAsStringSync(), 'true\n');

      behavior.writeAsStringSync('');
      expectPublished();
      expectNotBuilt();
      final [upload, edit] = changes();
      expect(
        upload,
        allOf(
          startsWith('gh release upload v1.1.0 ${kept('1.1.0+4').path} '),
          endsWith('/update.json --clobber'),
        ),
      );
      expect(
        edit,
        'gh release edit v1.1.0 --verify-tag --draft=false --latest',
      );
    });

    test('a release without one of the files gets it', () {
      expectPublished();
      publishedApk().deleteSync();
      expectPublished();
      expect(changes(), ['gh release upload v1.1.0 ${kept('1.1.0+4').path}']);

      publishedNote().deleteSync();
      expectPublished();
      expect(changes().single, endsWith('/update.json'));

      // Phones go by the note, so the APK has to be there by then.
      publishedApk().deleteSync();
      publishedNote().deleteSync();
      fail('gh release upload v1.1.0 ${kept('1.1.0+4').path}');
      expectFailure(['Run this again to go on from here']);
      expect(publishedNote().existsSync(), isFalse);
      behavior.writeAsStringSync('');
      expectPublished();
      expect(changes(), hasLength(2));
    });

    test('a release from before there were notes has none', () {
      release();
      File('$repository/lib/updates/github_releases.dart').deleteSync();
      commit('Before phone update notes');
      git(['tag', '--force', 'v1.1.0']);
      git(['push', '--quiet', 'origin', 'main']);
      git(['push', '--quiet', '--force', 'origin', 'refs/tags/v1.1.0']);
      keptNote('1.1.0+4').deleteSync();
      for (final answer in ['yes\n', '']) {
        final text = expectPublished(answer: answer, hasNote: false);
        expect(text, contains('before releases had a note'));
        expect(text, isNot(contains('Check now')));
        expect(calls.readAsStringSync(), isNot(contains('update.json')));
      }
    });

    test('it is only fine if the note is where the app looks', () {
      const latest =
          'https://github.com/made-up/app/releases/latest/download/update.json';
      behavior.writeAsStringSync(
        'case \$call in "curl "*"$latest") exit 1 ;; esac\n',
      );
      expectFailure(["isn't where phones look", latest, 'run this again']);

      // There is nothing to ask for that.
      behavior.writeAsStringSync('');
      expectPublished(answer: '');
      expect(changes(), isEmpty);

      publishedNote().writeAsStringSync('{}');
      expectFailure(["isn't where phones look", 'gh release delete v1.1.0']);
      expect(changes(), isEmpty);
    });

    test('it is only fine if the APK arrives as it was kept', () {
      fail('curl ');
      expectFailure(['is on GitHub, but', "couldn't be downloaded"]);

      // What is there isn't made again, and there is nothing to ask for that.
      behavior.writeAsStringSync('');
      final text = expectPublished(answer: '');
      expect(text, contains('a release 1.1.0 already, so nothing is built'));
      expect(text, isNot(contains('Type yes')));
      expectNotBuilt();
      expect(changes(), isEmpty);

      publishedApk().writeAsStringSync('1.1.0+4 cd34\n');
      expectFailure(["isn't the APK", 'gh release delete v1.1.0']);
      expect(changes(), isEmpty);
    });

    test(
      'a missing note for a release phones can find stops before publishing',
      () {
        release();
        final note = keptNote('1.1.0+4');
        note.deleteSync();

        final (:exitCode, :text) = release(answer: 'yes\n');
        expect(exitCode, 1, reason: text);
        expect(text, contains('note for release 1.1.0 is missing'));
        expect(text, contains(note.path));
        expect(changes(), isEmpty);
        expect(publishedNote().existsSync(), isFalse);
      },
    );

    test('a release waits for the GitHub CLI', () {
      final before = onGitHub();
      fail('gh ');
      expectFailure(['kept and tagged on this Mac', 'gh auth login']);
      expect(onGitHub(), before);
      behavior.writeAsStringSync('');
      expectPublished();
      expectNotBuilt();
    });

    test('there is nothing that was not released from here', () {
      /// Expects it to stop before it asks GitHub for anything.
      void expectNothing(List<String> words) {
        final before = onGitHub();
        final (:exitCode, :text) = release(answer: 'yes\n');
        expect(exitCode, 1, reason: text);
        for (final word in words) {
          expect(text, contains(word));
        }
        expect(onGitHub(), before);
        expect(calls.readAsLinesSync(), isEmpty);
      }

      git(['tag', 'v1.1.0']);
      keptNote('1.1.0+4').writeAsStringSync('{}');
      expectNothing([
        kept('1.1.0+4').path,
        keptNote('1.1.0+4').path,
        'another file',
      ]);

      kept('1.1.0+4').writeAsStringSync('1.1.0+4 ab12\n');
      git(['commit', '--quiet', '--allow-empty', '--message', 'Only here']);
      git(['tag', '--force', 'v1.1.0']);
      git(['reset', '--quiet', '--hard', 'HEAD~1']);
      expectNothing(["a commit that isn't in main"]);

      // The same name for something else.
      git(['push', '--quiet', 'origin', 'HEAD:refs/tags/v1.1.0']);
      expectNothing(['a tag there is on another commit']);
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
