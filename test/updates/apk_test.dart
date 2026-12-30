import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/updates/apk.dart';

import '../support/import_files.dart';
import '../support/updates.dart';

/// The manifests of two real builds, and the first two lines that
/// `aapt2 dump badging` has about each. That is what Android goes by as well.
const _builds = {
  'release':
      "package: name='io.github.cnhynerodiskard.privatium' "
      "versionCode='3' versionName='1.0.1'\n"
      "minSdkVersion:'28'",
  'debug':
      "package: name='io.github.cnhynerodiskard.privatium.debug' "
      "versionCode='3' versionName='1.0.1'\n"
      "minSdkVersion:'28'",
};

Uint8List _manifest(String build) =>
    File('test/updates/${build}_manifest.bin').readAsBytesSync();

const _changelog = '''
# What's new

## 1.1.0

- Not in this one yet.

## 1.0.1

- The journal opens faster.
- A long line that
  goes on.

## 1.0.0

- The first version.
''';

Uint8List _apk({
  Uint8List? manifest,
  String? changelog = _changelog,
  bool packed = true,
}) => zipOf({
  'AndroidManifest.xml': manifest ?? _manifest('release'),
  'assets/flutter_assets/CHANGELOG.md': ?switch (changelog) {
    final text? => utf8.encode(text),
    null => null,
  },
}, packed: packed);

Future<Apk> _read(Uint8List bytes) => Apk.read(FakeFile(bytes));

Matcher _unreadable([Object? message = anything]) => throwsA(
  isA<ImportException>().having((error) => error.message, 'message', message),
);

void main() {
  for (final MapEntry(key: build, value: lines) in _builds.entries) {
    test('a $build build is what aapt2 says it is', () async {
      final apk = await _read(_apk(manifest: _manifest(build)));
      expect(
        "package: name='${apk.appId}' versionCode='${apk.build}' "
        "versionName='${apk.version}'\n"
        "minSdkVersion:'${apk.android}'",
        lines,
      );
    });
  }

  test('it may not say which Android it needs', () async {
    for (final (which, old, other) in [
      ('nothing', [0x0c, 2, 1, 1], [0x7f, 2, 1, 1]),
      ('the name of one that is not finished', [16, 28, 0], [3, 28, 0]),
    ]) {
      final manifest = _manifest('release');
      replaceBytes(manifest, old, other);
      final apk = await _read(_apk(manifest: manifest));
      expect((apk.build, apk.android), (3, null), reason: which);
    }
  });

  test("what's new is what its own changelog says", () async {
    final apk = await _read(_apk());
    expect(
      apk.news,
      '• The journal opens faster.\n• A long line that goes on.',
    );
  });

  test('it may not say what is new', () async {
    for (final changelog in [null, '', '# What is new\n\n## 1.1.0\n\n- This']) {
      final apk = await _read(_apk(changelog: changelog));
      expect((apk.version, apk.news), ('1.0.1', ''));
    }
  });

  test('only the parts that are needed are read', () async {
    final file = FakeFile(
      zipOf({
        'classes.dex': Uint8List(3 << 20),
        'AndroidManifest.xml': _manifest('release'),
        'lib/arm64-v8a/libapp.so': Uint8List(3 << 20),
      }, packed: false),
    );
    expect((await Apk.read(file)).build, 3);
    expect(file.bytesRead, lessThan(200 << 10));
  });

  test('another file is not an app', () async {
    const message = "This file isn't an app for Android.";
    final others = [
      zipOf({'DiaroBackup.xml': utf8.encode('<data version="2"></data>')}),
      // This is how it looks before it is built.
      _apk(manifest: utf8.encode('<?xml version="1.0"?><manifest></manifest>')),
      _apk(manifest: Uint8List(0)),
    ];
    for (final other in others) {
      await expectLater(_read(other), _unreadable(message));
    }
    // Not even an archive.
    await expectLater(
      _read(utf8.encode('title;text\nA day;Something')),
      _unreadable(),
    );
    await expectLater(_read(Uint8List(0)), _unreadable());
  });

  test('a file that is cut off can not be read', () async {
    final apk = _apk();
    for (var end = 0; end < apk.length; end += 97) {
      await expectLater(
        _read(Uint8List.sublistView(apk, 0, end)),
        _unreadable(),
      );
    }
  });

  test('a manifest that is damaged ends in the same way', () async {
    final manifest = _manifest('release');
    Future<void> readAnyway(Uint8List damaged) async {
      try {
        await _read(_apk(manifest: damaged, changelog: null));
      } on ImportException {
        // As it should.
      }
    }

    for (var end = 0; end < manifest.length; end += 41) {
      await readAnyway(Uint8List.sublistView(manifest, 0, end));
    }
    final random = Random(1);
    for (var times = 0; times < 500; times++) {
      final damaged = Uint8List.fromList(manifest);
      for (var bytes = 0; bytes < 3; bytes++) {
        // Where all of it is that gets read.
        damaged[random.nextInt(times.isEven ? 600 : 6000)] = random.nextInt(
          256,
        );
      }
      await readAnyway(damaged);
    }
  });
}
