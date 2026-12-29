import 'dart:io';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:privatium/data/file_bytes.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/sync/sync_account.dart';

/// Is signed in as soon as someone asks for it, to a folder on this device.
final class FolderAccount implements SyncAccount {
  const FolderAccount(this._folder);

  final Directory _folder;

  @override
  bool get isAvailable => true;

  @override
  Future<String?> signIn() async {
    await _folder.create(recursive: true);
    return _folder.path;
  }

  @override
  void cancel() {}

  /// About as slow as a phone that isn't at home, so that there is time to do
  /// something in the middle of an update.
  @override
  SyncStorage open(String signIn) => FolderStorage(
    Directory(signIn),
    pause: const Duration(milliseconds: 100),
  );
}

/// Keeps the files that devices share in a folder on this one, in place of
/// Google Drive.
///
/// Over there, two files can have the same name, and each has the time that it
/// was added. So a file is called by both here, and the folder can be copied to
/// another device without losing that. While there is something called `offline`
/// in it, nothing gets through.
final class FolderStorage implements SyncStorage {
  FolderStorage(this._folder, {this._pause = Duration.zero});

  final Directory _folder;

  /// How long each part of a large file takes.
  final Duration _pause;

  static const _part = 256 << 10;

  /// The files that this device knows about, since it last asked.
  Map<String, _Entry> _known = {};
  bool _isClosed = false;

  Future<T> _ask<T>(Future<T> Function() answer) async {
    _check();
    try {
      return await answer();
    } on FileSystemException catch (error) {
      // What both Linux and macOS call a full disk.
      if (error.osError?.errorCode != 28) rethrow;
      throw const StorageException(StorageProblem.full);
    }
  }

  void _check() {
    if (_isClosed || File('${_folder.path}/offline').existsSync()) {
      throw const StorageException(StorageProblem.offline);
    }
  }

  @override
  Future<List<StoredFile>> list() => _ask(() async {
    final files = _folder.listSync().whereType<File>();
    final entries = [for (final file in files) ?_Entry.of(file)]
      ..sort((a, b) => a.addedAt.compareTo(b.addedAt));
    _known = {};
    for (final entry in entries) {
      _known.putIfAbsent(entry.name, () => entry);
    }
    return [for (final entry in _known.values) await entry.stored];
  });

  File _find(String name) {
    final file = _known[name]?.file;
    if (file == null || !file.existsSync()) {
      throw const StorageException(StorageProblem.missing);
    }
    return file;
  }

  @override
  Future<Uint8List> read(String name) => _ask(() => _find(name).readAsBytes());

  @override
  Future<Download> download(String name, {int from = 0}) => _ask(() async {
    final file = _find(name);
    final length = await file.length();
    final start = from <= length ? from : 0;
    return (from: start, bytes: _asItArrives(file, start, length));
  });

  Stream<List<int>> _asItArrives(File file, int start, int length) async* {
    final open = await file.open();
    try {
      await open.setPosition(start);
      for (var at = start; at < length; at += _part) {
        await _nextPart();
        yield await open.read(min(_part, length - at));
      }
    } finally {
      await open.close();
    }
  }

  Future<void> _nextPart() async {
    await Future<void>.delayed(_pause);
    _check();
  }

  @override
  Future<StoredFile> write(String name, Uint8List bytes) =>
      _put(name, (to) => to.writeFrom(bytes));

  @override
  Future<StoredFile> upload(
    String name,
    FileBytes file, {
    void Function(int sent)? onProgress,
  }) => _put(name, (to) async {
    for (var at = 0; at < file.length; at += _part) {
      await _nextPart();
      final count = min(_part, file.length - at);
      await to.writeFrom(await file.read(at, count));
      onProgress?.call(at + count);
    }
  });

  Future<StoredFile> _put(
    String name,
    Future<void> Function(RandomAccessFile to) fill,
  ) => _ask(() async {
    var entry = _known[name];
    if (entry == null || !entry.file.existsSync()) {
      entry = _Entry.now(_folder, name);
    }
    // Nobody sees this one until all of it is there.
    final half = File('${_folder.path}/half of $name');
    try {
      final to = await half.open(mode: FileMode.write);
      try {
        await fill(to);
      } finally {
        await to.close();
      }
      _check();
      await half.rename(entry.file.path);
    } catch (_) {
      if (half.existsSync()) await half.delete();
      rethrow;
    }
    _known[name] = entry;
    return entry.stored;
  });

  @override
  Future<void> delete(String name) => _ask(() async {
    final file = _known.remove(name)?.file;
    if (file != null && file.existsSync()) await file.delete();
  });

  @override
  void close() => _isClosed = true;
}

/// A file in the folder, such as `1798581600000000 keyring.enc`. The number is
/// when it was added, in microseconds.
final class _Entry {
  _Entry(this.file, this.name, this.addedAt);

  factory _Entry.now(Directory folder, String name) {
    final now = DateTime.timestamp();
    final time = '${now.microsecondsSinceEpoch}'.padLeft(16, '0');
    return _Entry(File('${folder.path}/$time $name'), name, now);
  }

  /// Null if [file] is anything else.
  static _Entry? of(File file) {
    final match = RegExp(r'/(\d{16}) ([^/]+)$').firstMatch(file.path);
    if (match == null) return null;
    final time = int.parse(match[1]!);
    return _Entry(
      file,
      match[2]!,
      DateTime.fromMicrosecondsSinceEpoch(time, isUtc: true),
    );
  }

  final File file;
  final String name;
  final DateTime addedAt;

  Future<StoredFile> get stored async => StoredFile(
    name: name,
    size: await file.length(),
    md5: '${await md5.bind(file.openRead()).first}',
    addedAt: addedAt,
  );
}
