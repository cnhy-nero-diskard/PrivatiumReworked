import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:http/http.dart' as http;
import 'package:privatium/updates/github_releases.dart';
import 'package:privatium/updates/update_note.dart';

/// Stands in for GitHub, as far as the app uses it. It answers like the real one
/// did on Jan 2, 2027, to someone who isn't signed in.
final class FakeGitHub {
  static const _releases = '/cnhy-nero-diskard/PrivatiumReworked/releases';
  static const _fileHost = 'release-assets.githubusercontent.com';

  /// The tag of the newest release, if there is one.
  String? _latest;

  /// What is in the releases, by the tag and the name, such as
  /// "v1.2.0/update.json".
  final files = <String, Uint8List>{};

  /// Everything that was asked, as "host/path".
  final requests = <String>[];

  /// The headers of each of these.
  final headers = <Map<String, String>>[];

  /// How much of an APK was there already, each time that one was asked for.
  final asksForApk = <int>[];

  /// Answers or throws before anything is done. If it returns null, the request
  /// is answered as usual.
  FutureOr<http.StreamedResponse?> Function(http.BaseRequest request)? before;

  /// Called before each part of a file, with where that is in it. It may throw
  /// instead, or take its time.
  FutureOr<void> Function(int at)? beforePart;

  bool isOffline = false;

  /// How many ways to it are open right now, and how many there ever were.
  int open = 0;
  int opened = 0;

  /// How often someone has looked for the newest release.
  int get looks => requests
      .where((request) => request.endsWith('/latest/download/update.json'))
      .length;

  /// A new way to it, as the app has one for each thing that it does.
  GithubReleases connect() => GithubReleases(client());
  http.Client client() {
    open++;
    opened++;
    return _Client(this);
  }

  /// Makes a release, and returns what its note says to the app. The [apk] can be
  /// any file, as only Android looks into it.
  UpdateNote release({
    String version = '1.2.0',
    int build = 5,
    String news = '- Something new.',
    int? android,
    Uint8List? apk,
  }) {
    final file =
        apk ??
        Uint8List.fromList([
          for (var at = 0; at < 9000; at++) at * build % 251,
        ]);
    final note = UpdateNote(
      version: version,
      build: build,
      size: file.length,
      sha256: '${sha256.convert(file)}',
      news: news,
      android: android,
    );
    files['v$version/Privatium-$version+$build.apk'] = file;
    say(note.toJson(), version: version);
    return UpdateNote(
      version: version,
      build: build,
      size: note.size,
      sha256: note.sha256,
      news: news.replaceAll(RegExp('^- ', multiLine: true), '• '),
      android: android,
    );
  }

  /// Has the newest release, which is [version], say [note].
  void say(Object? note, {String version = '1.2.0'}) =>
      sayBytes(utf8.encode(jsonEncode(note)), version: version);

  void sayBytes(List<int> note, {String version = '1.2.0'}) {
    _latest = 'v$version';
    files['v$version/update.json'] = Uint8List.fromList(note);
  }

  /// Takes the release of [version] down. The one before it is the newest then.
  void takeDown(String version, {String? before}) {
    files.removeWhere((name, _) => name.startsWith('v$version/'));
    _latest = before == null ? null : 'v$before';
  }

  static http.StreamedResponse answer(
    int status, {
    List<int> body = const [],
    Map<String, String> headers = const {},
  }) => http.StreamedResponse(Stream.value(body), status, headers: headers);

  static http.StreamedResponse sendOn(String to) =>
      answer(HttpStatus.found, headers: {'location': to});

  Future<http.StreamedResponse> _answer(
    http.BaseRequest request,
    _Client client,
  ) async {
    // Never at once, or a test wouldn't notice what happens in the meantime.
    await Future<void>.delayed(Duration.zero);
    client._check();
    final url = request.url;
    requests.add('${url.host}${url.path}');
    headers.add({...request.headers});
    final special = before?.call(request);
    if (await special case final answer?) return answer;
    client._check();

    final path = url.path;
    if (url.host == _fileHost) {
      // A signed address, which says nothing about the release.
      final name = utf8.decode(base64Url.decode(path.split('/').last));
      return _file(files[name], request, client, isApk: name.endsWith('.apk'));
    }
    const latest = '$_releases/latest/download/';
    if (path.startsWith(latest) && _latest != null) {
      final name = path.substring(latest.length);
      return sendOn('https://github.com$_releases/download/$_latest/$name');
    }
    const download = '$_releases/download/';
    if (path.startsWith(download)) {
      final name = path.substring(download.length);
      if (files.containsKey(name)) {
        return sendOn(
          'https://$_fileHost/made-up/${base64Url.encode(utf8.encode(name))}'
          '?signature=made-up',
        );
      }
    }
    return answer(HttpStatus.notFound, body: utf8.encode('Not Found'));
  }

  http.StreamedResponse _file(
    Uint8List? file,
    http.BaseRequest request,
    _Client client, {
    required bool isApk,
  }) {
    if (file == null) return answer(HttpStatus.notFound);
    final range = RegExp(r'^bytes=(\d+)-$')
        .firstMatch(request.headers['range'] ?? '');
    final from = range == null ? 0 : int.parse(range[1]!);
    if (isApk) asksForApk.add(from);
    if (range != null && from >= file.length) {
      return answer(HttpStatus.requestedRangeNotSatisfiable);
    }
    return http.StreamedResponse(
      _parts(file, from, client),
      range == null ? HttpStatus.ok : HttpStatus.partialContent,
      headers: {
        if (range != null)
          'content-range': 'bytes $from-${file.length - 1}/${file.length}',
      },
    );
  }

  Stream<List<int>> _parts(Uint8List file, int from, _Client client) async* {
    const part = 1000;
    for (var at = from; at < file.length; at += part) {
      await Future<void>.delayed(Duration.zero);
      if (beforePart?.call(at) case final Future<void> later) {
        await Future.any([later, client._closed.future]);
      }
      client._check();
      yield file.sublist(at, min(at + part, file.length));
    }
  }
}

final class _Client extends http.BaseClient {
  _Client(this._gitHub);

  final FakeGitHub _gitHub;
  final _closed = Completer<void>();

  void _check() {
    if (_closed.isCompleted) throw http.ClientException('Closed');
    if (_gitHub.isOffline) throw const SocketException('No route to host');
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.followRedirects) throw StateError('It could lead anywhere.');
    final answer = _gitHub._answer(request, this);
    await Future.any([answer, _closed.future]);
    if (_closed.isCompleted) answer.ignore();
    _check();
    return answer;
  }

  @override
  void close() {
    if (_closed.isCompleted) return;
    _closed.complete();
    _gitHub.open--;
  }
}
