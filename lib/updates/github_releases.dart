import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart' show IOClient;

import '../sync/storage.dart';
import 'changelog.dart';
import 'update_download.dart';
import 'update_note.dart';

/// The releases of Privatium on GitHub, and the only way that the app has to
/// there. See Network in the plan's Privacy rules.
///
/// What it asks is the same for everyone who has Privatium. So it gets to know
/// nothing about this device or its journal, not even which version is installed.
final class GithubReleases implements UpdateSource {
  GithubReleases([http.Client? inner])
    : _inner =
          inner ?? IOClient(HttpClient()..connectionTimeout = _connectWithin);

  static const _host = 'github.com';
  static const _releases = '/cnhy-nero-diskard/PrivatiumReworked/releases';

  /// The page of the newest release, for someone who types it into a browser.
  static const page = '$_host$_releases/latest';

  /// Where GitHub sends downloads to. It has changed the first part before, and
  /// nobody could tell an app that is out there about the next one.
  static const _fileHosts = '.githubusercontent.com';

  /// What tool/release.sh has written about the newest release.
  static final _note = Uri.https(
    _host,
    '$_releases/latest/download/update.json',
  );

  static Uri _apkOf(UpdateNote note) => Uri.https(
    _host,
    '$_releases/download/v${note.version}/'
    'Privatium-${note.version}+${note.build}.apk',
  );

  /// This gets into an address.
  static final _version = RegExp(r'^\d{1,9}\.\d{1,9}\.\d{1,9}$');

  static const _connectWithin = Duration(seconds: 15);

  /// How long to wait for the next part of an answer.
  static const _patience = Duration(seconds: 30);

  /// How often it may be sent on before it gets to a file. It takes two.
  static const _mostRedirects = 5;

  /// Anything longer isn't a note.
  static const _longestNote = 64 << 10;

  /// How much of what is new in a release there is to read, in characters.
  static const _longestNews = 4000;

  final http.Client _inner;
  bool _isClosed = false;
  bool _hasResponse = false;

  /// Whether GitHub sent any HTTP response, even one without a usable note.
  bool get hasResponse => _hasResponse;

  /// What GitHub says about the newest release. Throws a [StorageException] if
  /// that is nothing, or nothing that can be true.
  Future<UpdateNote> newest({FutureOr<void> Function()? onFirstResponse}) =>
      _try(() async {
        final answer = await _get(_note, onFirstResponse: onFirstResponse);
        _expect(answer, {HttpStatus.ok});
        final bytes = <int>[];
        await for (final part in _asItArrives(answer)) {
          bytes.addAll(part);
          if (bytes.length > _longestNote) {
            throw _refused('too long for a note');
          }
        }
        final UpdateNote note;
        try {
          note = UpdateNote.fromJson(
            jsonDecode(utf8.decode(bytes)) as Map<String, Object?>,
          );
        } on FormatException {
          throw _refused('not a note');
        } on TypeError {
          throw _refused('not a note');
        }
        if (!_version.hasMatch(note.version)) throw _refused('not a version');
        return UpdateNote(
          version: note.version,
          build: note.build,
          size: note.size,
          sha256: note.sha256,
          news: _shorten(Changelog.plain(note.news)),
          android: note.android,
        );
      });

  static String _shorten(String news) => news.runes.length <= _longestNews
      ? news
      : '${String.fromCharCodes(news.runes.take(_longestNews))}…';

  @override
  Future<Download> open(UpdateNote note, {int from = 0}) => _try(() async {
    final answer = await _get(_apkOf(note), from: from);
    if (from > 0) {
      final part = answer.headers['content-range'] ?? '';
      if (answer.statusCode == HttpStatus.partialContent &&
          part.startsWith('bytes $from-')) {
        return (from: from, bytes: _asItArrives(answer));
      }
      if (const {
        HttpStatus.partialContent,
        HttpStatus.requestedRangeNotSatisfiable,
      }.contains(answer.statusCode)) {
        // It isn't the part that this has asked for.
        _drop(answer);
        return open(note);
      }
    }
    _expect(answer, {HttpStatus.ok});
    return (from: 0, bytes: _asItArrives(answer));
  });

  /// Goes to [url], and on from there until there is an answer.
  Future<http.StreamedResponse> _get(
    Uri url, {
    int from = 0,
    FutureOr<void> Function()? onFirstResponse,
  }) async {
    var hasResponse = false;
    for (var left = _mostRedirects; ; left--) {
      _check(url);
      final request = http.Request('GET', url)
        // It could lead anywhere.
        ..followRedirects = false
        // Without the version, and without the one of Dart.
        ..headers['user-agent'] = 'Privatium'
        // A part of something that is compressed is of no use.
        ..headers['accept-encoding'] = 'identity';
      if (from > 0) request.headers['range'] = 'bytes=$from-';
      final answer = await _inner.send(request).timeout(_patience);
      if (!hasResponse) {
        hasResponse = true;
        _hasResponse = true;
        await onFirstResponse?.call();
      }
      if (!_redirects.contains(answer.statusCode)) return answer;
      _drop(answer);
      if (left == 0) throw _refused('sent on too often');
      final to = Uri.tryParse(answer.headers['location'] ?? '');
      if (to == null) throw _refused('sent on to nowhere');
      url = url.resolveUri(to);
    }
  }

  static const _redirects = {
    HttpStatus.movedPermanently,
    HttpStatus.found,
    HttpStatus.seeOther,
    HttpStatus.temporaryRedirect,
    HttpStatus.permanentRedirect,
  };

  static void _check(Uri url) {
    final isAllowed = url.host == _host || url.host.endsWith(_fileHosts);
    if (!url.isScheme('https') ||
        url.port != 443 ||
        url.userInfo.isNotEmpty ||
        !isAllowed) {
      throw _refused('sent on to another place');
    }
  }

  /// Nobody needs what is in [answer].
  static void _drop(http.StreamedResponse answer) =>
      unawaited(answer.stream.drain<void>().catchError((_) {}));

  static void _expect(http.StreamedResponse answer, Set<int> wanted) {
    final status = answer.statusCode;
    if (wanted.contains(status)) return;
    _drop(answer);
    throw StorageException(switch (status) {
      HttpStatus.notFound => StorageProblem.missing,
      // Such as for too many requests from the address of a mobile network.
      HttpStatus.forbidden ||
      HttpStatus.requestTimeout ||
      HttpStatus.tooManyRequests ||
      >= 500 => StorageProblem.offline,
      _ => StorageProblem.refused,
    }, '$status');
  }

  static StorageException _refused(String reason) =>
      StorageException(StorageProblem.refused, reason);

  Stream<List<int>> _asItArrives(http.StreamedResponse answer) => answer.stream
      .timeout(_patience)
      .map((part) => _isClosed ? throw _offline : part)
      .handleError((Object _) => throw _offline);

  static const _offline = StorageException(StorageProblem.offline);

  static Future<T> _try<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on http.ClientException {
      throw _offline;
    } on IOException {
      throw _offline;
    } on TimeoutException {
      throw _offline;
    }
  }

  @override
  void close() {
    _isClosed = true;
    _inner.close();
  }
}
