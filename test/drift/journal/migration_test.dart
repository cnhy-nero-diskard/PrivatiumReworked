import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../support/hex.dart';
import 'generated/schema.dart';

/// What the M1 app wrote in a new journal, taken from one that it had made.
const _m1Schema =
    'CREATE TABLE "meta" ("key" TEXT NOT NULL, "value" TEXT NOT NULL, '
    'PRIMARY KEY ("key"))';
const _m1Rows = {
  'data_key_id': '00112233445566778899aabbccddeeff',
  'auto_lock_minutes': '15',
  'biometrics_declined': 'yes',
};

final _uuid4 = matches(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  // From every version there has been to every later one, against the snapshots
  // in drift_schemas.
  group('the tables come out as they should', () {
    final verifier = SchemaVerifier(GeneratedHelper());
    const versions = GeneratedHelper.versions;
    for (final (at, from) in versions.indexed) {
      for (final to in versions.skip(at + 1)) {
        test('from version $from to $to', () async {
          final schema = await verifier.schemaAt(from);
          final database = JournalDatabase(schema.newConnection());
          await verifier.migrateAndValidate(database, to);
          await database.close();
        });
      }
    }

    test('in a new journal', () async {
      final database = JournalDatabase(NativeDatabase.memory());
      await database.validateDatabaseSchema();
      await database.close();
    });
  });

  group('an encrypted journal from M1', () {
    late Directory folder;
    late File file;
    final key = Uint8List.fromList(List.generate(32, (i) => i * 5 % 256));

    Future<JournalDatabase> open() => JournalDatabase.open(file, key: key);

    /// Uses the file without the app's code.
    T raw<T>(T Function(Database database) use) {
      final database = sqlite3.open(file.path)
        ..execute('PRAGMA key = "x\'${toHex(key)}\'"');
      try {
        return use(database);
      } finally {
        database.close();
      }
    }

    int version() => raw((database) => database.userVersion);
    Set<Object?> names() => raw(
      (database) => {
        for (final row in database.select('SELECT name FROM sqlite_master'))
          row['name'],
      },
    );
    Map<Object?, Object?> meta() => raw(
      (database) => {
        for (final row in database.select('SELECT * FROM meta'))
          row['key']: row['value'],
      },
    );

    setUp(() async {
      folder = await Directory.systemTemp.createTemp('privatium_m1_');
      file = File('${folder.path}/journal.db');
      raw((database) {
        database.execute(_m1Schema);
        for (final MapEntry(:key, :value) in _m1Rows.entries) {
          database.execute('INSERT INTO meta VALUES (?, ?)', [key, value]);
        }
        database.userVersion = 1;
      });
    });
    tearDown(() => folder.delete(recursive: true));

    test('keeps all it had, and gets the new tables', () async {
      final database = await open();
      expect(await database.readMeta('auto_lock_minutes'), '15');
      await database.close();

      expect(version(), 2);
      expect(meta(), {..._m1Rows, 'device_id': _uuid4});
      expect(
        names(),
        containsAll([
          'meta',
          'entries',
          'folders',
          'tags',
          'entry_tags',
          'entries_fts',
          'sync_cursor',
          'outbox',
        ]),
      );
    });

    // Drift's own check, above, leaves out what it takes for a part of the
    // search index, going by its name.
    test('is then the same as a new one, down to the last trigger', () async {
      Map<Object?, Object?> schema() => raw(
        (database) => {
          for (final row in database.select('SELECT * FROM sqlite_master'))
            row['name']: row['sql'],
        },
      );
      await (await open()).close();
      final upgraded = schema();
      await file.delete();
      await (await open()).close();
      expect(upgraded, schema());
    });

    test(
      'has what is written in it from then on in the search index',
      () async {
        final database = await open();
        await Journal(database).saveEntry(
          'an entry',
          const EntryContent(
            kind: EntryKind.entry,
            day: Day(2026, 6, 8),
            title: 'By the sea',
          ),
        );
        final found = await database
            .customSelect(
              "SELECT * FROM entries_fts WHERE entries_fts MATCH 'sea'",
            )
            .get();
        expect(found.single.data['title'], 'By the sea');
        await database.close();
      },
    );

    test('is upgraded only once', () async {
      await (await open()).close();
      final before = meta();
      await (await open()).close();

      expect(meta(), before);
      expect(version(), 2);
    });

    test('is as it was when the upgrade fails halfway', () async {
      // In the way of one of the last things that the upgrade makes.
      raw((database) => database.execute('CREATE TABLE outbox_by_record (a)'));
      final before = names();

      await expectLater(open(), throwsA(isA<JournalUnavailable>()));
      expect(version(), 1);
      expect(names(), before);
      expect(meta(), _m1Rows);

      raw((database) => database.execute('DROP TABLE outbox_by_record'));
      await (await open()).close();
      expect(version(), 2);
      expect(meta(), containsPair('biometrics_declined', 'yes'));
    });

    test('is left alone when it is from a newer version', () async {
      raw((database) => database.userVersion = 99);
      final before = names();

      await expectLater(
        open(),
        throwsA(isA<JournalTooNew>().having((e) => e.version, 'version', 99)),
      );
      expect(version(), 99);
      expect(names(), before);
      expect(meta(), _m1Rows);
    });
  });

  test('the version number is written together with the tables', () async {
    // Drift writes it too, but only later. Without migrations of its own it
    // doesn't, which leaves what would be there if the app stopped in between.
    for (final from in [0, 1]) {
      final raw = sqlite3.openInMemory();
      if (from == 1) raw.execute(_m1Schema);
      final database = JournalDatabase(
        NativeDatabase.opened(raw, enableMigrations: false),
      );
      final strategy = database.migration;
      final migrator = Migrator(database);

      if (from == 0) {
        await strategy.onCreate(migrator);
      } else {
        await strategy.onUpgrade(migrator, from, database.schemaVersion);
      }
      expect(raw.userVersion, database.schemaVersion, reason: 'from $from');
      expect(await database.readMeta('device_id'), _uuid4);
      await database.close();
    }
  });
}
