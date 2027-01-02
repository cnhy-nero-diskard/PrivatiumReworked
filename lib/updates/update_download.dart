import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show debugPrint;

import '../sync/storage.dart';
import '../sync/sync_files.dart';
import 'update_note.dart';

/// Where the APK of an update is.
abstract interface class UpdateSource {
  /// Gets the APK of [note], from the byte at [from] on. Throws a
  /// [StorageException] if it can't, and so does what arrives.
  Future<Download> open(UpdateNote note, {int from = 0});

  /// Ends whatever is still going on, which then fails.
  void close();
}

/// The folder that the devices of a journal share, once the Mac has sent an
/// update there.
final class FolderSource implements UpdateSource {
  FolderSource(this._folder);

  final SyncStorage _folder;

  @override
  Future<Download> open(UpdateNote note, {int from = 0}) async {
    await _folder.list();
    return _folder.download(SyncFileName.updateApk(note.build), from: from);
  }

  @override
  void close() => _folder.close();
}

/// Gets the APK of an update onto this device, where it stays until it is
/// installed. There is one at most.
///
/// Its name has the build number and the start of its hash, so that what is here
/// of one is never continued with another. It doesn't say where that came from, as
/// the same file can go on from anywhere. Until all of it is here and was
/// checked, it ends in .part.
final class UpdateDownload {
  UpdateDownload(this._folder);

  /// A folder of its own in the app's cache folder. Android may empty that at any
  /// time, and then the download starts over.
  final Directory _folder;

  /// Done when nobody uses the files. A download that was stopped takes a moment
  /// to end, and the next one can be wanted before that.
  Future<void> _last = Future.value();

  Future<T> _inTurn<T>(Future<T> Function() work) {
    final result = _last.then((_) => work());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  File _apkOf(UpdateNote note) =>
      File('${_folder.path}/${note.build}-${note.sha256.substring(0, 12)}.apk');

  File _partOf(UpdateNote note) => File('${_apkOf(note).path}.part');

  /// The APK of [note], if all of it is here and is what the note says.
  File? find(UpdateNote note) {
    final apk = _apkOf(note);
    return apk.existsSync() ? apk : null;
  }

  /// Gets what is missing of the APK of [note] out of [source], and checks it.
  /// [onProgress] gets how many bytes are here.
  ///
  /// After a [StorageException], such as for a lost connection, it can go on from
  /// where it was. Nothing stays here after an [UpdateDamaged], or after a
  /// [FileSystemException], which can be a full storage.
  Future<File> get(
    UpdateNote note,
    UpdateSource source, {
    void Function(int arrived)? onProgress,
  }) => _inTurn(() async {
    if (find(note) case final apk?) return apk;
    await _dropAllBut(note);
    final part = _partOf(note);
    try {
      await _folder.create(recursive: true);
      await _getRest(part, note, source, onProgress);
      if (await _hashOf(part.path) != note.sha256) throw const UpdateDamaged();
      return await part.rename(_apkOf(note).path);
    } on StorageException {
      rethrow;
    } catch (_) {
      await _dropAllBut(null);
      rethrow;
    }
  });

  static Future<void> _getRest(
    File part,
    UpdateNote note,
    UpdateSource source,
    void Function(int arrived)? onProgress,
  ) async {
    final file = await part.open(mode: FileMode.append);
    try {
      var arrived = await file.length();
      // The app can end when only the check is missing.
      if (arrived != note.size) {
        final (:from, :bytes) = await source.open(note, from: arrived);
        // It may only be there from the start.
        if (from != arrived) {
          await file.truncate(from);
          await file.setPosition(from);
        }
        arrived = from;
        onProgress?.call(arrived);
        await for (final some in bytes) {
          arrived += some.length;
          if (arrived > note.size) throw const UpdateDamaged();
          await file.writeFrom(some);
          onProgress?.call(arrived);
        }
      }
      if (arrived != note.size) throw const UpdateDamaged();
      await file.flush();
    } finally {
      await file.close();
    }
  }

  /// This takes a phone a while, so it is up to another isolate. It has a
  /// function to itself, because that gets a copy of all it can see.
  static Future<String> _hashOf(String path) => Isolate.run(
    () async => '${await sha256.bind(File(path).openRead()).first}',
  );

  /// Deletes what is here of all updates but [note]. If that fails, it is up to
  /// the next time, or to Android.
  Future<void> dropAllBut(UpdateNote? note) => _inTurn(() => _dropAllBut(note));

  Future<void> _dropAllBut(UpdateNote? note) {
    final kept = [
      if (note != null) ...[_apkOf(note).path, _partOf(note).path],
    ];
    return _drop((file) => !kept.contains(file.path));
  }

  /// Deletes what is here of versions up to the one with this [build], as that is
  /// installed.
  Future<void> dropUpTo(int build) => _inTurn(
    () => _drop((file) {
      final name = file.uri.pathSegments.last;
      final its = int.tryParse(name.split('-').first);
      return its == null || its <= build;
    }),
  );

  Future<void> _drop(bool Function(File file) isOld) async {
    try {
      if (!_folder.existsSync()) return;
      for (final file in _folder.listSync().whereType<File>()) {
        if (isOld(file)) await file.delete();
      }
    } on FileSystemException catch (error) {
      debugPrint('${error.runtimeType}');
    }
  }
}

/// What has arrived isn't what the note says.
final class UpdateDamaged implements Exception {
  const UpdateDamaged();

  @override
  String toString() => 'UpdateDamaged';
}
