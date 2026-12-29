import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;

import 'journal_sync.dart';
import 'sealed_file.dart';
import 'storage.dart';
import 'sync_files.dart';

/// What this device still has to send when its journal is about to be locked. It
/// is sealed, so it can go out when the key is gone.
///
/// The journal can't note any more that it has arrived. The next sync finds that
/// out by itself.
final class SealedChanges {
  SealedChanges._(this._deviceId, this._files);

  /// As many bytes as this has at most. The rest goes with the next sync.
  static const _most = 8 << 20;

  final String _deviceId;

  /// By their numbers, in order.
  final Map<int, Uint8List> _files;

  /// Null if everything has been sent, or if already the first file is too much.
  static Future<SealedChanges?> of(
    JournalSync journal,
    FileSealer sealer, {
    int most = _most,
  }) async {
    final last = await journal.lastWaiting() ?? 0;
    while (await journal.sealNext(sealer, last: last)) {}
    final (:deviceId, :files) = await journal.uploadFiles(most: most);
    return files.isEmpty ? null : SealedChanges._(deviceId, files);
  }

  /// Throws a [StorageException] if that is as far as it gets.
  Future<void> send(SyncStorage storage) async {
    final folder = SyncFolder(await storage.list());
    // Without this it isn't the folder that this device has synced with.
    if (!folder.devices.containsKey(_deviceId)) return;
    for (final MapEntry(key: seq, value: file) in _files.entries) {
      final there = folder.ops[_deviceId]?[seq];
      if (there == null) {
        await storage.write(SyncFileName.ops(_deviceId, seq), file);
      } else if (there.md5 != '${md5.convert(file)}') {
        // Another copy of this journal goes by the same name. The next sync will
        // sort that out.
        return;
      }
    }
  }
}
