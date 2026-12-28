import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart' show IOClient;

/// The only way that sync has to the internet. It connects to Google's sign-in
/// and to Google Drive, and to no other host. See Network in the plan's Privacy
/// rules.
final class GoogleClient extends http.BaseClient {
  GoogleClient([http.Client? inner])
    : _inner =
          inner ?? IOClient(HttpClient()..connectionTimeout = _connectWithin);

  static const _hosts = {'oauth2.googleapis.com', 'www.googleapis.com'};

  static const _connectWithin = Duration(seconds: 15);

  /// How long to wait for the next part of an answer.
  static const _patience = Duration(seconds: 30);

  /// An upload that is slower than this, in bytes per second, is given up.
  static const _slowest = 8 << 10;

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final url = request.url;
    if (!url.isScheme('https') ||
        url.port != 443 ||
        !_hosts.contains(url.host)) {
      throw ArgumentError('Sync may not connect to ${url.origin}.');
    }
    request
      // It could lead anywhere.
      ..followRedirects = false
      // Google compresses its answers if this says so.
      ..headers['user-agent'] = 'Privatium (gzip)'
      // The version of Dart is nobody's business.
      ..headers.remove('x-goog-api-client');
    final length =
        request.contentLength ??
        int.tryParse(request.headers['content-length'] ?? '') ??
        0;
    final response = await _inner
        .send(request)
        .timeout(_patience + Duration(seconds: length ~/ _slowest));
    if (_redirects.contains(response.statusCode)) {
      throw http.ClientException('Sent on to somewhere else', url);
    }
    return http.StreamedResponse(
      response.stream.timeout(_patience),
      response.statusCode,
      contentLength: response.contentLength,
      request: request,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
    );
  }

  /// Without 308, which Google Drive uses for a part of a file that has arrived.
  static const _redirects = {
    HttpStatus.movedPermanently,
    HttpStatus.found,
    HttpStatus.seeOther,
    HttpStatus.temporaryRedirect,
  };

  /// Ends whatever is going on.
  @override
  void close() => _inner.close();
}
