import 'dart:convert';
import 'dart:math' show min;

import 'package:crypto/crypto.dart' show Digest, md5, sha256;
import 'package:flutter/foundation.dart' show debugPrint;

import '../data/file_bytes.dart';
import '../data/imported.dart' show ImportException;
import '../sync/sealed_file.dart';
import '../sync/storage.dart';
import '../sync/sync_engine.dart' show OtherJournal;
import '../sync/sync_files.dart';
import '../vault/keyring.dart';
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
        android: apk.android,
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
  /// It has to be newer than the last one. The very same file can go again, if
  /// the one in the folder is gone or damaged.
  ///
  /// Throws an [AlreadySent], an [OtherJournal], an [UpdateFileChanged], or a
  /// [StorageException]. Then nobody has heard of it, and it can be tried again.
  Future<void> send(
    UpdateFile file, {
    void Function(int sent)? onProgress,
  }) async {
    final note = file.note;
    final sealed = note.seal(_sealer);
    final folder = SyncFolder(await _folder.list());
    final last = await _lastIn(folder);
    final isThere = file._is(folder.updateApks[note.build]);
    if (last != null && last.build >= note.build) {
      final isSame = last.sha256 == note.sha256;
      if (isThere || !isSame) throw AlreadySent(last, isSame: isSame);
    }
    // It is there if only the note was missing the last time.
    if (!isThere) {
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
  ///
  /// Throws an [OtherJournal] if the folder isn't the one of this journal. Its
  /// devices could read nothing of what is sent from here.
  Future<UpdateNote?> _lastIn(SyncFolder folder) async {
    final isOurs = await _isOurs(folder);
    if (isOurs == false) throw const OtherJournal();
    if (folder.update == null) return null;
    final file = await _folder.read(SyncFileName.update);
    try {
      return UpdateNote.open(_sealer, file);
    } on SealedFileException catch (error) {
      // Version 1.1.0 could leave one in the folder of another journal, where it
      // is as good as damaged.
      if (error.problem == SealedFileProblem.otherKey && isOurs != true) {
        throw const OtherJournal();
      }
      return null;
    }
  }

  /// Whether the folder has this journal in it, which is up to the keyring there.
  /// Null if that is missing or can't be read, as sync has to see to that.
  Future<bool?> _isOurs(SyncFolder folder) async {
    if (folder.keyring == null) return null;
    final file = await _folder.read(SyncFileName.keyring);
    try {
      return _sealer.isFor(
        Keyring.decode(utf8.decode(file, allowMalformed: true)),
      );
    } on KeyringUnreadable {
      return null;
    }
  }
}

/// This version was sent before, or a newer one was.
final class AlreadySent implements Exception {
  const AlreadySent(this.last, {required this.isSame});

  final UpdateNote last;

  /// Whether it is the very same file, and the one in the folder is as it should
  /// be.
  final bool isSame;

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
