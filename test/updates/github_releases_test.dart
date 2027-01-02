import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:privatium/sync/storage.dart';
import 'package:privatium/updates/github_releases.dart';
import 'package:privatium/updates/update_note.dart';

import '../support/fake_github.dart';

const _releases = 'github.com/cnhy-nero-diskard/PrivatiumReworked/releases';
const _latest = '$_releases/latest/download/update.json';

Matcher _fails(StorageProblem problem) => throwsA(
  isA<StorageException>().having((error) => error.problem, 'problem', problem),
);
final _offline = _fails(StorageProblem.offline);
final _missing = _fails(StorageProblem.missing);
final _refused = _fails(StorageProblem.refused);

void main() {
  late FakeGitHub gitHub;
  late GithubReleases releases;

  setUp(() {
    gitHub = FakeGitHub();
    releases = gitHub.connect();
  });

  Future<List<int>> all(Download download) async => [
    await for (final part in download.bytes) ...part,
  ];

  test('the newest release is found by its note alone', () async {
    final note = gitHub.release(news: '- One.\n- Two,\n  and more.');
    final found = await releases.newest();
    expect(found.news, '• One.\n• Two, and more.');
    expect(
      [found.version, found.build, found.size, found.sha256, found.android],
      [note.version, note.build, note.size, note.sha256, null],
    );
    expect(gitHub.requests, [
      _latest,
      '$_releases/download/v1.2.0/update.json',
      startsWith('release-assets.githubusercontent.com/'),
    ]);
  });

  test('the address is the one that a release is checked with', () {
    expect(
      File('tool/release.sh').readAsStringSync(),
      contains(r'$page/releases/latest/download/update.json'),
    );
  });

  test('its APK arrives, from wherever it is asked for', () async {
    final note = gitHub.release();
    final apk = gitHub.files['v1.2.0/Privatium-1.2.0+5.apk']!;
    final whole = await releases.open(note);
    expect(whole.from, 0);
    expect(await all(whole), apk);
    expect(gitHub.headers, everyElement(isNot(contains('range'))));

    gitHub
      ..requests.clear()
      ..headers.clear();
    final rest = await releases.open(note, from: 4000);
    expect(rest.from, 4000);
    expect(await all(rest), apk.sublist(4000));
    expect(
      gitHub.requests.first,
      '$_releases/download/v1.2.0/Privatium-1.2.0+5.apk',
    );
    expect(gitHub.headers, everyElement(containsPair('range', 'bytes=4000-')));
  });

  test('if there is no such part, all of it is asked for', () async {
    final note = gitHub.release();
    final apk = gitHub.files['v1.2.0/Privatium-1.2.0+5.apk']!;
    for (final odd in [
      // It has another one, or doesn't say which.
      FakeGitHub.answer(206, headers: {'content-range': 'bytes 0-8999/9000'}),
      FakeGitHub.answer(206),
      // It is shorter than that.
      FakeGitHub.answer(416),
    ]) {
      gitHub.before = (request) =>
          request.headers.containsKey('range') ? odd : null;
      final file = await releases.open(note, from: 4000);
      expect(file.from, 0);
      expect(await all(file), apk);
    }
    // Or it only ever sends all of it.
    gitHub.before = (_) => FakeGitHub.answer(200, body: apk);
    final file = await releases.open(note, from: 4000);
    expect(file.from, 0);
    expect(await all(file), apk);
  });

  test('every request is the same, whoever asks', () async {
    final note = gitHub.release();
    await releases.newest();
    await all(await releases.open(note));
    expect(gitHub.requests, hasLength(5));
    // Neither a version nor a device, and no cookie or sign-in.
    expect(
      gitHub.headers,
      everyElement({'user-agent': 'Privatium', 'accept-encoding': 'identity'}),
    );
  });

  test('a real connection adds nothing that says more', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final headers = <String, String>{};
    server.listen((request) {
      request.headers.forEach((name, values) => headers[name] = '$values');
      request.response
        ..statusCode = HttpStatus.notFound
        ..headers.add('set-cookie', 'who=you')
        ..close();
    });
    final releases = GithubReleases(_To(server.port));
    addTearDown(releases.close);
    for (var times = 0; times < 2; times++) {
      await expectLater(releases.newest(), _missing);
      expect(headers, {
        'user-agent': '[Privatium]',
        'accept-encoding': '[identity]',
        'host': '[127.0.0.1:${server.port}]',
      });
      headers.clear();
    }
  });

  test('without a release or its files, there is nothing', () async {
    await expectLater(releases.newest(), _missing);
    final note = gitHub.release();
    gitHub.files.remove('v1.2.0/update.json');
    await expectLater(releases.newest(), _missing);
    gitHub.takeDown('1.2.0');
    await expectLater(releases.open(note), _missing);
    await expectLater(releases.open(note, from: 4000), _missing);
  });

  test('it says what may work another time, and what will not', () async {
    final note = gitHub.release();
    for (final (status, fails) in [
      (403, _offline),
      (408, _offline),
      (429, _offline),
      (500, _offline),
      (503, _offline),
      (404, _missing),
      (400, _refused),
      (401, _refused),
      (204, _refused),
      (304, _refused),
    ]) {
      gitHub.before = (_) => FakeGitHub.answer(status);
      await expectLater(releases.newest(), fails, reason: '$status');
      await expectLater(releases.open(note), fails, reason: '$status');
      await expectLater(
        releases.open(note, from: 4000),
        fails,
        reason: '$status',
      );
    }
    for (final error in [
      const SocketException('No route to host'),
      const HandshakeException('Not GitHub'),
      const HttpException('Closed'),
      TimeoutException('Nothing'),
      http.ClientException('Closed'),
    ]) {
      gitHub.before = (_) => throw error;
      await expectLater(releases.newest(), _offline);
      await expectLater(releases.open(note), _offline);
    }
  });

  test('a lost connection is one, also halfway', () async {
    final note = gitHub.release();
    gitHub.beforePart = (at) =>
        at == 4000 ? throw const HttpException('Closed') : null;
    final file = await releases.open(note);
    final arrived = <int>[];
    await expectLater(file.bytes.forEach(arrived.addAll), _offline);
    expect(arrived, hasLength(4000));
  });

  test('closing it ends what is going on', () async {
    final note = gitHub.release();
    gitHub.beforePart = (at) => at == 4000 ? Completer<void>().future : null;
    final file = await releases.open(note);
    final arrived = <int>[];
    await expectLater(
      file.bytes.forEach((part) {
        arrived.addAll(part);
        if (arrived.length == 4000) releases.close();
      }),
      _offline,
    );
    expect(arrived, hasLength(4000));
    await expectLater(releases.newest(), _offline);
  });

  test('it is not sent on to anywhere else', () async {
    final note = gitHub.release();
    for (final to in [
      'https://example.com/update.json',
      'https://api.github.com/update.json',
      'https://github.com.example.com/update.json',
      'https://githubusercontent.com.example.com/update.json',
      'https://notgithubusercontent.com/update.json',
      'https://example.com/.githubusercontent.com',
      'https://someone@github.com/update.json',
      'https://github.com:8443/update.json',
      'http://github.com/update.json',
      'http://release-assets.githubusercontent.com/update.json',
      '//example.com/update.json',
      'file:///etc/hosts',
    ]) {
      gitHub.requests.clear();
      gitHub.before = (_) => FakeGitHub.sendOn(to);
      await expectLater(releases.newest(), _refused, reason: to);
      await expectLater(releases.open(note), _refused, reason: to);
      expect(gitHub.requests, hasLength(2), reason: to);
    }
    gitHub.before = (_) => FakeGitHub.answer(302);
    final asked = gitHub.requests.length;
    await expectLater(releases.newest(), _refused);
    // Without a place to go, it stays here.
    expect(gitHub.requests.skip(asked), everyElement(_latest));
  });

  test('another name for the same files is fine', () async {
    gitHub.release();
    final note = gitHub.files['v1.2.0/update.json']!;
    gitHub.before = (request) => switch (request.url.toString()) {
      'https://github.com/elsewhere' => FakeGitHub.sendOn(
        'https://objects.githubusercontent.com/note',
      ),
      'https://objects.githubusercontent.com/note' => FakeGitHub.answer(
        200,
        body: note,
      ),
      // It can leave out the host.
      _ => FakeGitHub.sendOn('/elsewhere'),
    };
    expect((await releases.newest()).version, '1.2.0');
  });

  test('nor in a circle', () async {
    final note = gitHub.release();
    gitHub.before = (_) => FakeGitHub.sendOn('https://$_latest');
    await expectLater(releases.newest(), _refused);
    expect(gitHub.requests, hasLength(6));
    await expectLater(releases.open(note), _refused);
    expect(gitHub.requests, hasLength(12));
  });

  test('what is not a note is no answer', () async {
    final note = gitHub.release().toJson();
    for (final odd in <Object?>[
      null,
      'text',
      [note],
      <String, Object?>{},
      for (final key in ['version', 'build', 'size', 'sha256', 'news'])
        {...note}..remove(key),
      {...note, 'build': '5'},
      {...note, 'build': 0},
      {...note, 'size': -1},
      {...note, 'sha256': '../../journal'},
      {...note, 'version': '1.2'},
      {...note, 'version': '../1.2.0'},
      {...note, 'version': '1.2.0\n'},
      {...note, 'android': 'new'},
    ]) {
      gitHub.say(odd);
      await expectLater(releases.newest(), _refused, reason: '$odd');
    }
    for (final odd in [
      <int>[],
      utf8.encode('<html>'),
      [0xff, 0xfe],
      utf8.encode(jsonEncode(note)).sublist(0, 50),
    ]) {
      gitHub.sayBytes(odd);
      await expectLater(releases.newest(), _refused, reason: '$odd');
    }
  });

  test('a note with more in it is fine', () async {
    final note = gitHub.release(android: 28);
    gitHub.say({...note.toJson(), 'later': true});
    expect(await releases.newest(), note);
  });

  test('one that is too long is not read to the end', () async {
    final note = gitHub.release();
    var last = 0;
    gitHub.beforePart = (at) => last = at;
    gitHub.say({...note.toJson(), 'news': 'a' * (1 << 20)});
    await expectLater(releases.newest(), _refused);
    expect(last, lessThan(70000));
  });

  test('what is new is cut, and stays what it is', () async {
    final note = gitHub.release();
    gitHub.say({...note.toJson(), 'news': '😀' * 5000});
    expect((await releases.newest()).news, '${'😀' * 4000}…');
    const link = '[Tap here](https://example.com) <b>now</b>';
    gitHub.say({...note.toJson(), 'news': link});
    expect((await releases.newest()).news, link);
  });

  test('a note that is kept can be read again', () async {
    gitHub.release(news: '- One.\n- Two.', android: 28);
    final note = await releases.newest();
    final kept = jsonDecode(jsonEncode(note.toJson())) as Map<String, Object?>;
    expect(UpdateNote.fromJson(kept), note);
  });
}

/// Takes everything to a server on this computer, over a real connection.
final class _To extends http.BaseClient {
  _To(this._port);

  final int _port;
  final _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final there = http.Request(
      request.method,
      request.url.replace(scheme: 'http', host: '127.0.0.1', port: _port),
    );
    there
      ..followRedirects = request.followRedirects
      ..headers.addAll(request.headers);
    return _inner.send(there);
  }

  @override
  void close() => _inner.close();
}
