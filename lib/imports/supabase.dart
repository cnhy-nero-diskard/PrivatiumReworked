import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../data/imported.dart';

/// Reads tables of the old Privatium's project at Supabase. It can't change
/// anything there, as it only ever asks to GET.
///
/// This is the one place where the app connects to a host that isn't Google's.
/// See Network in the plan's Privacy rules.
///
/// Everything here throws an [ImportException] if it can't be read.
final class SupabaseReader {
  /// An [address] comes from [addressIn].
  SupabaseReader(this._address, String key) : _key = key.trim() {
    if (!_address.isScheme('https') &&
        !(InternetAddress.tryParse(_address.host)?.isLoopback ?? false)) {
      throw ArgumentError('Only over HTTPS, or on this device.');
    }
  }

  /// The address of a project in what someone typed, or null if it isn't one. It
  /// is only the start of a longer one, and always HTTPS.
  static Uri? addressIn(String text) {
    final typed = text.trim();
    final uri = Uri.tryParse(typed.contains('://') ? typed : 'https://$typed');
    if (uri == null ||
        !uri.isScheme('https') ||
        !RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(uri.host) ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return Uri(
      scheme: 'https',
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
    );
  }

  /// How long to wait for the project to say something.
  static const _patience = Duration(seconds: 30);

  /// Supabase gives no more than this, unless someone has changed it.
  static const _rowsAtOnce = 1000;
  static const _bytesAtOnce = 100 << 20;

  final Uri _address;
  final String _key;
  final _client = HttpClient()..connectionTimeout = _patience;

  /// All rows of [table] in the [order] of some of its columns, without which
  /// they could come in another one each time. If there may be no such table,
  /// then it [isOptional], and has no rows.
  Future<List<Map<String, Object?>>> rows(
    String table, {
    required List<String> columns,
    List<String> order = const ['id'],
    bool isOptional = false,
  }) async {
    final rows = <Map<String, Object?>>[];
    while (true) {
      final page = await _get('/rest/v1/$table', {
        'select': columns.join(','),
        'order': order.map((column) => '$column.asc').join(','),
        'limit': '$_rowsAtOnce',
        'offset': '${rows.length}',
      }, isOptional: isOptional);
      // There can be fewer than were asked for and still be more to come.
      if (page.isEmpty) return rows;
      rows.addAll(page);
    }
  }

  /// Gives up on what is being read, if anything is.
  void close() => _client.close(force: true);

  Future<List<Map<String, Object?>>> _get(
    String path,
    Map<String, String> query, {
    required bool isOptional,
  }) async {
    if (!RegExp(r'^[!-~]+$').hasMatch(_key)) throw _wrongKey;
    try {
      final request = await _client.getUrl(
        _address.replace(path: path, queryParameters: query),
      );
      // The key is for this address, and nowhere else.
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set('apikey', _key);
      // The older kind of key is a token, which is wanted here too.
      if (_key.startsWith('eyJ')) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_key');
      }
      final response = await request.close().timeout(_patience);
      final bytes = await _read(response);
      switch (response.statusCode) {
        case HttpStatus.ok || HttpStatus.partialContent:
          return _rowsIn(bytes);
        case HttpStatus.unauthorized || HttpStatus.forbidden:
          throw _wrongKey;
        case HttpStatus.notFound when isOptional:
          return const [];
        case final status when status < 500:
          throw _otherAddress;
        case final status:
          throw ImportException(
            "The project at that address can't answer now (error $status). If "
            'Supabase has paused it, resume it on its dashboard. Then try '
            'again.',
          );
      }
    } on IOException {
      throw _noAnswer;
    } on TimeoutException {
      throw _noAnswer;
    }
  }

  Future<Uint8List> _read(HttpClientResponse response) async {
    final bytes = BytesBuilder(copy: false);
    await for (final some in response.timeout(_patience)) {
      bytes.add(some);
      if (bytes.length > _bytesAtOnce) throw _otherAddress;
    }
    return bytes.takeBytes();
  }

  List<Map<String, Object?>> _rowsIn(Uint8List bytes) {
    try {
      return [
        for (final row in jsonDecode(utf8.decode(bytes)) as List<Object?>)
          row as Map<String, Object?>,
      ];
    } on FormatException {
      throw _otherAddress;
    } on TypeError {
      throw _otherAddress;
    }
  }

  static const _wrongKey = ImportException(
    "Supabase doesn't take that key for this project.",
  );
  static const _otherAddress = ImportException(
    "There is no old Privatium at that address. Check that it's the one of "
    'your Supabase project.',
  );
  static const _noAnswer = ImportException(
    "Couldn't get an answer from that address. Check it, and your connection. "
    'If Supabase has paused the project, resume it on its dashboard first.',
  );
}
