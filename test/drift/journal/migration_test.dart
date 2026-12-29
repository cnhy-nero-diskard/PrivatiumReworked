import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_filter.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/data/sqlcipher.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../support/big_journal.dart';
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

  group('an encrypted journal', () {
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

    // Drift's own check, above, leaves out what it takes for a part of the
    // search index, going by its name.
    Future<void> expectLikeNew() async {
      Map<Object?, Object?> schema() => raw(
        (database) => {
          for (final row in database.select('SELECT * FROM sqlite_master'))
            row['name']: row['sql'],
        },
      );
      final upgraded = schema();
      await file.delete();
      await (await open()).close();
      expect(upgraded, schema());
    }

    setUp(() async {
      folder = await Directory.systemTemp.createTemp('privatium_old_');
      file = File('${folder.path}/journal.db');
    });
    tearDown(() => folder.delete(recursive: true));

    group('from M1', () {
      setUp(() {
        raw((database) {
          database.execute(_m1Schema);
          for (final MapEntry(:key, :value) in _m1Rows.entries) {
            database.execute('INSERT INTO meta VALUES (?, ?)', [key, value]);
          }
          database.userVersion = 1;
        });
      });

      test('keeps all it had, and gets the new tables', () async {
        final database = await open();
        expect(await database.readMeta('auto_lock_minutes'), '15');
        await database.close();

        expect(version(), database.schemaVersion);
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

      test('is then the same as a new one, down to the last trigger', () async {
        await (await open()).close();
        await expectLikeNew();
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
        final database = await open();
        await database.close();
        final before = meta();
        await (await open()).close();

        expect(meta(), before);
        expect(version(), database.schemaVersion);
      });

      test('is as it was when the upgrade fails halfway', () async {
        // In the way of one of the last things that the upgrade makes.
        raw(
          (database) => database.execute('CREATE TABLE outbox_by_record (a)'),
        );
        final before = names();

        await expectLater(open(), throwsA(isA<JournalUnavailable>()));
        expect(version(), 1);
        expect(names(), before);
        expect(meta(), _m1Rows);

        raw((database) => database.execute('DROP TABLE outbox_by_record'));
        final database = await open();
        await database.close();
        expect(version(), database.schemaVersion);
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

    // M4 is the last one before there was sync.
    for (final (milestone, from) in [('M2', 2), ('M4', 3)]) {
      group('from $milestone', () {
        /// Everything in it that someone wrote, or that sync will need.
        Map<String, List<Map<String, Object?>>> contents() => raw(
          (database) => {
            for (final table in [
              'entries',
              'folders',
              'tags',
              'entry_tags',
              'sync_cursor',
              'outbox',
              'meta',
            ])
              table: [
                for (final row in database.select('SELECT * FROM $table'))
                  {...row},
              ],
          },
        );

        /// Whether it has all of [before], and nothing in the columns that are new.
        void expectKept(Map<String, List<Map<String, Object?>>> before) {
          final after = contents();
          for (final MapEntry(key: table, value: rows) in before.entries) {
            expect(after[table], [
              for (final (at, row) in rows.indexed)
                {
                  for (final column in after[table]![at].keys)
                    column: column == 'made_from' ? '[]' : null,
                  ...row,
                },
            ], reason: table);
          }
        }

        /// The titles of what search finds with [words].
        Future<List<String>> found(
          JournalDatabase database,
          String words,
        ) async {
          final entries = await Journal(database)
              .watchEntries(EntryFilter(words: words), limit: 1000)
              .first;
          return [
            for (final entry in entries)
              entry.title.replaceAll(RegExp('[\x02\x03]'), ''),
          ];
        }

        setUp(() async {
          // The tables as they were made then, from their snapshot.
          final old = GeneratedHelper().databaseForVersion(
            NativeDatabase(file, setup: useKey(Uint8List.fromList(key))),
            from,
          );
          await fillJournal(old, count: 300);
          for (final (id, title, text, deleted) in [
            ('a', 'Piña colada', 'By the sea', null),
            ('b', '', '', 'when it was deleted'),
          ]) {
            await old.customStatement(
              'INSERT INTO entries (id, kind, entry_date, title, body_delta, '
              'body_text, tag_ids, created_at, updated_hlc, deleted_hlc, source, '
              "extras) VALUES (?, 'entry', '2026-12-26', ?, '[]', ?, "
              "'[\"tag1\"]', 0, '', ?, 'app', '{}')",
              [id, title, text, deleted],
            );
          }
          await old.customStatement(
            'INSERT INTO meta VALUES '
            "('device_id', '01234567-89ab-4cde-8f01-23456789abcd')",
          );
          await old.customStatement(
            'INSERT INTO outbox (record_type, record_id, payload, written_at) '
            "VALUES ('entry', 'a', '{}', 0)",
          );
          await old.close();
          expect(version(), from);
        });

        test('keeps all it had, and finds it', () async {
          final before = contents();
          final database = await open();
          for (final words in ['pina', 's', 'se', 'sea', 'by the sea']) {
            expect(
              await found(database, words),
              contains('Piña colada'),
              reason: words,
            );
          }
          // The index has what the entries say, no more and no less.
          await database.customStatement(
            'INSERT INTO entries_fts (entries_fts, rank) '
            "VALUES ('integrity-check', 1)",
          );
          await database.close();

          expect(version(), database.schemaVersion);
          expectKept(before);
        });

        test('goes on from there', () async {
          final database = await open();
          final journal = Journal(database);
          final content = (await journal.readEntry('a'))!.content;
          await journal.saveEntry('a', content.copyWith(title: 'Jazz'));
          await journal.saveEntry('c', content.copyWith(title: 'Quiz'));

          // No made-up word has these letters.
          expect(await found(database, 'j'), ['Jazz']);
          expect(await found(database, 'q'), ['Quiz']);
          expect(await found(database, 'colada'), isEmpty);
          await journal.deleteEntry('a');
          expect(await found(database, 'j'), isEmpty);
          await database.close();
        });

        test(
          'is then the same as a new one, down to the last trigger',
          () async {
            await (await open()).close();
            await expectLikeNew();
          },
        );

        test('is as it was when there is no room for the upgrade', () async {
          // Leaves no space in the file that the upgrade could use.
          raw(
            (database) => database
              ..execute(
                "INSERT INTO entries_fts (entries_fts) VALUES ('optimize')",
              )
              ..execute('VACUUM'),
          );
          final (namesBefore, before) = (names(), contents());
          final pages = raw(
            (database) => database.select('PRAGMA page_count').single.values,
          );
          // Enough for all but the step that fills the search index.
          final room = (pages.single! as int) + 20;
          final full = JournalDatabase(
            NativeDatabase(
              file,
              setup: (database) {
                useKey(Uint8List.fromList(key))(database);
                database.execute('PRAGMA max_page_count = $room');
              },
            ),
          );
          await expectLater(
            full.readMeta('device_id'),
            throwsA(isA<JournalUnavailable>()),
          );
          await full.close();

          expect(version(), from);
          expect(names(), namesBefore);
          expect(contents(), before);

          final database = await open();
          expect(await found(database, 'pina'), ['Piña colada']);
          await database.close();
          expect(version(), database.schemaVersion);
        }, skip: from > 2 ? 'It takes next to none from there' : false);
      });
    }
  });

  test('the version number is written together with the tables', () async {
    // Drift writes it too, but only later. Without migrations of its own it
    // doesn't, which leaves what would be there if the app stopped in between.
    for (final from in [0, ...GeneratedHelper.versions]) {
      final raw = sqlite3.openInMemory();
      if (from > 0) {
        final old = GeneratedHelper().databaseForVersion(
          NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
          from,
        );
        await old.customStatement(
          "INSERT INTO meta VALUES ('note', 'from before')",
        );
        await old.close();
      }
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
      expect(
        await database.readMeta('note'),
        from == 0 ? isNull : 'from before',
      );
      expect(
        await database.readMeta('device_id'),
        from < 2 ? _uuid4 : isNull,
        reason: 'from $from',
      );
      await database.close();
    }
  });
}
