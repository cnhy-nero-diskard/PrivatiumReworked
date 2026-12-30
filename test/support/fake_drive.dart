import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:http/http.dart' as http;
import 'package:privatium/sync/drive_storage.dart';
import 'package:privatium/sync/google_client.dart';
import 'package:privatium/sync/storage.dart';

import 'memory_storage.dart';

/// Stands in for Google Drive, as far as the app uses it. It answers like the
/// real one, by the documentation of the Drive API.
final class FakeDrive extends http.BaseClient {
  FakeDrive(this.folder);

  /// What is in the hidden folder of the app.
  final MemoryFolder folder;

  static const _host = 'www.googleapis.com';

  /// How many files are listed at once, at most.
  int pageSize = 1000;

  /// The tokens that it takes.
  Set<String> tokens = {'token 1'};

  /// Everything that was asked, such as "GET /drive/v3/files".
  final requests = <String>[];
  final urls = <Uri>[];

  /// How the parts of large files came in, such as "0-9/20".
  final ranges = <String>[];

  /// The headers of everything that was asked for a part of a file.
  final asksForPart = <Map<String, String>>[];

  /// How the parts of files go out, if not as they should.
  http.StreamedResponse Function(MemoryFile file, int start, int end)? partOf;

  /// If it is set, the connection is lost after so many bytes of a file.
  int? losesAfter;

  /// If it is set, nothing comes any more after so many bytes, until the client
  /// is closed.
  int? stallsAfter;

  /// Answers or throws before anything is done. If it returns null, the request
  /// is answered as usual.
  FutureOr<http.StreamedResponse?> Function(String request)? before;

  /// Called when it is done but the answer hasn't left yet, and may throw.
  void Function(String request)? after;

  bool isClosed = false;
  final _closed = Completer<void>();

  final _uploads = <String, ({String? id, String? name, BytesBuilder bytes})>{};
  final _ids = Expando<String>();
  int _lastId = 0;

  String _idOf(MemoryFile file) => _ids[file] ??= 'id${++_lastId}';

  MemoryFile? _file(String id) =>
      folder.files.where((file) => _idOf(file) == id).firstOrNull;

  static http.StreamedResponse answer(
    int status, [
    Object? json,
    Map<String, String> headers = const {},
  ]) => http.StreamedResponse(
    Stream.value(json == null ? const [] : utf8.encode(jsonEncode(json))),
    status,
    headers: {
      if (json != null) 'content-type': 'application/json; charset=UTF-8',
      ...headers,
    },
  );

