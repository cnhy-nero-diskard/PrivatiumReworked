import 'dart:async';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:privatium/data/file_bytes.dart';
import 'package:privatium/sync/storage.dart';

/// What the devices of a journal share, in memory. As in Google Drive, there can
/// be several files by the same name, and each has the time that it was added.
final class MemoryFolder {
  final files = <MemoryFile>[];

  /// The names of files that have arrived, but aren't listed yet.
  final hidden = <String>{};

  /// What time it is, everywhere but on a device whose clock is wrong. It moves
  /// on with every file that is written.
  DateTime now = DateTime.utc(2026, 12, 28, 9);

  void pass(Duration time) => now = now.add(time);

  List<String> get names => [for (final file in files) file.name];

  /// The one that counts by that name.
  MemoryFile operator [](String name) =>
      files.firstWhere((file) => file.name == name);

  /// The names of the files with changes, in the order that they were added.
  List<String> get ops => [...names.where((name) => name.startsWith('ops.'))];

  List<String> get snapshots => [
    ...names.where((name) => name.startsWith('snap.')),
  ];

  void remove(String name) => files.removeWhere((file) => file.name == name);

  /// Whether that has ever happened to it.
  bool wasEmptied = false;

  /// Does what removing Privatium from Google Drive does.
  void empty() {
    files.clear();
    wasEmptied = true;
  }
}

final class MemoryFile {
  MemoryFile(this.name, this.bytes, this.addedAt);

  String name;
  Uint8List bytes;
  DateTime addedAt;
}

/// The way of one device to a [MemoryFolder].
final class MemoryStorage implements SyncStorage {
  MemoryStorage(this.folder);

  final MemoryFolder folder;

  /// The files that this device knows about, since it last asked.
  Map<String, MemoryFile> _known = {};

  bool isOffline = false;
  bool isClosed = false;

  /// How long an answer takes. Null is as quick as it gets.
  Future<void> Function()? wait;
  final _closed = Completer<void>();

  /// All that was asked, such as "write keyring.enc".
  final requests = <String>[];

  /// Called before something is done, and may throw instead.
  void Function(String request)? before;

  /// Called when it is done but nobody has been told yet, and may throw.
  void Function(String request)? after;

  /// Called before each part of a [download] or [upload], with where that is in
  /// the file. It may throw instead, or take its time.
  FutureOr<void> Function(String name, int at)? beforePart;

  Future<T> _ask<T>(String request, T Function() answer) async {
    // Never at once, or a test wouldn't notice what happens in the meantime.
    await Future<void>.delayed(Duration.zero);
    if (wait case final wait?) await Future.any([wait(), _closed.future]);
    if (isOffline || isClosed) {
      throw const StorageException(StorageProblem.offline);
    }
    requests.add(request);
    before?.call(request);
    final result = answer();
    after?.call(request);
    return result;
  }

  @override
  Future<List<StoredFile>> list() => _ask('list', () {
    _known = {};
    for (final file in folder.files) {
      if (folder.hidden.contains(file.name)) continue;
      final other = _known[file.name];
      if (other == null || file.addedAt.isBefore(other.addedAt)) {
        _known[file.name] = file;
      }
    }
    return [for (final file in _known.values) _stored(file)];
  });

  static StoredFile _stored(MemoryFile file) => StoredFile(
    name: file.name,
    size: file.bytes.length,
    md5: '${md5.convert(file.bytes)}',
    addedAt: file.addedAt,
  );

  @override
  Future<Uint8List> read(String name) => _ask('read $name', () {
    final file = _known[name];
    if (file == null || !folder.files.contains(file)) {
      throw const StorageException(StorageProblem.missing);
    }
    return Uint8List.fromList(file.bytes);
  });

  @override
  Future<Download> download(String name, {int from = 0}) =>
      _ask('download $name from $from', () {
        final file = _known[name];
        if (file == null || !folder.files.contains(file)) {
          throw const StorageException(StorageProblem.missing);
        }
        final start = from <= file.bytes.length ? from : 0;
        return (from: start, bytes: _asItArrives(file, start));
      });

  static const _part = 1000;

  Stream<List<int>> _asItArrives(MemoryFile file, int start) async* {
    for (var at = start; at < file.bytes.length; at += _part) {
      await _nextPart(file.name, at);
      yield file.bytes.sublist(at, min(at + _part, file.bytes.length));
    }
  }

  Future<void> _nextPart(String name, int at) async {
    await Future<void>.delayed(Duration.zero);
    if (wait case final wait?) await Future.any([wait(), _closed.future]);
    if (beforePart?.call(name, at) case final Future<void> later) {
      await Future.any([later, _closed.future]);
    }
    if (isOffline || isClosed) {
      throw const StorageException(StorageProblem.offline);
    }
  }

  @override
  Future<StoredFile> upload(
    String name,
    FileBytes file, {
    void Function(int sent)? onProgress,
  }) async {
    final bytes = BytesBuilder();
    while (bytes.length < file.length) {
      final at = bytes.length;
      await _nextPart(name, at);
      bytes.add(await file.read(at, min(_part, file.length - at)));
      onProgress?.call(bytes.length);
    }
    // Nothing of it was there until now.
    return _put('upload $name', name, bytes.takeBytes());
  }

  @override
  Future<StoredFile> write(String name, Uint8List bytes) =>
      _put('write $name', name, bytes);

  Future<StoredFile> _put(String request, String name, Uint8List bytes) =>
      _ask(request, () {
        folder.pass(const Duration(seconds: 1));
        final known = _known[name];
        if (known == null || !folder.files.contains(known)) {
          final file = MemoryFile(name, Uint8List.fromList(bytes), folder.now);
          folder.files.add(file);
          return _stored(_known[name] = file);
        }
        // Only these are ever replaced. The rest stays as it was uploaded.
        final mayChange =
            name == 'keyring.enc' ||
            name.startsWith('device.') ||
            name.startsWith('update.');
        if (!mayChange && !listEquals(known.bytes, bytes)) {
          throw StateError('$name may not change.');
        }
        known.bytes = Uint8List.fromList(bytes);
        return _stored(known);
      });

  @override
  Future<void> delete(String name) => _ask('delete $name', () {
    folder.files.remove(_known.remove(name));
  });

  @override
  void close() {
    isClosed = true;
    if (!_closed.isCompleted) _closed.complete();
  }
}
