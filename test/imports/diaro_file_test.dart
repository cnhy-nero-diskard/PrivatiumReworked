import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/imports/diaro_file.dart';

import '../support/import_files.dart';

final _xml = diaroXml({
  'diaro_entries': [
    {'uid': 'a', 'date': '0', 'tz_offset': '+08:00', 'title': 'A walk'},
  ],
});
const _csv = 'Date,Title,Text\n8 JUNE 2025,A walk,';

void main() {
  Future<String> title(Uint8List bytes) async =>
      (await readDiaroFile(FakeFile(bytes))).entries.single.title;
  Matcher refusal(String words) => throwsA(
    isA<ImportException>().having(
      (error) => error.message,
      'message',
      contains(words),
    ),
  );

  test('every kind of file that Diaro makes', () async {
    expect(await title(utf8.encode(_csv)), 'A walk');
    expect(await title(utf8.encode(_xml)), 'A walk');
    expect(
      await title(
        zipOf({
          'media/photo/a.jpg': [1, 2, 3],
          'DiaroBackup.xml': utf8.encode(_xml),
        }),
      ),
      'A walk',
    );
  });

  test('a backup that was packed again on a Mac', () async {
    final archive = zipOf({
      'My backup/DiaroBackup.xml': utf8.encode(_xml),
      '__MACOSX/My backup/._DiaroBackup.xml': [0, 5, 22, 7],
    });
    expect(await title(archive), 'A walk');
  });

  test('marks for the order of the bytes make no difference', () async {
    for (final text in [_csv, _xml]) {
      expect(await title(utf8.encode('\ufeff$text')), 'A walk');
    }
  });

  test('an encrypted backup says what to do', () async {
    await expectLater(
      readDiaroFile(FakeFile(zipOf({'DiaroBackup.denc': utf8.encode('abc')}))),
      refusal('Create backup file'),
    );
  });

  test('other files are refused', () async {
    final others = {
      'empty': (<int>[], "isn't a CSV file"),
      'a photo': ([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3], "isn't a file from Diaro"),
      'saved as Latin-1': (latin1.encode('$_csv Café'), 'CSV UTF-8'),
      'another archive': (zipOf({'a.txt': utf8.encode('a')}), "isn't a backup"),
      'two letters': (utf8.encode('PK'), 'damaged'),
      'one letter': (utf8.encode('P'), "isn't a CSV file"),
    };
    for (final MapEntry(key: name, value: (bytes, words)) in others.entries) {
      await expectLater(
        readDiaroFile(FakeFile(Uint8List.fromList(bytes))),
        refusal(words),
        reason: name,
      );
    }
  });
}
