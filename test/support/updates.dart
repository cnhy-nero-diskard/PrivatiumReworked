import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:privatium/sync/sealed_file.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/updates/update_note.dart';

import 'memory_storage.dart';

extension UpdatesInFolder on MemoryFolder {
  /// Puts a version of the app there, as the Mac does when it sends one, and
  /// returns what its note says. The [apk] can be any file, as only Android looks
  /// into it.
  UpdateNote putUpdate(
    FileSealer sealer, {
    String version = '1.2.0',
    int build = 5,
    String news = '• Something new.',
    Uint8List? apk,
  }) {
    final file =
        apk ??
        Uint8List.fromList([
          for (var at = 0; at < 9000; at++) at * build % 251,
        ]);
    final note = UpdateNote(
      version: version,
      build: build,
      size: file.length,
      sha256: '${sha256.convert(file)}',
      news: news,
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