  static http.StreamedResponse error(int status, String reason) => answer(
    status,
    {
      'error': {
        'code': status,
        'message': 'What went wrong',
        'errors': [
          {'domain': 'global', 'reason': reason, 'message': 'What went wrong'},
        ],
      },
    },
  );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (isClosed) throw http.ClientException('Client is already closed.');
    final body = await request.finalize().toBytes();
    final url = request.url;
    if (url.scheme != 'https' || url.host != _host) {
      throw StateError('There is no Google Drive at $url.');
    }
    final what = '${request.method} ${url.path}';
    requests.add(what);
    urls.add(url);
    if (await before?.call(what) case final response?) return response;
    final token = request.headers['authorization'];
    if (!tokens.any((known) => token == 'Bearer $known')) {
      return error(401, 'authError');
    }
    final response = _answer(request, url, body);
    after?.call(what);
    return response;
  }

  http.StreamedResponse _answer(
    http.BaseRequest request,
    Uri url,
    Uint8List body,
  ) {
    final query = url.queryParameters;
    final path = url.pathSegments;
    final id = path.last == 'files' ? null : path.last;
    if (id != null && request.method != 'PUT' && _file(id) == null) {
      return error(404, 'notFound');
    }
    switch ((request.method, query['uploadType'])) {
      case ('GET', _) when id == null:
        return _list(query);
      case ('GET', _):
        final file = _file(id!)!;
        final range = request.headers['range'];
        if (range == null) return contentOf(file);
        asksForPart.add({...request.headers});
        final [start, end] = [
          for (final number in range.substring('bytes='.length).split('-'))
            int.parse(number),
        ];
        if (start >= file.bytes.length) return answer(416);
        final last = min(end, file.bytes.length - 1);
        return partOf?.call(file, start, last) ?? contentOf(file, start, last);
      case ('DELETE', _):
        folder.files.remove(_file(id!));
        return answer(204);
      case ('POST' || 'PATCH', 'multipart'):
        final (:json, :content) = _parts(request, body);
        return _write(id, json, content, query);
      case ('POST' || 'PATCH', 'resumable') when request.method != 'PUT':
        final upload = 'upload${_uploads.length + 1}';
        final json = jsonDecode(utf8.decode(body)) as Map<String, Object?>;
        _uploads[upload] = (
          id: id,
          name: id == null ? _nameIn(json) : null,
          bytes: BytesBuilder(),
        );
        return answer(200, null, {
          'location':
              '${url.replace(queryParameters: {...query, 'upload_id': upload})}',
        });
      case ('PUT', _):
        return _continue(request, _uploads[query['upload_id']]!, body, query);
      case _:
        throw StateError('Google Drive has no $request.');
    }
  }

  /// The bytes from [start] to [last], or else the whole file.
  http.StreamedResponse contentOf(MemoryFile file, [int start = 0, int? last]) {
    final end = last == null ? file.bytes.length : last + 1;
    return http.StreamedResponse(
      _asItArrives(file.bytes.sublist(start, end)),
      last == null ? 200 : 206,
      headers: {
        'content-type': 'application/octet-stream',
        'content-length': '${end - start}',
        if (last != null)
          'content-range': 'bytes $start-$last/${file.bytes.length}',
      },
    );
  }

  Stream<List<int>> _asItArrives(Uint8List bytes) async* {
    const size = 16 << 10;
    for (var at = 0; at < bytes.length; at += size) {
      final end = min(at + size, bytes.length);
      if (losesAfter case final most? when most <= end) {
        yield bytes.sublist(at, most);
        throw const SocketException('Connection reset by peer');
      }
      if (stallsAfter case final most? when most <= end) {
        yield bytes.sublist(at, most);
        await _closed.future;
        throw http.ClientException('Client is already closed.');
      }
      yield bytes.sublist(at, end);
    }
  }

  http.StreamedResponse _list(Map<String, String> query) {
    if (query['spaces'] != 'appDataFolder') {
      // There is nothing else that the app may see.
      return error(403, 'insufficientPermissions');
    }
    final start = int.parse(query['pageToken'] ?? '0');
    final end = start + pageSize;
    // The newest first, as Drive does.
    final files = [...folder.files.reversed];
    return answer(200, {
      if (end < files.length) 'nextPageToken': '$end',
      'files': [
        for (final file in files.skip(start).take(pageSize))
          _metadata(file, query),
      ],
    });
  }

  Map<String, Object?> _metadata(MemoryFile file, Map<String, String> query) {
    final all = {
      'id': _idOf(file),
      'name': file.name,
      'size': '${file.bytes.length}',
      'md5Checksum': '${md5.convert(file.bytes)}',
      'createdTime': file.addedAt.toIso8601String(),
      'mimeType': 'application/octet-stream',
    };
    // Only what was asked for.
    final fields = RegExp(r'\w+').allMatches(query['fields'] ?? 'id,name');
    return {
      for (final field in fields)
        if (all.containsKey(field[0])) field[0]!: all[field[0]],
    };
  }

  String _nameIn(Map<String, Object?> json) {
    if ('${json['parents']}' != '[appDataFolder]') {
      throw StateError('That would be where everyone can see it.');
    }
    return json['name']! as String;
  }

  http.StreamedResponse _write(
    String? id,
    Map<String, Object?> json,
    Uint8List bytes,
    Map<String, String> query, {
    String? name,
  }) {
    folder.pass(const Duration(seconds: 1));
    final MemoryFile file;
    if (id == null) {
      file = MemoryFile(name ?? _nameIn(json), bytes, folder.now);
      folder.files.add(file);
    } else {
      file = _file(id)!..bytes = bytes;
    }
    return answer(200, _metadata(file, query));
  }

  http.StreamedResponse _continue(
    http.BaseRequest request,
    ({String? id, String? name, BytesBuilder bytes}) upload,
    Uint8List body,
    Map<String, String> query,
  ) {
    final range = request.headers['content-range']!.substring('bytes '.length);
    ranges.add(range);
    final [start, end, all] = [
      for (final number in range.split(RegExp('[-/]'))) int.parse(number),
    ];
    if (start != upload.bytes.length || end - start + 1 != body.length) {
      return error(400, 'badRequest');
    }
    upload.bytes.add(body);
    if (upload.bytes.length < all) {
      return answer(308, null, {'range': 'bytes=0-$end'});
    }
    return _write(
      upload.id,
      const {},
      upload.bytes.takeBytes(),
      query,
      name: upload.name,
    );
  }

  static ({Map<String, Object?> json, Uint8List content}) _parts(
    http.BaseRequest request,
    Uint8List body,
  ) {
    final boundary = RegExp('boundary="(.+)"')
        .firstMatch(request.headers['content-type']!)![1]!;
    final [_, first, second, end] = utf8.decode(body).split('--$boundary');
    if (end != '--') throw const FormatException('Not the end');
    String contentOf(String part) =>
        part.substring(part.indexOf('\r\n\r\n') + 4, part.length - 2);
    return (
      json: jsonDecode(contentOf(first)) as Map<String, Object?>,
      content: base64Decode(contentOf(second)),
    );
  }

  @override
  void close() {
    isClosed = true;
    if (!_closed.isCompleted) _closed.complete();
  }
}

