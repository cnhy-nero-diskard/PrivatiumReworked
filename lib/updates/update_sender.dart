import 'dart:math' show min;

import 'package:crypto/crypto.dart' show Digest, md5, sha256;
import 'package:flutter/foundation.dart' show debugPrint;

import '../data/file_bytes.dart';
import '../data/imported.dart' show ImportException;
import '../sync/sealed_file.dart';
import '../sync/storage.dart';
import '../sync/sync_files.dart';
import 'apk.dart';
import 'update_note.dart';

/// An APK that can be sent, as it was when it was shown to whoever sends it.
final class UpdateFile {
  UpdateFile._(this._bytes, this._md5, this.note);

  /// Reads all of [file]. Throws an [ImportException] if it isn't a release build
  /// of this app.
  static Future<UpdateFile> read(FileBytes file) async {
    final apk = await Apk.read(file);
    if (apk.appId != _appId) {
      throw const ImportException(
        "This isn't the app that has your real journal, so your other devices "
        "couldn't use it. Choose the APK of a release build.",
      );
    }
    final (forDrive, forNote) = (_Result(), _Result());
    final md5s = md5.startChunkedConversion(forDrive);
    final sha256s = sha256.startChunkedConversion(forNote);
    const most = 1 << 20;
    for (var at = 0; at < file.length; at += most) {
      final part = await file.read(at, min(most, file.length - at));
      md5s.add(part);
      sha256s.add(part);
    }
    md5s.close();
    sha256s.close();
    return UpdateFile._(
      file,
      '${forDrive.digest}',
      UpdateNote(
        version: apk.version,
        build: apk.build,
        size: file.length,
        sha256: '${forNote.digest}',
        news: apk.news,
      ),
    );
  }

  /// The debug build is an app of its own, and has another one.
  static const _appId = 'io.github.cnhynerodiskard.privatium';

  final FileBytes _bytes;

  /// Google Drive tells this about each of its files.
  final String _md5;

  /// What the other devices get to know about it.
  final UpdateNote note;

  bool _is(StoredFile? stored) =>
      stored != null && stored.size == note.size && stored.md5 == _md5;
}

/// Sends a version of the app to the other devices of a journal, through the
/// folder that sync uses.
///
/// Everything of that journal is in there too. So no name of a file ever gets in
/// here from outside: there is the note, and an APK goes by its build number.
final class UpdateSender {
  UpdateSender(this._folder, this._sealer);

  final SyncStorage _folder;
  final FileSealer _sealer;

  /// Sends [file], and tells the others about it once all of it is there.
  /// [onProgress] gets how many bytes have arrived.
  ///
  /// Throws an [AlreadySent] if it isn't newer than the last one, an
  /// [UpdateFileChanged], or a [StorageException]. Then nobody has heard of it,
  /// and it can be tried again.
  Future<void> send(
    UpdateFile file, {
    void Function(int sent)? onProgress,
  }) async {
    final note = file.note;
    final sealed = note.seal(_sealer);
    final folder = SyncFolder(await _folder.list());
    if (await _lastIn(folder) case final last? when last.build >= note.build) {
      throw AlreadySent(last);
    }
    // It is there if only the note was missing the last time.
    if (!file._is(folder.updateApks[note.build])) {
      final arrived = await _folder.upload(
        SyncFileName.updateApk(note.build),
        file._bytes,
        onProgress: onProgress,
      );
      if (!file._is(arrived)) throw const UpdateFileChanged();
    }
    onProgress?.call(note.size);
    await _folder.write(SyncFileName.update, sealed);
    await _removeApks(
      folder.updateApks.keys.where((build) => build < note.build),
    );
  }

  /// Removes the APKs with these build numbers, which nobody needs any more. If
  /// that fails, the next update does it.
  ///
  /// Nothing else is ever removed for an update. As this makes the names itself,
  /// it can't be given a file of the journal by mistake.
  Future<void> _removeApks(Iterable<int> builds) async {
    try {
      for (final build in builds) {
        await _folder.delete(SyncFileName.updateApk(build));
      }
    } on StorageException catch (error) {
      debugPrint('$error');
    }
  }

  /// What was sent last. Null if that is nothing, or if the note is damaged. It
  /// takes the same version once more to repair that.
  Future<UpdateNote?> _lastIn(SyncFolder folder) async {
    if (folder.update == null) return null;
    final file = await _folder.read(SyncFileName.update);
    try {
      return UpdateNote.open(_sealer, file);
    } on SealedFileException {
      return null;
    }
  }
}

/// This version was sent before, or a newer one was.
final class AlreadySent implements Exception {
  const AlreadySent(this.last);

  final UpdateNote last;

  @override
  String toString() => 'AlreadySent';
}

/// What has arrived isn't what was shown to whoever sends it, such as after
/// another build.
final class UpdateFileChanged implements Exception {
  const UpdateFileChanged();

  @override
  String toString() => 'UpdateFileChanged';
}

/// Where a hash ends up that was made in parts.
final class _Result implements Sink<Digest> {
  late final Digest digest;

  @override
  void add(Digest digest) => this.digest = digest;

  @override
  void close() {}
}
