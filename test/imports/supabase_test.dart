import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/imports/supabase.dart';

import '../support/fake_supabase.dart';

Matcher _refusal(String words, {String without = 'made-up'}) => throwsA(
  isA<ImportException>().having(
    (error) => error.message,
    'message',
    allOf(contains(words), isNot(contains(without))),
  ),
);

void main() {
  Future<FakeSupabase> start({int rowsAtOnce = 1000}) => FakeSupabase.start({
    'things': [
      for (var id = 25; id > 0; id--) {'id': id, 'name': 'Thing $id', 'x': 0},
    ],
  }, rowsAtOnce: rowsAtOnce);

  Future<Rows> read(
    Uri address, {
    String key = FakeSupabase.key,
    String table = 'things',
    bool isOptional = false,
  }) {
    final reader = SupabaseReader(address, key);
    addTearDown(reader.close);
    return reader.rows(
      table,
      columns: const ['id', 'name'],
      isOptional: isOptional,
    );
  }

  test('all rows are read, however few come at once', () async {
    for (final rowsAtOnce in [1000, 25, 7, 1]) {
      final project = await start(rowsAtOnce: rowsAtOnce);
      final rows = await read(project.address);
      expect(
        [for (final row in rows) row['id']],
        [for (var id = 1; id <= 25; id++) id],
      );
      expect(rows.first, {'id': 1, 'name': 'Thing 1'});
    }
  });

  test('it only ever asks to read, with the key', () async {
    final project = await start(rowsAtOnce: 10);
    await read(project.address, key: ' ${FakeSupabase.key}\n');
    expect(project.asked, hasLength(4));
    for (final asked in project.asked) {
      expect(asked.method, 'GET');
      expect(asked.uri.path, '/rest/v1/things');
      expect(asked.key, FakeSupabase.key);
      expect(asked.token, isNull);
    }
  });

  test('a key of the older kind is sent as a token too', () async {
    final project = await start();
    await expectLater(
      read(project.address, key: 'eyJmade.up.token'),
      _refusal("doesn't take that key", without: 'eyJ'),
    );
    expect(project.asked.single.token, 'Bearer eyJmade.up.token');
  });

  test('a wrong key, or something that is none', () async {
    final project = await start();
    for (final key in ['wrong', '', 'made-up kéy', 'made-up\r\nx: y']) {
      await expectLater(
        read(project.address, key: key),
        _refusal("doesn't take that key"),
        reason: key,
      );
    }
    expect(project.asked, hasLength(1));
  });

  test('a table that is missing', () async {
    final project = await start();
    await expectLater(
      read(project.address, table: 'journals'),
      _refusal('no old Privatium'),
    );
    expect(
      await read(project.address, table: 'journals', isOptional: true),
      isEmpty,
    );
  });

  test('the key never goes to another address', () async {
    final elsewhere = await start();
    final project = await start();
    project.instead = (response) => response
      ..statusCode = HttpStatus.movedPermanently
      ..headers.set('location', '${elsewhere.address}/rest/v1/things');
    await expectLater(read(project.address), _refusal('no old Privatium'));
    expect(elsewhere.asked, isEmpty);
  });

  test('a project that is paused, or has trouble', () async {
    final project = await start();
    for (final status in [500, 540]) {
      project.instead = (response) => response.statusCode = status;
      await expectLater(read(project.address), _refusal('error $status'));
    }
  });

  test('another website', () async {
    final project = await start();
    for (final answer in ['<html>', '{"a":1}', '["a"]', '[1', '"a"']) {
      project.instead = (response) => response.write(answer);
      await expectLater(
        read(project.address),
        _refusal('no old Privatium'),
        reason: answer,
      );
    }
    project.instead = (response) => response.add(const [0xff, 0xfe]);
    await expectLater(read(project.address), _refusal('no old Privatium'));
  });

  test('nobody there', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final address = Uri.parse('http://127.0.0.1:${server.port}');
    await server.close();
    await expectLater(read(address), _refusal("Couldn't get an answer"));
  });

  test('an answer that breaks off', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((socket) async {
      await socket.first;
      socket.write('HTTP/1.1 200 OK\r\ncontent-length: 1000\r\n\r\n[');
      await socket.flush();
      socket.destroy();
    });
    await expectLater(
      read(Uri.parse('http://127.0.0.1:${server.port}')),
      _refusal("Couldn't get an answer"),
    );
  });

  test('closing it ends what is being read', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((_) {}); // Never says a word.
    final reader = SupabaseReader(
      Uri.parse('http://127.0.0.1:${server.port}'),
      'key',
    );
    final rows = reader.rows('things', columns: const ['id']);
    final ends = expectLater(rows, throwsA(isA<ImportException>()));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    reader.close();
    await ends;
  });

  test('anywhere else, only HTTPS will do', () {
    expect(
      () => SupabaseReader(Uri.parse('http://old.example'), 'key'),
      throwsArgumentError,
    );
  });

  test('the address in what someone typed', () {
    const https = 'https://abcd.supabase.co';
    for (final typed in [
      https,
      ' $https/ ',
      '$https/rest/v1/',
      '$https?a=b#c',
      'abcd.supabase.co',
      'HTTPS://ABCD.supabase.co',
    ]) {
      expect('${SupabaseReader.addressIn(typed)}', https, reason: typed);
    }
    expect(
      '${SupabaseReader.addressIn('https://db.example:8443/x')}',
      'https://db.example:8443',
    );
    for (final typed in [
      '',
      '   ',
      'http://abcd.supabase.co',
      'ftp://abcd.supabase.co',
      'https://',
      'abcd',
      'https://someone:secret@abcd.supabase.co',
      'https://a b.co',
      'https://a..co',
      'https://ab_cd.co',
      'https://äbcd.co',
      '://',
    ]) {
      expect(SupabaseReader.addressIn(typed), isNull, reason: typed);
    }
  });
}
