import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/data/sqlcipher.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/hex.dart';

const _marker = 'a line nobody else should read';

Object? _note(Database database) => database
    .select("SELECT value FROM meta WHERE key = 'note'")
    .single['value'];

void main() {
  late Directory folder;
  late File file;
  final key = Uint8List.fromList(List.generate(32, (i) => i * 7 % 256));

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('privatium_journal_');
    file = File('${folder.path}/journal.db');
    final database = await JournalDatabase.open(file, key: key);
    await database.writeMeta('note', _marker);
    await database.close();
  });
  tearDown(() => folder.delete(recursive: true));

  test('opens again with the same key', () async {
    final database = await JournalDatabase.open(file, key: key);
    addTearDown(database.close);

    expect(await database.readMeta('note'), _marker);
    expect(await database.readMeta('missing'), isNull);
  });

  test('stays shut for a key that is one bit off', () async {
    for (final at in [0, 31]) {
      final wrong = Uint8List.fromList(key)..[at] ^= 1;

      await expectLater(
        JournalDatabase.open(file, key: wrong),
        throwsA(isA<JournalUnreadable>()),
      );
    }
    // Trying wrong keys must not have harmed it.
    final database = await JournalDatabase.open(file, key: key);
    expect(await database.readMeta('note'), _marker);
    await database.close();
  });

  test('stays shut without a key', () {
    final database = sqlite3.open(file.path);
    addTearDown(database.close);

    expect(
      () => database.select('SELECT * FROM meta'),
      throwsA(isA<SqliteException>().having((e) => e.resultCode, 'code', 26)),
    );
  });

  test('uses the key as it is, as a raw SQLCipher key', () {
    final database = sqlite3.open(file.path)
      ..execute('PRAGMA key = "x\'${toHex(key)}\'"');
    addTearDown(database.close);

    expect(_note(database), _marker);
  });

  test('wipes the key after using it, and refuses a wiped one', () {
    final once = Uint8List.fromList(key);
    final setup = useKey(once);
    final first = sqlite3.open(file.path);
    addTearDown(first.close);
    setup(first);
    expect(_note(first), _marker);
    expect(once, everyElement(0));

    final second = sqlite3.open('${folder.path}/second.db');
    addTearDown(second.close);
    expect(() => setup(second), throwsStateError);
  });

  test('looks like random bytes on disk, also while it is open', () async {
    final database = await JournalDatabase.open(file, key: key);
    await database.writeMeta('another note', _marker);
    addTearDown(database.close);

    final files = folder.listSync().whereType<File>().toList();
    expect(files, isNotEmpty);
    for (final file in files) {
      final contents = latin1.decode(file.readAsBytesSync());
      for (final telltale in [
        'SQLite format 3',
        'CREATE TABLE',
        'nobody else',
        'note',
      ]) {
        expect(contents, isNot(contains(telltale)), reason: file.path);
      }
    }

    // Encrypted bytes don't compress. Plain SQLite pages shrink a lot.
    final bytes = file.readAsBytesSync();
    expect(gzip.encode(bytes).length, greaterThan(bytes.length * 0.99));
  });

  test('is not called damaged when it is only in use elsewhere', () async {
    final other = sqlite3.open(file.path)
      ..execute('PRAGMA key = "x\'${toHex(key)}\'"')
      ..execute('BEGIN EXCLUSIVE');
    addTearDown(other.close);
    await expectLater(
      JournalDatabase.open(file, key: key),
      throwsA(isA<JournalUnavailable>()),
    );

    other.execute('ROLLBACK');
    final database = await JournalDatabase.open(file, key: key);
    expect(await database.readMeta('note'), _marker);
    await database.close();
  });

  test('is not called damaged when there is no room left', () async {
    final database = await JournalDatabase.open(file, key: key);
    addTearDown(database.close);
    // SQLite makes this the size that the file has now.
    await database.customSelect('PRAGMA max_page_count = 1').get();

    await expectLater(
      database.writeMeta('note', 'long ' * 10000),
      throwsA(
        isA<JournalUnavailable>().having(
          (error) => '$error',
          'text',
          allOf(contains('${SqlError.SQLITE_FULL}'), isNot(contains('long'))),
        ),
      ),
    );
    expect(await database.readMeta('note'), _marker);
  });

  test('is refused when the file is damaged', () async {
    final bytes = file.readAsBytesSync();
    file.writeAsBytesSync(bytes..[100] ^= 1);

    await expectLater(
      JournalDatabase.open(file, key: key),
      throwsA(isA<JournalUnreadable>()),
    );
  });
}
