import 'dart:typed_data';

import '../data/file_bytes.dart';

/// The folder that a journal's devices share. It holds files that have a name
/// and nothing else, all of them sealed, or locked with the password.
///
/// This is all that sync knows of the service behind it, so that there can be
/// another one than Google Drive. Every call throws a [StorageException] if it
/// can't be done.
abstract interface class SyncStorage {
  /// All the files. If there are two by the same name, the older one counts.
  Future<List<StoredFile>> list();

  Future<Uint8List> read(String name);

  /// Gets a file that is too large to be in memory, from the byte at [from] on.
  /// So one that was cut off can go on where it was.
  Future<Download> download(String name, {int from = 0});

  /// Adds the file, or replaces what is in it. Afterwards either all of [bytes]
  /// is there or none of it. Returns the same as [list] would for it.
  Future<StoredFile> write(String name, Uint8List bytes);

  /// Does the same as [write] for a file that is too large to be in memory.
  /// [onProgress] gets how many bytes have arrived.
  Future<StoredFile> upload(
    String name,
    FileBytes file, {
    void Function(int sent)? onProgress,
  });

  Future<void> delete(String name);

  /// Ends whatever is still going on, which then fails. Nothing can be done with
  /// this afterwards.
  void close();
}

/// What there is of a file from the byte at [from] on, as it arrives. That is 0
/// if the service only has the whole file to give. If the connection is lost, the
/// stream ends with a [StorageException], and what has arrived until then is
/// right.
typedef Download = ({int from, Stream<List<int>> bytes});

/// A file in a [SyncStorage].
final class StoredFile {
  const StoredFile({
    required this.name,
    required this.size,
    required this.md5,
    required this.addedAt,
  });

  final String name;
  final int size;

  /// The MD5 hash of what is in it, in hex. It is good enough to tell whether an
  /// upload has arrived, but proves nothing about who made it.
  final String md5;

  /// When it was added, by the clock of the service.
  final DateTime addedAt;
}

enum StorageProblem {
  /// There is no connection, or the service doesn't answer.
  offline,

  /// Someone has to sign in again.
  signedOut,

  /// There is no room left.
  full,

  /// There is no file by that name.
  missing,

  /// The service says no, and will keep doing so.
  refused,
}

final class StorageException implements Exception {
  const StorageException(this.problem, [this.reason]);

  final StorageProblem problem;

  /// What the service calls it, for the log and for whoever has to look it up.
  final String? reason;

  @override
  String toString() =>
      'StorageException: ${problem.name}${reason == null ? '' : ' ($reason)'}';
}
