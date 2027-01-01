import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_filter.dart';
import 'package:privatium/data/ids.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';

import '../support/big_journal.dart';

const _today = Day(2026, 12, 26);

EntryContent _entry(
  String title, {
  EntryKind kind = EntryKind.entry,
  Day day = _today,
  ClockTime? time,
  String text = '',
  Mood? mood,
  String? folderId,
  List<String> tagIds = const [],
}) => EntryContent(
  kind: kind,
  day: day,
  time: time,
  title: title,
  body: text.isEmpty
      ? EntryBody.empty
      : EntryBody(
          delta: jsonEncode([
            {'insert': '$text\n'},
          ]),
          text: text,
        ),
  mood: mood,
  folderId: folderId,
  tagIds: tagIds,
);

/// What was found, between brackets.
String _marked(String text) =>
    text.replaceAll('\x02', '[').replaceAll('\x03', ']');

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late JournalDatabase database;
  late Journal journal;
  late DateTime clock;

  setUp(() {
    database = JournalDatabase(NativeDatabase.memory());
    clock = DateTime.utc(2026, 12, 26, 13, 15);
    journal = Journal(database, now: () => clock);
  });
  tearDown(() => database.close());

  /// Each entry is a second younger than the one before it.
  Future<String> save(EntryContent content) async {
    clock = clock.add(const Duration(seconds: 1));
    final id = newRecordId();
    await journal.saveEntry(id, content);
    return id;
  }

  Future<List<EntryListItem>> list(
    EntryFilter filter, {
    int limit = 100,
  }) async => await journal.watchEntries(filter, limit: limit).first;

  Future<List<String>> titles(EntryFilter filter, {int limit = 100}) async => [
    for (final entry in await list(filter, limit: limit)) _marked(entry.title),
  ];

  Future<Map<Day, int>> days(EntryFilter filter, Day first, Day last) =>
      journal.watchDays(filter, first: first, last: last).first;

  /// The titles that [words] find, without what is marked in them.
  Future<List<String>> found(String words) async => [
    for (final title in await titles(EntryFilter(words: words)))
      title.replaceAll(RegExp(r'[\[\]]'), ''),
  ];

  group('a filter', () {
    test('by kind', () async {
      await save(_entry('Tea'));
      await save(_entry('Buy tea', kind: EntryKind.quickNote));

      expect(await titles(const EntryFilter()), ['Buy tea', 'Tea']);
      expect(await titles(const EntryFilter(kind: EntryKind.entry)), ['Tea']);
      expect(await titles(const EntryFilter(kind: EntryKind.quickNote)), [
        'Buy tea',
      ]);
    });

    test('by folder', () async {
      final travel = await journal.createFolder(name: 'Travel', color: 1);
      final work = await journal.createFolder(name: 'Work', color: 1);
      await save(_entry('nowhere'));
      await save(_entry('at sea', folderId: travel));
      await save(_entry('at the office', folderId: work));

      expect(await titles(EntryFilter(folderId: travel)), ['at sea']);
      expect(await titles(const EntryFilter(folderId: 'no such')), isEmpty);
    });

    test('by tags, which an entry needs all of', () async {
      final sea = await journal.tagNamed('sea');
      final wind = await journal.tagNamed('wind');
      final rain = await journal.tagNamed('rain');
      await save(_entry('none'));
      await save(_entry('sea', tagIds: [sea]));
      await save(_entry('sea and wind', tagIds: [sea, wind]));
      await save(_entry('all three', tagIds: [rain, wind, sea]));

      expect(await titles(EntryFilter(tagIds: {sea})), [
        'all three',
        'sea and wind',
        'sea',
      ]);
      expect(await titles(EntryFilter(tagIds: {wind, sea})), [
        'all three',
        'sea and wind',
      ]);
      expect(await titles(EntryFilter(tagIds: {sea, rain})), ['all three']);
      expect(await titles(EntryFilter(tagIds: {sea, 'no such'})), isEmpty);
    });

    test('by moods, of which one is enough', () async {
      await save(_entry('none'));
      for (final mood in Mood.values) {
        await save(_entry(mood.name, mood: mood));
      }

      expect(await titles(const EntryFilter(moods: {Mood.sad})), ['sad']);
      expect(
        await titles(const EntryFilter(moods: {Mood.sad, Mood.veryHappy})),
        ['veryHappy', 'sad'],
      );
      expect(
        await titles(EntryFilter(moods: {...Mood.values})),
        hasLength(5),
        reason: 'an entry without one has none of them',
      );
    });

    test('by dates, the days themselves included', () async {
      for (final day in [
        const Day(2025, 12, 31),
        const Day(2026, 1, 1),
        const Day(2026, 1, 31),
        const Day(2026, 2, 1),
      ]) {
        await save(_entry('$day', day: day));
      }

      const first = Day(2026, 1, 1);
      const last = Day(2026, 1, 31);
      expect(await titles(const EntryFilter(firstDay: first, lastDay: last)), [
        '2026-01-31',
        '2026-01-01',
      ]);
      expect(await titles(const EntryFilter(firstDay: last)), [
        '2026-02-01',
        '2026-01-31',
      ]);
      expect(await titles(const EntryFilter(lastDay: first)), [
        '2026-01-01',
        '2025-12-31',
      ]);
      expect(await titles(const EntryFilter(firstDay: last, lastDay: last)), [
        '2026-01-31',
      ]);
    });

    test('never lets through what was deleted', () async {
      final tag = await journal.tagNamed('sea');
      final id = await save(_entry('Tea', text: 'Green', tagIds: [tag]));
      await journal.deleteEntry(id);

      for (final filter in [
        const EntryFilter(),
        const EntryFilter(words: 'green'),
        const EntryFilter(kind: EntryKind.entry),
        const EntryFilter(firstDay: _today),
        EntryFilter(tagIds: {tag}),
      ]) {
        expect(await list(filter), isEmpty);
      }
    });

    // Every mix of them, next to the same rules written out the plain way.
    test('goes together with any other', () async {
      final random = Random(3);
      T? maybe<T>(T Function() value) => random.nextBool() ? value() : null;
      T one<T>(List<T> choices) => choices[random.nextInt(choices.length)];
      Set<T> some<T>(List<T> choices) => {
        for (final each in choices)
          if (random.nextInt(choices.length) == 0) each,
      };
      Day someDay() =>
          Day(2025 + random.nextInt(2), 1 + random.nextInt(12), one([1, 15]));

      const words = ['sea', 'season', 'salt', 'wind', 'winter', 'tea'];
      final folders = [
        for (final name in ['a', 'b'])
          await journal.createFolder(name: name, color: 1),
      ];
      final tags = [
        for (final name in ['x', 'y', 'z']) await journal.tagNamed(name),
      ];
      final entries = <(String, DateTime, EntryContent)>[];
      for (var count = 0; count < 200; count++) {
        final content = _entry(
          [for (var i = random.nextInt(3); i >= 0; i--) one(words)].join(' '),
          text: [for (var i = random.nextInt(4); i > 0; i--) one(words)]
              .join(', '),
          kind: one(EntryKind.values),
          day: someDay(),
          time: maybe(() => ClockTime(random.nextInt(3), 0)),
          mood: maybe(() => one(Mood.values)),
          folderId: maybe(() => one(folders)),
          tagIds: [
            ...{...some(tags), ...some(tags)},
          ],
        );
        final id = await save(content);
        entries.add((id, clock, content));
      }
      entries.sort((a, b) {
        String place((String, DateTime, EntryContent) entry) =>
            '${entry.$3.day} ${'${entry.$3.time ?? ''}'.padRight(5)} '
            '${entry.$2}';
        return place(b).compareTo(place(a));
      });

      bool fits(EntryContent entry, EntryFilter filter) {
        final said = '${entry.title}, ${entry.body.text}'.split(RegExp('[ ,]'));
        return (filter.kind ?? entry.kind) == entry.kind &&
            (filter.folderId ?? entry.folderId) == entry.folderId &&
            entry.tagIds.toSet().containsAll(filter.tagIds) &&
            (filter.moods.isEmpty || filter.moods.contains(entry.mood)) &&
            (filter.firstDay ?? entry.day).compareTo(entry.day) <= 0 &&
            (filter.lastDay ?? entry.day).compareTo(entry.day) >= 0 &&
            filter.words
                .split(' ')
                .every((word) => said.any((each) => each.startsWith(word)));
      }

      var found = 0;
      var foundDays = 0;
      for (var tries = 0; tries < 500; tries++) {
        final filter = EntryFilter(
          words: maybe(() => one(['s', 'sea', 'wi te', 'salt tea se'])) ?? '',
          kind: maybe(() => one(EntryKind.values)),
          folderId: maybe(() => one(folders)),
          tagIds: some(tags),
          moods: some(Mood.values),
          firstDay: maybe(someDay),
          lastDay: maybe(someDay),
        );
        final limit = one([1, 5, 1000]);
        final expected = [
          for (final (id, _, content) in entries)
            if (fits(content, filter)) (id, content),
        ];
        final months = <String, int>{};
        for (final (_, content) in expected) {
          final month = '${content.day}'.substring(0, 7);
          months[month] = (months[month] ?? 0) + 1;
        }

        final listed = await list(filter, limit: limit);
        expect(
          [
            for (final item in listed)
              (item.id, item.entryDate, item.monthSize, item.total),
          ],
          [
            for (final (id, content) in expected.take(limit))
              (
                id,
                content.day,
                months['${content.day}'.substring(0, 7)],
                expected.length,
              ),
          ],
        );
        found += listed.length;

        // The calendar goes by the same rules, for the days that it shows.
        final [first, last] = [someDay(), someDay()]..sort();
        final sizes = <Day, int>{};
        for (final (_, EntryContent(:day)) in expected) {
          if (day.compareTo(first) < 0 || day.compareTo(last) > 0) continue;
          sizes[day] = (sizes[day] ?? 0) + 1;
        }
        expect(await days(filter, first, last), sizes);
        foundDays += sizes.length;
      }
      expect(found, greaterThan(500), reason: 'most of them find something');
      expect(foundDays, greaterThan(500));
    });
  });

  group('the days with something on them', () {
    test('are found by the very same rules as the list', () {
      final queries = File('lib/data/journal.drift').readAsStringSync();
      String rules(String after, String before) {
        final start = queries.indexOf(after) + after.length;
        return queries
            .substring(start, queries.indexOf(before, start))
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
      }

      final list = rules('FROM entries AS entry\n  WHERE', '),\nmonths AS');
      expect(list, startsWith('entry.deleted_hlc IS NULL AND'));
      expect(
        rules('BETWEEN :from AND :until\n  AND', 'GROUP BY entry.entry_date;'),
        list,
      );
    });

    test('are as many as asked for, however far down the list', () async {
      await fillJournal(database, count: 400);
      final all = await list(const EntryFilter(), limit: 1000);
      for (final filter in [
        const EntryFilter(),
        const EntryFilter(kind: EntryKind.quickNote),
        const EntryFilter(words: 't', folderId: 'folder1'),
        const EntryFilter(tagIds: {'tag1'}),
      ]) {
        final matching = await list(filter, limit: 1000);
        // Past the first 100, which is all that the list reads by itself.
        for (final first in [all[150].entryDate, all.last.entryDate]) {
          final last = Day.of(
            DateTime(first.year, first.month, first.day + 27),
          );
          final sizes = <Day, int>{};
          for (final EntryListItem(entryDate: day) in matching) {
            if (day.compareTo(first) < 0 || day.compareTo(last) > 0) continue;
            sizes[day] = (sizes[day] ?? 0) + 1;
          }
          expect(await days(filter, first, last), sizes, reason: '$first');
        }
      }
    });

    test(
      'include the first and the last, and only what is not deleted',
      () async {
        final days = [
          for (final day in [30, 31]) Day(2026, 8, day),
          const Day(2026, 9, 1),
        ];
        for (final day in days) {
          await save(_entry('$day', day: day));
        }
        await journal.deleteEntry(await save(_entry('gone', day: days.first)));
        Future<Map<Day, int>> between(Day first, Day last) => journal
            .watchDays(const EntryFilter(), first: first, last: last)
            .first;

        expect(await between(days.first, days.last), {
          for (final day in days) day: 1,
        });
        expect(await between(days[1], days[1]), {days[1]: 1});
        expect(await between(days.last.next, days.last.next), isEmpty);
      },
    );

    test('follow every change', () async {
      final seen = <Map<Day, int>>[];
      final watching = journal
          .watchDays(
            const EntryFilter(words: 'tea'),
            first: _today,
            last: _today.next,
          )
          .listen(seen.add);
      addTearDown(watching.cancel);
      await pumpEventQueue();
      final id = await save(_entry('Tea'));
      await pumpEventQueue();
      await journal.saveEntry(id, _entry('Tea', day: _today.next));
      await pumpEventQueue();
      await journal.saveEntry(id, _entry('Rum', day: _today.next));
      await pumpEventQueue();
      expect(seen, [
        <Day, int>{},
        {_today: 1},
        {_today.next: 1},
        <Day, int>{},
      ]);
    });
  });

  test('a list of only the newest says how many there are in all', () async {
    for (final month in [10, 11, 11, 11, 12, 12]) {
      await save(_entry('$month', day: Day(2026, month, 5)));
    }

    final newest = await list(const EntryFilter(), limit: 3);
    expect(
      [for (final entry in newest) (entry.title, entry.monthSize, entry.total)],
      [('12', 2, 6), ('12', 2, 6), ('11', 3, 6)],
    );
    expect(await list(const EntryFilter(), limit: 100), hasLength(6));
  });

  test('a filtered list follows every change', () async {
    final sea = await journal.tagNamed('sea');
    final seen = <List<String>>[];
    final watching = journal
        .watchEntries(EntryFilter(words: 'te', tagIds: {sea}), limit: 100)
        .map((all) => [for (final entry in all) _marked(entry.title)])
        .listen(seen.add);
    addTearDown(watching.cancel);
    await pumpEventQueue();

    final id = await save(_entry('Tea', tagIds: [sea]));
    await pumpEventQueue();
    await journal.saveEntry(id, _entry('Tennis', tagIds: [sea]));
    await pumpEventQueue();
    await journal.saveEntry(id, _entry('Rum', tagIds: [sea]));
    await pumpEventQueue();
    await journal.saveEntry(id, _entry('Tea', tagIds: [sea]));
    await pumpEventQueue();
    await journal.saveEntry(id, _entry('Tea'));
    await pumpEventQueue();

    expect(seen, [
      <String>[],
      ['[Tea]'],
      ['[Tennis]'],
      <String>[],
      ['[Tea]'],
      <String>[],
    ]);
  });

  group('search', () {
    test('needs every word, in the title or the text', () async {
      await save(_entry('Beach', text: 'Salt and wind'));
      await save(_entry('Office', text: 'Coffee and wind'));
      await save(_entry('Wind'));

      expect(await found('wind'), ['Wind', 'Office', 'Beach']);
      expect(await found('beach wind'), ['Beach']);
      expect(await found('wind beach'), ['Beach']);
      expect(await found('beach coffee'), isEmpty);
      expect(await found('rain'), isEmpty);
    });

    test('finds longer words by how they start', () async {
      await save(_entry('Swimming', text: 'By the lighthouse'));

      for (final words in ['s', 'swim', 'swimming', 'light', 'swi lig']) {
        expect(await found(words), ['Swimming'], reason: words);
      }
      expect(await found('house'), isEmpty);
      expect(await found('swims'), isEmpty);
    });

    test('ignores accents, capitals and what is around words', () async {
      await save(_entry('Piña colada', text: "Ở quê, don't ask (2026-12-26)."));

      for (final words in [
        'PINA',
        'piña',
        'o que',
        'ở quê',
        "don't",
        'don',
        '(ask)',
        '2026-12',
        '"colada"',
      ]) {
        expect(await found(words), ['Piña colada'], reason: words);
      }
    });

    test('takes whatever is typed for words, and never fails', () async {
      await save(_entry('Tea', text: 'title AND near'));

      for (final (words, finds) in [
        ('AND', true),
        ('tea AND near', true),
        ('tea OR rum', false),
        ('NOT tea', false),
        ('NEAR(', true),
        ('title:near', false),
        ('^tea', true),
        ('-tea', true),
        ('{title} : tea', true),
        ('tea*', true),
        (')tea(', true),
        ('"', true),
        ('"tea', true),
        ('tea"rum', false),
        ("'; DROP TABLE entries; --", false),
        ('te\x00a', true),
        ('te\x00b', false),
        ('%', true),
        ('tea ' * 5000, true),
        ('t' * 100000, false),
      ]) {
        expect(
          await found(words),
          finds ? ['Tea'] : isEmpty,
          reason: words.substring(0, min(30, words.length)),
        );
      }
    });

    test('shows and marks the part where the words are', () async {
      final long = 'and so on ' * 100;
      await save(_entry('A day', text: '${long}then the Lighthouse. $long'));
      await save(_entry('Lights out', text: long));
      await save(_entry('${long}lighter $long', kind: EntryKind.quickNote));

      final [note, title, text] = await list(const EntryFilter(words: 'light'));
      expect(_marked(note.title), contains('and so on [lighter] and so on'));
      expect(note.title, allOf(startsWith('…'), endsWith('…')));
      expect(note.excerpt, '');

      expect(_marked(title.title), '[Lights] out');
      expect(title.excerpt, startsWith('and so on and so on'));

      expect(_marked(text.title), 'A day');
      expect(_marked(text.excerpt), contains('then the [Lighthouse]. and so'));
      expect(text.excerpt.length, lessThan(200));
    });

    test('leaves a title as it is, if the words are elsewhere', () async {
      for (final title in ['🌊', '“Quoted” (twice)!', '', '  …  ']) {
        await save(_entry(title, text: 'tea'));
      }

      expect(await titles(const EntryFilter(words: 'tea')), [
        '  …  ',
        '',
        '“Quoted” (twice)!',
        '🌊',
      ]);
    });

    test('never shows more than a bit of a very long word', () async {
      await save(_entry('Code', text: 'x' * 1000000));

      final item = (await list(const EntryFilter(words: 'xx'))).single;
      expect(item.excerpt, hasLength(300));
    });

    test('marks nothing without words', () async {
      await save(_entry('Tea', text: 'Green'));

      for (final words in ['', ' ', '"', '🌊']) {
        final item = (await list(EntryFilter(words: words))).single;
        expect((item.title, item.excerpt), ('Tea', 'Green'), reason: words);
      }
    });
  });

  group('with 5,000 entries on disk', () {
    late Directory folder;
    late JournalDatabase database;
    late Journal journal;

    setUpAll(() async {
      folder = await Directory.systemTemp.createTemp('privatium_big_');
      database = await JournalDatabase.open(
        File('${folder.path}/journal.db'),
        key: Uint8List.fromList(List.generate(32, (i) => i * 7 % 256)),
      );
      journal = Journal(database);
      await fillJournal(database, count: 5000);
    });
    tearDownAll(() async {
      await database.close();
      await folder.delete(recursive: true);
    });

    /// How long it takes to get the list, from asking to having it. The fastest
    /// try counts, as other work on the computer only makes it slower.
    Future<Duration> time(EntryFilter filter, {int limit = 100}) async {
      final times = <Duration>[];
      for (var tries = 0; tries < 5; tries++) {
        final watch = Stopwatch()..start();
        // Drift would answer the same question from memory.
        await journal.watchEntries(filter, limit: limit + tries).first;
        times.add(watch.elapsed);
      }
      return (times..sort()).first;
    }

    // The plan's limit, which someone who types doesn't notice.
    const limit = Duration(milliseconds: 100);

    test('a search takes less than 100 ms, whatever is typed', () async {
      for (final words in [
        'the',
        's',
        'st',
        'sta',
        's t b',
        'a e i o u',
        'zzzz',
      ]) {
        expect(
          await time(EntryFilter(words: words)),
          lessThan(limit),
          reason: words,
        );
      }
    });

    test('so does one with every filter there is', () async {
      final filter = EntryFilter(
        words: 's t',
        kind: EntryKind.entry,
        folderId: 'folder1',
        tagIds: const {'tag1'},
        moods: {...Mood.values},
        firstDay: const Day(2000, 1, 1),
        lastDay: const Day(2027, 1, 1),
      );
      expect(await journal.watchEntries(filter, limit: 100).first, isNotEmpty);
      expect(await time(filter), lessThan(limit));
    });

    test('so do the days of the calendar', () async {
      for (final filter in [
        const EntryFilter(),
        const EntryFilter(words: 's'),
        EntryFilter(
          words: 's t',
          kind: EntryKind.entry,
          folderId: 'folder1',
          tagIds: const {'tag1'},
          moods: {...Mood.values},
          firstDay: const Day(2000, 1, 1),
          lastDay: const Day(2027, 1, 1),
        ),
      ]) {
        final times = <Duration>[];
        for (var tries = 0; tries < 5; tries++) {
          final watch = Stopwatch()..start();
          await journal
              .watchDays(
                filter,
                first: Day(2020 - tries, 3, 1),
                last: Day(2020 - tries, 3, 7),
              )
              .first;
          times.add(watch.elapsed);
        }
        expect((times..sort()).first, lessThan(limit), reason: filter.words);
      }
    });

    test('so does the list without a search, however far down', () async {
      expect(await time(const EntryFilter()), lessThan(limit));
      expect(
        await time(const EntryFilter(folderId: 'folder1')),
        lessThan(limit),
      );
      expect(
        await time(const EntryFilter(), limit: 10000),
        lessThan(limit * 2),
      );
    });
  });
}
