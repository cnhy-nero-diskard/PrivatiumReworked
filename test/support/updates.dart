import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:privatium/sync/sealed_file.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/updates/update_note.dart';

import 'import_files.dart' show zipOf;
import 'memory_storage.dart';

/// An APK of this app, without most of what Android would run. Its manifest is
/// that of a real build of 1.0.1, but says that it is [version].
Uint8List apkOf({
  String version = '1.2.0',
  int build = 5,
  String news = '- Something new.',
  bool isDebug = false,
}) {
  final manifest = File(
    'test/updates/${isDebug ? 'debug' : 'release'}_manifest.bin',
  ).readAsBytesSync();
  List<int> text(String text) => [
    for (final unit in text.codeUnits) ...[unit, 0],
  ];
  // As it is changed where it is, it has to have the same length.
  replaceBytes(manifest, text('1.0.1'), text(version));
  // Its size, its kind, and the number.
  replaceBytes(manifest, [8, 0, 0, 16, 3, 0], [8, 0, 0, 16, build, 0]);
  return zipOf({
    'AndroidManifest.xml': manifest,
    'classes.dex': _code(build),
    'assets/flutter_assets/CHANGELOG.md': utf8.encode(
      "# What's new\n\n## $version\n\n$news\n",
    ),
  }, packed: false);
}

/// Puts [other] in the place of the first [old] in there.
void replaceBytes(Uint8List bytes, List<int> old, List<int> other) {
  if (old.length != other.length) throw ArgumentError('Not the same length');
  var at = 0;
  while (!old.indexed.every((byte) => bytes[at + byte.$1] == byte.$2)) {
    at++;
  }
  bytes.setAll(at, other);
}

/// Something that is different in each build.
Uint8List _code(int build) =>
    Uint8List.fromList([for (var at = 0; at < 9000; at++) at * build % 251]);

extension UpdatesInFolder on MemoryFolder {
  /// Puts a version of the app there, as the Mac does when it sends one, and
  /// returns what its note says. The [apk] can be any file, as only Android looks
  /// into it.
  UpdateNote putUpdate(
    FileSealer sealer, {
    String version = '1.2.0',
    int build = 5,
    String news = '• Something new.',
    int? android,
    Uint8List? apk,
  }) {
    final file = apk ?? _code(build);
    final note = UpdateNote(
      version: version,
      build: build,
      size: file.length,
      sha256: '${sha256.convert(file)}',
      news: news,
      android: android,
    );
    remove(SyncFileName.update);
    files
      ..add(MemoryFile(SyncFileName.updateApk(build), file, now))
      ..add(MemoryFile(SyncFileName.update, note.seal(sealer), now));
    return note;
  }

  void removeUpdates() =>
      files.removeWhere((file) => file.name.startsWith('update.'));
}
