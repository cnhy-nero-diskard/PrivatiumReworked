import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:privatium/sync/drive_storage.dart';
import 'package:privatium/sync/google_client.dart';
import 'package:privatium/sync/storage.dart';

import '../../tool/rehearsal/folder_storage.dart';
import '../support/fake_drive.dart';
import '../support/import_files.dart' show FakeFile;
import '../support/memory_storage.dart';

Uint8List _bytes(int length, [int seed = 0]) =>
    Uint8List.fromList([for (var i = 0; i < length; i++) (i * 7 + seed) & 255]);

Matcher _problem(StorageProblem problem, [Object? reason = anything]) =>
    throwsA(
      isA<StorageException>()
          .having((error) => error.problem, 'problem', problem)
          .having((error) => error.reason, 'reason', reason),
    );

void main() {
  late MemoryFolder folder;
  late FakeDrive drive;
  late FakeAccess access;
  late DriveServer server;

  /// How long it has waited before it tried something again.
  late List<Duration> waits;

  setUp(() async {
    folder = MemoryFolder();
    drive = FakeDrive(folder);
    access = FakeAccess();
    waits = [];
    server = await DriveServer.start(drive);
    addTearDown(server.stop);
  });

  DriveStorage newDrive() => DriveStorage(
    access,
    client: GoogleClient(drive),
    wait: (time) async => waits.add(time),
  );

  DriveStorage newDriveOverHttp() => DriveStorage(
    access,
    client: server.newClient(),
    wait: (time) async => waits.add(time),
  );

  late Directory onDisk;
  setUp(() {
    onDisk = Directory.systemTemp.createTempSync('privatium_folder_');
    addTearDown(() => onDisk.deleteSync(recursive: true));
  });

  MemoryFolder inMemory() => folder;

  /// All that is in the folder on disk, as if it were the one in memory.
  MemoryFolder fromDisk() {
    final all = MemoryFolder();
    final files = [...onDisk.listSync().whereType<File>()]
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      all.files.add(
        MemoryFile(
          name.replaceFirst(RegExp(r'^\d{16} '), ''),
          file.readAsBytesSync(),
          all.now,
        ),
      );
    }
    return all;
  }

  // The tests of everything else use the one in memory, and an update is
  // rehearsed with the one on disk. So both have to do the same.
  for (final (name, newStorage, look)
      in <(String, SyncStorage Function(), MemoryFolder Function())>[
        ('Google Drive', newDrive, inMemory),
        ('Google Drive over HTTP', newDriveOverHttp, inMemory),
        ('in memory', () => MemoryStorage(folder), inMemory),
        ('on disk', () => FolderStorage(onDisk), fromDisk),
      ]) {
    group('$name,', () {
      late SyncStorage storage;
      setUp(() => storage = newStorage());

      Future<List<String>> listed() async => [
        for (final file in await storage.list())
          '${file.name} ${file.size} ${file.md5} ${file.addedAt}',
      ];

      test('a file is there as it was written', () async {
        expect(await storage.list(), isEmpty);
        for (final length in [0, 1, 4096, 300 << 10]) {
          final name = 'file $length';
          final written = await storage.write(name, _bytes(length));
          expect(await storage.read(name), _bytes(length));
          expect(written.name, name);
          expect(written.size, length);
          expect(await listed(), contains(startsWith('$name $length ')));
          expect(
            await listed(),
            contains('$name $length ${written.md5} ${written.addedAt}'),
          );
        }
        // For another device too.
        final other = newStorage();
        expect(await other.list(), hasLength(4));
        expect(await other.read('file 4096'), _bytes(4096));
      });

      test('writing it again replaces it, and leaves its time', () async {
        final first = await storage.write('keyring.enc', _bytes(10));
        final second = await storage.write('keyring.enc', _bytes(20, 1));
        expect(second.addedAt, first.addedAt);
        expect(second.md5, isNot(first.md5));
        expect(look().names, ['keyring.enc']);

        final other = newStorage();
        await other.list();
        await other.write('keyring.enc', _bytes(30, 2));
        expect(look().names, ['keyring.enc']);
        expect(await storage.read('keyring.enc'), _bytes(30, 2));
      });

      test('of two by the same name, the older one counts', () async {
        final other = newStorage();
        await storage.list();
        await other.list();
        final first = await storage.write('keyring.enc', _bytes(1));
        // It hasn't seen that there is one.
        await other.write('keyring.enc', _bytes(2));
        expect(look().names, ['keyring.enc', 'keyring.enc']);
        for (final each in [storage, other]) {
          final file = (await each.list()).single;
          expect((file.size, file.addedAt), (1, first.addedAt));
          expect(await each.read('keyring.enc'), _bytes(1));
        }
        await other.write('keyring.enc', _bytes(3));
        expect(await storage.read('keyring.enc'), _bytes(3));
        expect(look().names, hasLength(2));
      });

      test('a file can be deleted, and then it is missing', () async {
        await storage.write('a', _bytes(1));
        await storage.write('b', _bytes(1));
        final other = newStorage();
        await other.list();
        await storage.delete('a');
        expect(look().names, ['b']);
        // Another device, which still thinks that it is there.
        await expectLater(other.read('a'), _problem(StorageProblem.missing));
        await other.delete('a');
        await expectLater(storage.read('a'), _problem(StorageProblem.missing));
        await storage.delete('a');
        await expectLater(
          storage.read('never there'),
          _problem(StorageProblem.missing),
        );
      });

      test('a file that someone has deleted is written anew', () async {
        final other = newStorage();
        await storage.write('keyring.enc', _bytes(1));
        await other.list();
        await storage.delete('keyring.enc');
        await other.write('keyring.enc', _bytes(2));
        await storage.list();
        expect(await storage.read('keyring.enc'), _bytes(2));
      });

      group('a large file', () {
        final file = _bytes((1 << 20) + 5);

        setUp(() async {
          await storage.write('update.apk', file);
          await storage.write('empty', _bytes(0));
          await storage.list();
        });

        Future<Uint8List> all(Stream<List<int>> bytes) async {
          final builder = BytesBuilder();
          await bytes.forEach(builder.add);
          return builder.takeBytes();
        }

        test('arrives whole', () async {
          final (:from, :bytes) = await storage.download('update.apk');
          expect(from, 0);
          expect(await all(bytes), file);
        });

        test('can go on from anywhere in it', () async {
          for (final start in [1, 4096, file.length - 1]) {
            final (:from, :bytes) = await storage.download(
              'update.apk',
              from: start,
            );
            expect(from, start);
            expect(await all(bytes), file.sublist(start));
          }
        });

        test('has nothing left at its end', () async {
          for (final (name, start) in [
            ('update.apk', file.length),
            ('empty', 0),
          ]) {
            final (:from, :bytes) = await storage.download(name, from: start);
            expect(from, start);
            expect(await all(bytes), isEmpty);
          }
        });

        test('is another one if it is shorter than that', () async {
          final (:from, :bytes) = await storage.download(
            'update.apk',
            from: file.length + 1,
          );
          expect(from, 0);
          expect(await all(bytes), file);
        });

        test('may be missing', () async {
          final other = newStorage();
          await other.list();
          await other.delete('update.apk');
          for (final name in ['update.apk', 'never there']) {
            await expectLater(
              storage.download(name),
              _problem(StorageProblem.missing),
            );
          }
        });

        test('goes no further once it is closed', () async {
          drive.stallsAfter = 300000;
          final (from: _, :bytes) = await storage.download('update.apk');
          var arrived = 0;
          await expectLater(
            bytes.forEach((part) {
              arrived += part.length;
              storage.close();
            }),
            _problem(StorageProblem.offline),
          );
          expect(arrived, inInclusiveRange(1, 300000));
        });

        test('ends at once for someone who has changed their mind', () async {
          drive.stallsAfter = 300000;
          final (from: _, :bytes) = await storage.download('update.apk');
          final first = Completer<void>();
          final download = bytes.listen((_) {
            if (!first.isCompleted) first.complete();
          });
          await first.future;
          await download.cancel();
          // And that is all: everything else goes on.
          drive.stallsAfter = null;
          expect(await storage.read('update.apk'), file);
        });
      });

      group('a file that goes up in parts', () {
        final file = _bytes((9 << 20) + 5);

        test('ends up like any other', () async {
          for (final length in [0, 1, 300 << 10, file.length]) {
            final bytes = _bytes(length);
            final sent = <int>[];
            final uploaded = await storage.upload(
              'uploaded $length',
              FakeFile(bytes),
              onProgress: sent.add,
            );
            final written = await storage.write('written $length', bytes);
            expect((uploaded.size, uploaded.md5), (length, written.md5));
            expect(uploaded.name, 'uploaded $length');
            expect(await storage.read('uploaded $length'), bytes);
            expect(sent.isEmpty ? length : sent.last, length);
            expect(sent, [...sent]..sort());
            if (length == file.length) expect(sent.length, greaterThan(2));
          }
          expect(await listed(), hasLength(8));
        });

        test('takes the place of the one by its name', () async {
          final first = await storage.upload(
            'keyring.enc',
            FakeFile(_bytes(700 << 10)),
          );
          final second = await storage.upload(
            'keyring.enc',
            FakeFile(_bytes(600 << 10, 1)),
          );
          expect(second.addedAt, first.addedAt);
          expect(look().names, ['keyring.enc']);
          expect(await storage.read('keyring.enc'), _bytes(600 << 10, 1));
        });

        test('is not there if it was cut off', () async {
          // As if the connection was lost, or someone has changed their mind.
          final upload = storage.upload(
            'uploaded',
            FakeFile(file),
            onProgress: (sent) {
              if (sent > file.length ~/ 3) storage.close();
            },
          );
          await expectLater(upload, _problem(StorageProblem.offline));
          expect(look().names, isEmpty);
        });

        test('fails if the file can not be read', () async {
          const failure = FileSystemException('It was deleted');
          await expectLater(
            storage.upload('uploaded', _LostFile(file, failure)),
            throwsA(failure),
          );
          expect(look().names, isEmpty);
          expect(waits, isEmpty);
          // It isn't in the way of anything else.
          await storage.write('a', _bytes(1));
        });
      });

      test('nothing works once it is closed', () async {
        await storage.write('a', _bytes(1));
        storage.close();
        for (final use in [
          storage.list,
          () => storage.read('a'),
          () => storage.download('a'),
          () => storage.write('a', _bytes(2)),
          () => storage.upload('a', FakeFile(_bytes(2))),
          () => storage.delete('a'),
        ]) {
          await expectLater(use(), _problem(StorageProblem.offline));
        }
        expect(look().names, ['a']);
        expect(look()['a'].bytes, _bytes(1));
        expect(waits, isEmpty);
      });
    });
  }

  test('a folder on disk can be carried to another device', () async {
    await FolderStorage(onDisk).write('keyring.enc', _bytes(1));
    // It hasn't seen that there is one.
    await FolderStorage(onDisk).write('keyring.enc', _bytes(2));
    await FolderStorage(onDisk).write('update.enc', _bytes(3));
    // Someone can look into it on a Mac.
    File('${onDisk.path}/.DS_Store').createSync();
    final elsewhere = Directory('${onDisk.path}/elsewhere')..createSync();
    for (final file in onDisk.listSync().whereType<File>()) {
      file.copySync('${elsewhere.path}/${file.uri.pathSegments.last}');
    }

    List<Object> all(List<StoredFile> files) => [
      for (final file in files) (file.name, file.size, file.md5, file.addedAt),
    ];
    final there = all(await FolderStorage(elsewhere).list());
    expect(there, hasLength(2));
    expect(there, all(await FolderStorage(onDisk).list()));
  });

  test('a folder on disk can be cut off, also in the middle', () async {
    final storage = FolderStorage(onDisk);
    final file = _bytes((1 << 20) + 5);
    await storage.write('update.apk', file);
    final offline = File('${onDisk.path}/offline');
    final (from: _, :bytes) = await storage.download('update.apk');
    var arrived = 0;
    await expectLater(
      bytes.forEach((part) {
        arrived += part.length;
        offline.createSync();
      }),
      _problem(StorageProblem.offline),
    );
    await expectLater(storage.list(), _problem(StorageProblem.offline));

    offline.deleteSync();
    final rest = await storage.download('update.apk', from: arrived);
    final builder = BytesBuilder();
    await rest.bytes.forEach(builder.add);
    expect(builder.takeBytes(), file.sublist(arrived));
  });

  test('only the hidden folder is ever used', () async {
    final storage = newDrive();
    await storage.list();
    // The stand-in fails if a file would be anywhere else.
    await storage.write('small', _bytes(1));
    await storage.write('large', _bytes(600 << 10));
    expect(drive.urls.first.queryParameters['spaces'], 'appDataFolder');
    expect(DriveStorage.scope, endsWith('/auth/drive.appdata'));
  });

  test('all files are found if there are more than fit in a page', () async {
    final storage = newDrive();
    for (var i = 0; i < 25; i++) {
      await storage.write('file $i', _bytes(1));
    }
    drive
      ..pageSize = 10
      ..requests.clear();
    expect(await storage.list(), hasLength(25));
    expect(drive.requests, hasLength(3));
  });

  test('a large file goes up in parts', () async {
    final storage = newDriveOverHttp();
    final snapshot = _bytes((9 << 20) + 5);
    final written = await storage.write('snapshot', snapshot);
    expect(written.size, snapshot.length);
    expect(await storage.read('snapshot'), snapshot);
    expect(drive.ranges, [
      '0-4194303/9437189',
      '4194304-8388607/9437189',
      '8388608-9437188/9437189',
    ]);
    drive.ranges.clear();
    // One that is exactly as long as its parts.
    await storage.write('snapshot', _bytes(8 << 20));
    expect(await storage.read('snapshot'), _bytes(8 << 20));
    expect(drive.ranges, hasLength(2));
    expect(folder.names, ['snapshot']);
  });

  test('a file from the disk goes up in the same parts', () async {
    final storage = newDriveOverHttp();
    final sent = <int>[];
    await storage.upload(
      'update.apk',
      FakeFile(_bytes((9 << 20) + 5)),
      onProgress: sent.add,
    );
    expect(drive.ranges, [
      '0-4194303/9437189',
      '4194304-8388607/9437189',
      '8388608-9437188/9437189',
    ]);
    expect(sent, [4194304, 8388608, 9437189, 9437189]);
    expect(await storage.read('update.apk'), _bytes((9 << 20) + 5));
  });

  test('and once more if the connection was lost', () async {
    final sent = <int>[];
    var times = 0;
    drive.before = (_) => ++times == 3
        ? throw const SocketException('Connection reset by peer')
        : null;
    await newDrive().upload(
      'update.apk',
      FakeFile(_bytes((5 << 20) + 5)),
      onProgress: sent.add,
    );
    expect(sent, [4194304, 4194304, 5242885, 5242885]);
    expect(waits, const [Duration(seconds: 1)]);
    expect(folder.names, ['update.apk']);
  });

  group('a download', () {
    final file = _bytes((1 << 20) + 5);
    late DriveStorage storage;

    setUp(() async {
      storage = newDriveOverHttp();
      await storage.write('update.apk', file);
      drive.requests.clear();
    });

    test('asks for what is missing, and for nothing compressed', () async {
      for (final start in [0, 500000]) {
        final (from: _, :bytes) = await storage.download(
          'update.apk',
          from: start,
        );
        await bytes.drain<void>();
        final headers = drive.asksForPart.last;
        expect(headers['range'], 'bytes=$start-${file.length - 1}');
        expect(headers['accept-encoding'], 'identity');
      }
      expect(drive.asksForPart, hasLength(2));
      expect(drive.requests, hasLength(2));
      expect(waits, isEmpty);
    });

    test('goes on after the connection was lost', () async {
      drive.losesAfter = 300000;
      final (from: _, bytes: first) = await storage.download('update.apk');
      final arrived = BytesBuilder();
      await expectLater(
        first.forEach(arrived.add),
        _problem(StorageProblem.offline),
      );
      // How much of it gets out before that is up to the system.
      expect(arrived.length, inInclusiveRange(1, 300000));
      expect(arrived.toBytes(), file.sublist(0, arrived.length));

      drive.losesAfter = null;
      final (:from, bytes: second) = await storage.download(
        'update.apk',
        from: arrived.length,
      );
      expect(from, arrived.length);
      await second.forEach(arrived.add);
      expect(arrived.takeBytes(), file);
    });

    test('begins anew if the answer is not what it asked for', () async {
      for (final wrong
          in <http.StreamedResponse Function(MemoryFile, int, int)>[
            // It may always send all of it.
            (file, start, end) => drive.contentOf(file),
            (file, start, end) => drive.contentOf(file, start + 1, end),
            (file, start, end) => drive.contentOf(file, start, end - 1),
          ]) {
        drive
          ..partOf = wrong
          ..requests.clear();
        final (:from, :bytes) = await storage.download(
          'update.apk',
          from: 1000,
        );
        expect(from, 0);
        expect((await bytes.toList()).expand((part) => part), file);
        expect(drive.requests, hasLength(2), reason: 'once is enough');
      }
      expect(waits, isEmpty);
    });

    test('gets a new token, and tries again what may pass', () async {
      drive.tokens = {'token 2'};
      final (from: _, :bytes) = await storage.download('update.apk');
      expect((await bytes.toList()).expand((part) => part), file);

      var times = 0;
      drive.before = (_) =>
          ++times == 1 ? FakeDrive.error(503, 'backendError') : null;
      final (:from, bytes: rest) = await storage.download(
        'update.apk',
        from: 7,
      );
      expect(from, 7);
      expect((await rest.toList()).expand((part) => part), file.sublist(7));
      expect(waits, const [Duration(seconds: 1)]);

      drive.before = (_) => FakeDrive.error(403, 'accessNotConfigured');
      await expectLater(
        storage.download('update.apk'),
        _problem(StorageProblem.refused, '403 accessNotConfigured'),
      );
    });
  });

  group('a token', () {
    test('that has expired is replaced', () async {
      final storage = newDrive();
      await storage.write('a', _bytes(1));
      drive.tokens = {'token 2'};
      expect(await storage.read('a'), _bytes(1));
      expect(access.refused, ['token 1']);
      drive.tokens = {'token 3'};
      await storage.write('large', _bytes(600 << 10));
      expect(folder.names, ['a', 'large']);
      expect(waits, isEmpty);
    });

    test('that is always refused means that someone has to sign in', () async {
      drive.tokens = {};
      await expectLater(newDrive().list(), _problem(StorageProblem.signedOut));
      expect(drive.requests, hasLength(2));
    });

    test('may not be there at all', () async {
      access.problem = StorageProblem.signedOut;
      await expectLater(newDrive().list(), _problem(StorageProblem.signedOut));
      expect(drive.requests, isEmpty);
    });
  });

  group('when something goes wrong,', () {
    test('it tries again what may work the next time', () async {
      final storage = newDrive();
      for (final failure in <FutureOr<http.StreamedResponse?> Function()>[
        () => FakeDrive.error(500, 'backendError'),
        () => FakeDrive.error(503, 'backendError'),
        () => FakeDrive.error(429, 'rateLimitExceeded'),
        () => FakeDrive.error(403, 'userRateLimitExceeded'),
        () => FakeDrive.answer(502),
        () => throw const SocketException('Connection reset by peer'),
        () => throw http.ClientException('Connection closed'),
        () => throw const HandshakeException(),
        () => throw TimeoutException('No answer'),
        // Such as the page of a hotel where someone has to sign in first.
        () => http.StreamedResponse(
          Stream.value('<html>'.codeUnits),
          200,
          headers: {'content-type': 'text/html'},
        ),
        () => http.StreamedResponse(
          Stream.value('{"files": ['.codeUnits),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ]) {
        var times = 0;
        drive.before = (_) => ++times <= 2 ? failure() : null;
        waits.clear();
        expect(await storage.list(), isEmpty);
        expect(waits, const [Duration(seconds: 1), Duration(seconds: 4)]);

        drive.before = (_) => failure();
        drive.requests.clear();
        await expectLater(storage.list(), _problem(StorageProblem.offline));
        expect(drive.requests, hasLength(3));
      }
    });

    test('it says so at once if that would not help', () async {
      final storage = newDrive();
      for (final (status, reason, problem) in [
        (403, 'storageQuotaExceeded', StorageProblem.full),
        (403, 'insufficientPermissions', StorageProblem.signedOut),
        (403, 'accessNotConfigured', StorageProblem.refused),
        (403, 'dailyLimitExceeded', StorageProblem.refused),
        (400, 'badRequest', StorageProblem.refused),
        (404, 'notFound', StorageProblem.missing),
      ]) {
        drive.before = (_) => FakeDrive.error(status, reason);
        for (final use in [
          storage.list,
          () => storage.write('small', _bytes(1)),
          () => storage.write('large', _bytes(600 << 10)),
        ]) {
          drive.requests.clear();
          await expectLater(use(), _problem(problem, '$status $reason'));
          expect(drive.requests, hasLength(1));
        }
      }
      expect(waits, isEmpty);
    });

    test('a file is whole, whenever the connection was lost', () async {
      final storage = newDrive();
      final file = _bytes((4 << 20) + 5);
      for (var lost = 1; lost <= 3; lost++) {
        var times = 0;
        drive.before = (_) => ++times == lost
            ? throw const SocketException('Connection reset by peer')
            : null;
        await storage.write('file $lost', file);
        await storage.list();
        expect(await storage.read('file $lost'), file);
      }
      expect(folder.names, ['file 1', 'file 2', 'file 3']);
    });

    test('a file whose arrival nobody heard of may be there twice', () async {
      final storage = newDrive();
      var times = 0;
      drive.after = (_) => ++times == 1
          ? throw const SocketException('Connection reset by peer')
          : null;
      await storage.write('a', _bytes(1));
      expect(folder.names, ['a', 'a']);
      expect((await storage.list()).single.size, 1);
    });

    test('closing it ends the waiting too', () async {
      final waiting = Completer<void>();
      final storage = DriveStorage(
        access,
        client: GoogleClient(drive),
        wait: (_) => waiting.future,
      );
      drive.before = (_) => FakeDrive.error(500, 'backendError');
      final listing = expectLater(
        storage.list(),
        _problem(StorageProblem.offline),
      );
      await pumpEventQueue();
      expect(drive.requests, hasLength(1));
      storage.close();
      waiting.complete();
      await listing;
      expect(drive.requests, hasLength(1));
    });
  });

  group('the way to the internet', () {
    http.Request get(String url) => http.Request('GET', Uri.parse(url));

    test('leads to Google only', () async {
      final sent = <Uri>[];
      final client = GoogleClient(
        _Client((request) async {
          sent.add(request.url);
          return FakeDrive.answer(200);
        }),
      );
      for (final url in [
        'http://www.googleapis.com/drive/v3/files',
        'https://www.googleapis.com:8443/drive/v3/files',
        'https://www.googleapis.com.example.com/',
        'https://googleapis.com/',
        'https://firebaselogging.googleapis.com/',
        'https://example.com/',
        'https://127.0.0.1/',
      ]) {
        await expectLater(client.send(get(url)), throwsArgumentError);
      }
      expect(sent, isEmpty);
      await client.send(get('https://www.googleapis.com/drive/v3/files'));
      await client.send(get('https://oauth2.googleapis.com/token'));
      expect(sent, hasLength(2));
    });

    test('is not left for where an answer points to', () async {
      for (final status in [301, 302, 303, 307]) {
        late http.BaseRequest sent;
        final client = GoogleClient(
          _Client((request) async {
            sent = request;
            return FakeDrive.answer(status, null, {
              'location': 'https://example.com',
            });
          }),
        );
        await expectLater(
          client.send(get('https://www.googleapis.com/')),
          throwsA(isA<http.ClientException>()),
        );
        expect(sent.followRedirects, isFalse);
      }
    });

    test('says no more about the app than its name', () async {
      late Map<String, String> headers;
      final storage = DriveStorage(
        access,
        client: GoogleClient(
          _Client((request) async {
            headers = request.headers;
            return FakeDrive.answer(200, {'files': <Object?>[]});
          }),
        ),
      );
      await storage.list();
      expect(headers, {
        'user-agent': 'Privatium (gzip)',
        'authorization': 'Bearer token 1',
        'content-type': 'application/json; charset=utf-8',
        'content-length': '0',
      });
    });

    testWidgets('is given up when nothing comes back', (tester) async {
      Object? error;
      Future<void> expectGivenUp(
        http.BaseRequest request, {
        required Duration after,
        Future<http.StreamedResponse>? answer,
      }) async {
        error = null;
        final client = GoogleClient(
          _Client((_) => answer ?? Completer<http.StreamedResponse>().future),
        );
        unawaited(
          client
              .send(request)
              .then((response) => response.stream.drain<void>())
              .catchError((Object failure) {
                error = failure;
              }),
        );
        await tester.pump(after - const Duration(seconds: 1));
        expect(error, isNull);
        await tester.pump(const Duration(seconds: 2));
        // Closing the stream isn't up to the test's own clock.
        await tester.runAsync(() async {});
        await tester.pump();
        expect(error, isA<TimeoutException>());
      }

      final url = Uri.parse('https://www.googleapis.com/');
      await expectGivenUp(
        http.Request('GET', url),
        after: const Duration(seconds: 30),
      );
      // Slow is not the same as gone.
      await expectGivenUp(
        http.Request('PUT', url)..bodyBytes = Uint8List(4 << 20),
        after: const Duration(seconds: 30 + 512),
      );
      await expectGivenUp(
        http.Request('GET', url),
        after: const Duration(seconds: 30),
        answer: Future.value(
          http.StreamedResponse(StreamController<List<int>>().stream, 200),
        ),
      );
    });
  });
}

/// A file that is gone before all of it was read.
final class _LostFile extends FakeFile {
  _LostFile(super.bytes, this._failure);

  final Exception _failure;

  @override
  Future<Uint8List> read(int start, int count) async =>
      start > length ~/ 2 ? throw _failure : super.read(start, count);
}

final class _Client extends http.BaseClient {
  _Client(this._answer);

  final Future<http.StreamedResponse> Function(http.BaseRequest request)
  _answer;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _answer(request);
}
