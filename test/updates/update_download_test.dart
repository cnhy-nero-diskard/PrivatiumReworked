import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/sync/drive_storage.dart';
import 'package:privatium/sync/sealed_file.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/updates/update_download.dart';
import 'package:privatium/updates/update_note.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/fake_drive.dart';
import '../support/fake_github.dart';
import '../support/memory_storage.dart';
import '../support/sync_device.dart';
import '../support/updates.dart';

const _name = 'update.000000000005.apk';
final _apk = Uint8List.fromList([for (var at = 0; at < 9000; at++) at * 7]);

final _offline = throwsA(
  isA<StorageException>().having(
    (error) => error.problem,
    'problem',
    StorageProblem.offline,
  ),
);
final _damaged = throwsA(isA<UpdateDamaged>());

void main() {
  late FileSealer sealer;
  late MemoryFolder shared;
  late MemoryStorage storage;
  late FolderSource source;
  late Directory cache;
  late UpdateDownload download;
  late UpdateNote note;

  setUpAll(() async => sealer = sealerFor(await VaultCrypto.load()));
  setUp(() async {
    shared = MemoryFolder();
    note = shared.putUpdate(sealer, apk: _apk);
    storage = MemoryStorage(shared);
    source = FolderSource(storage);
    cache = await Directory.systemTemp.createTemp('privatium_cache_');
    addTearDown(() => cache.delete(recursive: true));
    download = UpdateDownload(Directory('${cache.path}/updates'));
  });

  /// The names of what is on the device, without where it is.
  List<String> kept() => [
    for (final file in cache.listSync(recursive: true).whereType<File>())
      file.uri.pathSegments.last,
  ];
  String nameOf(UpdateNote note) =>
      '${note.build}-${note.sha256.substring(0, 12)}.apk';

  /// Loses the connection once [bytes] of it are here.
  Future<void> getUpTo(int bytes) async {
    storage.beforePart = (_, at) => at == bytes
        ? throw const StorageException(StorageProblem.offline)
        : null;
    await expectLater(download.get(note, source), _offline);
    storage
      ..beforePart = null
      ..requests.clear();
  }

  test('it arrives, and is what the note says', () async {
    expect(download.find(note), isNull);
    final arrived = <int>[];
    final file = await download.get(note, source, onProgress: arrived.add);
    expect(file.readAsBytesSync(), _apk);
    expect(kept(), [nameOf(note)]);
    expect(download.find(note)?.path, file.path);
    expect(storage.requests, ['list', 'download $_name from 0']);
    expect(arrived, [for (var at = 0; at <= 9000; at += 1000) at]);

    // It is only downloaded once.
    storage.requests.clear();
    expect((await download.get(note, source)).path, file.path);
    expect(storage.requests, isEmpty);
  });

  test('after a lost connection, only the rest is asked for', () async {
    await getUpTo(4000);
    expect(kept(), ['${nameOf(note)}.part']);
    expect(download.find(note), isNull);

    final arrived = <int>[];
    final file = await download.get(note, source, onProgress: arrived.add);
    expect(storage.requests, ['list', 'download $_name from 4000']);
    expect(arrived.first, 4000);
    expect(file.readAsBytesSync(), _apk);
    expect(kept(), [nameOf(note)]);
  });

  test('or nothing, if only the check was missing', () async {
    await getUpTo(4000);
    File('${cache.path}/updates/${kept().single}')
        .writeAsBytesSync(_apk.sublist(4000), mode: FileMode.append);
    await download.get(note, source);
    expect(storage.requests, isEmpty);
    expect(kept(), [nameOf(note)]);
  });

  test('it can begin anew if there is no other way', () async {
    await getUpTo(4000);
    final drive = FakeDrive(shared);
    // It is asked for the rest, and sends all of it.
    drive.partOf = (file, start, end) => drive.contentOf(file);
    final file = await download.get(
      note,
      FolderSource(
        DriveStorage(FakeAccess(), client: drive, wait: (_) async {}),
      ),
    );
    expect(drive.asksForPart.single['range'], 'bytes=4000-8999');
    expect(file.readAsBytesSync(), _apk);
  });

  test('anything else than what the note says is deleted', () async {
    for (final other in [
      Uint8List.fromList(_apk)..[4321] ^= 1,
      _apk.sublist(0, 8999),
      Uint8List.fromList([..._apk, 0]),
    ]) {
      shared[_name].bytes = other;
      await expectLater(download.get(note, source), _damaged);
      expect(kept(), isEmpty);
    }
    // Such as after a lost connection, with another file in its place.
    shared[_name].bytes = _apk;
    await getUpTo(4000);
    shared[_name].bytes = Uint8List(9000);
    await expectLater(download.get(note, source), _damaged);
    expect(kept(), isEmpty);

    shared[_name].bytes = _apk;
    await download.get(note, source);
    expect(kept(), [nameOf(note)]);
  });

  test('nothing stays if the storage is full', () async {
    await IOOverrides.runZoned(
      () => expectLater(
        download.get(note, source),
        throwsA(isA<FileSystemException>()),
      ),
      createFile: (path) => _FullFile(path, room: 5000),
    );
    expect(storage.requests, hasLength(2));
    expect(kept(), isEmpty);
    await download.get(note, source);
    expect(kept(), [nameOf(note)]);
  });

  test('nor if someone has changed their mind', () async {
    final arrived = <int>[];
    final getting = download.get(
      note,
      source,
      onProgress: (bytes) {
        arrived.add(bytes);
        if (bytes == 4000) storage.close();
      },
    );
    await expectLater(getting, _offline);
    expect(arrived.last, 4000);
    await download.dropAllBut(null);
    expect(kept(), isEmpty);
    // Nor is it a problem that there is nothing.
    await download.dropAllBut(null);
  });

  test('nor of an older version', () async {
    await getUpTo(4000);
    final newer = shared.putUpdate(sealer, version: '1.3.0', build: 6);
    final arrived = <int>[];
    await download.get(newer, source, onProgress: arrived.add);
    expect(arrived.first, 0);
    expect(kept(), [nameOf(newer)]);

    await download.dropAllBut(newer);
    expect(kept(), [nameOf(newer)]);
    await download.dropAllBut(note);
    expect(kept(), isEmpty);
  });

  test('Android can take it away at any time', () async {
    await getUpTo(4000);
    Directory('${cache.path}/updates').deleteSync(recursive: true);
    await download.get(note, source);
    expect(storage.requests, ['list', 'download $_name from 0']);
    Directory('${cache.path}/updates').deleteSync(recursive: true);
    expect(download.find(note), isNull);
  });

  group('from GitHub,', () {
    const name = 'v1.2.0/Privatium-1.2.0+5.apk';
    late FakeGitHub gitHub;

    setUp(() {
      gitHub = FakeGitHub();
      note = gitHub.release(apk: _apk);
    });

    /// Loses the connection once [bytes] of it are here.
    Future<void> getUpTo(int bytes) async {
      gitHub.beforePart = (at) =>
          at == bytes ? throw const SocketException('Lost') : null;
      await expectLater(download.get(note, gitHub.connect()), _offline);
      gitHub.beforePart = null;
      expect(kept(), ['${nameOf(note)}.part']);
    }

    test('only the rest is asked for after a lost connection', () async {
      await getUpTo(4000);
      final arrived = <int>[];
      final file = await download.get(
        note,
        gitHub.connect(),
        onProgress: arrived.add,
      );
      expect(gitHub.asksForApk, [0, 4000]);
      expect(arrived.first, 4000);
      expect(file.readAsBytesSync(), _apk);
      expect(kept(), [nameOf(note)]);
    });

    test('anything else than what the note says is deleted', () async {
      for (final other in [
        Uint8List.fromList(_apk)..[4321] ^= 1,
        _apk.sublist(0, 8999),
        Uint8List.fromList([..._apk, 0]),
      ]) {
        gitHub.files[name] = other;
        await expectLater(download.get(note, gitHub.connect()), _damaged);
        expect(kept(), isEmpty);
      }
      // Such as after a lost connection, with another file in its place.
      for (final other in [Uint8List(9000), _apk.sublist(0, 3000)]) {
        gitHub.files[name] = _apk;
        await getUpTo(4000);
        gitHub.files[name] = other;
        await expectLater(download.get(note, gitHub.connect()), _damaged);
        expect(kept(), isEmpty);
      }
      gitHub.files[name] = _apk;
      await download.get(note, gitHub.connect());
      expect(kept(), [nameOf(note)]);
    });

    test('one that never ends is given up', () async {
      var last = 0;
      gitHub
        ..files[name] = Uint8List.fromList([..._apk, ...Uint8List(90000)])
        ..beforePart = (at) => last = at;
      await expectLater(download.get(note, gitHub.connect()), _damaged);
      expect(last, lessThan(12000));
      expect(kept(), isEmpty);
    });

    test('the rest can come from Google Drive, and the other way', () async {
      await getUpTo(4000);
      shared.putUpdate(sealer, apk: _apk);
      await download.get(note, source);
      expect(storage.requests, ['list', 'download $_name from 4000']);
      expect(kept(), [nameOf(note)]);

      await download.dropAllBut(null);
      storage.beforePart = (_, at) => at == 6000
          ? throw const StorageException(StorageProblem.offline)
          : null;
      await expectLater(download.get(note, source), _offline);
      await download.get(note, gitHub.connect());
      expect(gitHub.asksForApk, [0, 6000]);
      expect(kept(), [nameOf(note)]);
    });
  });
}

/// A file on a storage that has [room] for so many bytes, and then is full.
final class _FullFile implements File {
  _FullFile(this.path, {required this.room});

  @override
  final String path;
  final int room;

  File get _file => Zone.root.run(() => File(path));

  @override
  bool existsSync() => _file.existsSync();

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async =>
      _FullAccess(await _file.open(mode: mode), room);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

final class _FullAccess implements RandomAccessFile {
  _FullAccess(this._file, this._room);

  final RandomAccessFile _file;
  int _room;

  @override
  Future<int> length() => _file.length();

  @override
  Future<RandomAccessFile> writeFrom(
    List<int> buffer, [
    int start = 0,
    int? end,
  ]) {
    _room -= buffer.length;
    if (_room < 0) {
      throw const FileSystemException(
        'writeFrom failed',
        '',
        OSError('No space left on device', 28),
      );
    }
    return _file.writeFrom(buffer, start, end);
  }

  @override
  Future<void> close() => _file.close();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}
