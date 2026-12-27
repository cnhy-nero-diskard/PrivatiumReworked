import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

typedef Rows = List<Map<String, Object?>>;

/// Answers like a Supabase project with [tables], on this device.
final class FakeSupabase {
  FakeSupabase._(this._server, this.tables, this.rowsAtOnce) {
    _server.listen(_answer);
  }

  static const key = 'sb_publishable_made-up';

  static Future<FakeSupabase> start(
    Map<String, Rows> tables, {
    int rowsAtOnce = 1000,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    return FakeSupabase._(server, tables, rowsAtOnce);
  }

  /// The one made with the old Privatium's own code, whose password is
  /// [oldPassword].
  static Future<FakeSupabase> startWithOldJournal({Set<int>? only}) =>
      start(oldJournal(only: only));

  final HttpServer _server;
  final Map<String, Rows> tables;

  /// The most rows it ever answers with, which is a setting of a project.
  final int rowsAtOnce;

  /// What has been asked, and with which key.
  final asked = <({String method, Uri uri, String? key, String? token})>[];

  /// Answers with this instead, if it is set.
  void Function(HttpResponse response)? instead;

  Uri get address => Uri.parse('http://127.0.0.1:${_server.port}');

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    asked.add((
      method: request.method,
      uri: request.uri,
      key: request.headers.value('apikey'),
      token: request.headers.value('authorization'),
    ));
    if (instead case final instead?) {
      instead(response);
      await response.close();
      return;
    }
    final query = request.uri.queryParameters;
    final path = request.uri.path;
    final rows = path.startsWith('/rest/v1/')
        ? tables[path.substring(9)]
        : null;
    response.headers.contentType = ContentType.json;
    if (request.headers.value('apikey') != key) {
      response
        ..statusCode = HttpStatus.unauthorized
        ..write('{"message":"Invalid API key"}');
    } else if (rows == null) {
      response
        ..statusCode = HttpStatus.notFound
        ..write('{"code":"PGRST205"}');
    } else {
      final order = [
        for (final column in query['order']!.split(','))
          column.replaceFirst('.asc', ''),
      ];
      final sorted = [...rows]
        ..sort((one, other) {
          for (final column in order) {
            final result = (one[column]! as int).compareTo(
              other[column]! as int,
            );
            if (result != 0) return result;
          }
          return 0;
        });
      final limit = int.parse(query['limit']!);
      expect(query['select'], '*');
      response.write(
        jsonEncode([
          ...sorted
              .skip(int.parse(query['offset']!))
              .take(limit < rowsAtOnce ? limit : rowsAtOnce),
        ]),
      );
    }
    await response.close();
  }
}

/// Ten made-up entries, as the old Privatium's own code encrypted them. Opening
/// all of it keeps a computer busy for a while, so it can also have [only] some
/// of the entries.
Map<String, Rows> oldJournal({Set<int>? only}) {
  final json = File('test/imports/old_privatium.json').readAsStringSync();
  final tables = {
    for (final MapEntry(key: name, value: rows)
        in (jsonDecode(json) as Map<String, Object?>).entries)
      name: [...(rows! as List<Object?>).cast<Map<String, Object?>>()],
  };
  if (only != null) {
    tables['journals']!.removeWhere((row) => !only.contains(row['id']));
  }
  return tables;
}

const oldPassword = 'a made-up pässword';
