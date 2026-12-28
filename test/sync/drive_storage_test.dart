import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:privatium/sync/drive_storage.dart';
import 'package:privatium/sync/google_client.dart';
import 'package:privatium/sync/storage.dart';

import '../support/fake_drive.dart';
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

  // The tests of everything else use the one in memory, so it has to do the
  // same.
  for (final (name, newStorage) in <(String, SyncStorage Function())>[
    ('Google Drive', newDrive),
    ('Google Drive over HTTP', newDriveOverHttp),
    ('in memory', () => MemoryStorage(folder)),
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
        expect(folder.names, ['keyring.enc']);

        final other = newStorage();
        await other.list();
        await other.write('keyring.enc', _bytes(30, 2));
        expect(folder.names, ['keyring.enc']);
        expect(await storage.read('keyring.enc'), _bytes(30, 2));
      });

      test('of two by the same name, the older one counts', () async {
        final other = newStorage();
        await storage.list();
        await other.list();
        final first = await storage.write('keyring.enc', _bytes(1));
        // It hasn't seen that there is one.
        await other.write('keyring.enc', _bytes(2));
        expect(folder.names, ['keyring.enc', 'keyring.enc']);
        for (final each in [storage, other]) {
          final file = (await each.list()).single;
          expect((file.size, file.addedAt), (1, first.addedAt));
          expect(await each.read('keyring.enc'), _bytes(1));
        }
        await other.write('keyring.enc', _bytes(3));
        expect(await storage.read('keyring.enc'), _bytes(3));
        expect(folder.names, hasLength(2));
      });

      test('a file can be deleted, and then it is missing', () async {
        await storage.write('a', _bytes(1));
        await storage.write('b', _bytes(1));
        final other = newStorage();
        await other.list();
        await storage.delete('a');
        expect(folder.names, ['b']);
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

      test('nothing works once it is closed', () async {
        await storage.write('a', _bytes(1));
        storage.close();
        for (final use in [
          storage.list,
          () => storage.read('a'),
          () => storage.write('a', _bytes(2)),
          () => storage.delete('a'),
        ]) {
          await expectLater(use(), _problem(StorageProblem.offline));
        }
        expect(folder['a'].bytes, _bytes(1));
        expect(waits, isEmpty);
      });
    });
  }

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

final class _Client extends http.BaseClient {
  _Client(this._answer);

  final Future<http.StreamedResponse> Function(http.BaseRequest request)
  _answer;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _answer(request);
}
