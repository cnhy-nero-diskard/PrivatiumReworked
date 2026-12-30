import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:privatium/appearance/appearance.dart';
import 'package:privatium/appearance/appearance_settings.dart';

void main() {
  late Directory folder;
  late File file;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('privatium_appearance_');
    file = File('${folder.path}/appearance.json');
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<AppearanceSettings> start() => AppearanceSettings.load(file);

  /// From now on, nothing can be written to [file].
  void refuse() => Directory('${file.path}.new').createSync();
  void allow() => Directory('${file.path}.new').deleteSync();

  const chosen = Appearance(
    theme: ThemeMode.dark,
    font: ReadingFont.sansSerif,
    size: ReadingSize.larger,
  );

  test('before anything is chosen, it is as the device has it', () async {
    final settings = await start();
    expect(settings.value.theme, ThemeMode.system);
    expect(settings.value.font, ReadingFont.serif);
    expect(settings.value.size, ReadingSize.standard);
    expect(settings.value.size.scale, 1);
    // Looking at it writes nothing.
    expect(file.existsSync(), isFalse);
  });

  test('a choice is there again after a restart', () async {
    final settings = await start();
    var changes = 0;
    settings.addListener(() => changes++);
    final writing = settings.change(chosen);
    // At once, and not only when it is written.
    expect(settings.value, chosen);
    expect(changes, 1);
    await writing;
    expect(changes, 1);
    expect((await start()).value, chosen);
  });

  test('the file has the three choices, and nothing else', () async {
    // Whatever else may have come into it.
    file.writeAsStringSync('{"theme":"dark","journal":"By the sea"}');
    final settings = await start();
    await settings.change(settings.value.copyWith(size: ReadingSize.large));
    expect(jsonDecode(file.readAsStringSync()), {
      'theme': 'dark',
      'font': 'serif',
      'size': 'large',
    });
    expect(folder.listSync().map((each) => each.path), [file.path]);
  });

  test('what is missing or wrong is as if it was never chosen', () async {
    for (final (json, expected) in [
      ('{"theme":"dark"}', const Appearance(theme: ThemeMode.dark)),
      (
        '{"theme":"sepia","font":"sansSerif","size":3}',
        const Appearance(font: ReadingFont.sansSerif),
      ),
      (
        '{"theme":null,"font":["serif"],"size":"small"}',
        const Appearance(size: ReadingSize.small),
      ),
      ('{"theme":"dar', const Appearance()),
      ('[]', const Appearance()),
      ('"dark"', const Appearance()),
      ('', const Appearance()),
    ]) {
      file.writeAsStringSync(json);
      expect((await start()).value, expected, reason: json);
    }
    // Not even text.
    file.writeAsBytesSync([0xff, 0xfe, 0x00, 0xc3]);
    expect((await start()).value, const Appearance());
    file.deleteSync();
    Directory(file.path).createSync();
    expect((await start()).value, const Appearance());
  });

  test('if it cannot be written, the last one is back', () async {
    final settings = await start();
    await settings.change(chosen);
    refuse();
    var changes = 0;
    settings.addListener(() => changes++);
    await expectLater(
      settings.change(chosen.copyWith(theme: ThemeMode.light)),
      throwsA(isA<FileSystemException>()),
    );
    expect(settings.value, chosen);
    // To the new one and back.
    expect(changes, 2);
    expect((await start()).value, chosen);

    allow();
    await settings.change(chosen.copyWith(theme: ThemeMode.light));
    expect((await start()).value.theme, ThemeMode.light);
  });

  test('the last of several quick choices counts', () async {
    final settings = await start();
    final all = [
      for (final size in ReadingSize.values)
        settings.change(settings.value.copyWith(size: size)),
      settings.change(settings.value.copyWith(theme: ThemeMode.light)),
    ];
    await Future.wait(all);
    const last = Appearance(theme: ThemeMode.light, size: ReadingSize.largest);
    expect(settings.value, last);
    expect((await start()).value, last);
  });

  test('a failure does not undo a choice that comes after it', () async {
    await IOOverrides.runWithIOOverrides(() async {
      final settings = await start();
      await settings.change(chosen);
      _FailingFile.failures = 1;
      final first = settings.change(chosen.copyWith(theme: ThemeMode.light));
      final failed = expectLater(first, throwsA(isA<FileSystemException>()));
      final second = settings.change(
        settings.value.copyWith(size: ReadingSize.small),
      );
      await failed;
      await second;
      final both = chosen.copyWith(
        theme: ThemeMode.light,
        size: ReadingSize.small,
      );
      expect(settings.value, both);
      expect((await start()).value, both);
    }, _FailingFiles());
  });

  test('nor one that is the same again', () async {
    await IOOverrides.runWithIOOverrides(() async {
      final settings = await start();
      await settings.change(chosen);
      final light = chosen.copyWith(theme: ThemeMode.light);
      _FailingFile.failures = 1;
      final first = settings.change(light);
      final failed = expectLater(first, throwsA(isA<FileSystemException>()));
      final back = settings.change(chosen);
      final again = settings.change(light);
      await failed;
      // Still the last choice, and not the saved one for a moment.
      expect(settings.value, light);
      await Future.wait([back, again]);
      expect(settings.value, light);
      expect((await start()).value, light);
    }, _FailingFiles());
  });
}

/// Files that can't be written for the next [_FailingFile.failures] times.
final class _FailingFiles extends IOOverrides {
  @override
  File createFile(String path) => _FailingFile(super.createFile(path));
}

class _FailingFile extends Fake implements File {
  _FailingFile(this._file);

  static int failures = 0;

  final File _file;

  @override
  String get path => _file.path;

  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      _file.readAsString(encoding: encoding);

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async {
    if (failures > 0) {
      failures--;
      throw FileSystemException('No space left', path);
    }
    return _file.writeAsString(
      contents,
      mode: mode,
      encoding: encoding,
      flush: flush,
    );
  }

  @override
  Future<File> rename(String newPath) => _file.rename(newPath);
}