/// Puts a [FakeDrive] behind a server on this computer. The app's own client gets
/// there in the same way as to Google, only that nothing is encrypted.
final class DriveServer {
  DriveServer._(this._drive, this._server) {
    _server.listen(_answer);
  }

  static Future<DriveServer> start(FakeDrive drive) async =>
      DriveServer._(drive, await HttpServer.bind(_here, 0));

  static final _here = InternetAddress.loopbackIPv4;

  final FakeDrive _drive;
  final HttpServer _server;

  GoogleClient newClient() => HttpOverrides.runWithHttpOverrides(
    GoogleClient.new,
    _To(_here, _server.port),
  );

  Future<void> stop() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final body = BytesBuilder();
    await request.forEach(body.add);
    final passedOn = http.Request(
      request.method,
      request.requestedUri.replace(scheme: 'https'),
    )..bodyBytes = body.takeBytes();
    request.headers.forEach(
      (name, values) => passedOn.headers[name] = values.join(','),
    );
    final answer = await _drive.send(passedOn);
    final response = request.response..statusCode = answer.statusCode;
    answer.headers.forEach(response.headers.set);
    await response.addStream(answer.stream);
    await response.close();
  }
}

final class _To extends HttpOverrides {
  _To(this._address, this._port);

  final InternetAddress _address;
  final int _port;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (_, _, _) => Socket.startConnect(_address, _port);
}

/// Access with one made-up token after the other.
final class FakeAccess implements GoogleAccess {
  int _number = 1;

  /// Why there is no token, if there is none.
  StorageProblem? problem;

  /// The tokens that were turned down.
  final refused = <String>[];

  @override
  Future<String> token() async {
    if (problem case final problem?) throw StorageException(problem);
    return 'token $_number';
  }

  @override
  Future<void> renew(String refused) async {
    this.refused.add(refused);
    _number++;
  }
}
