import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_browser.dart';
import 'package:privatium/data/entry_filter.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';

import '../support/big_journal.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late JournalDatabase database;
  late Journal journal;

  setUp(() {
    database = JournalDatabase(NativeDatabase.memory());
    journal = Journal(database);
  });
  tearDown(() => database.close());

  Future<void> save(
    String id, {
    Day day = const Day(2026, 12, 26),
    String? folderId,
    List<String> tagIds = const [],
  }) => journal.saveEntry(
    id,
    EntryContent(
      kind: EntryKind.entry,
      day: day,
      title: id,
      folderId: folderId,
      tagIds: tagIds,
    ),
  );

  EntryBrowser browse() {
    final browser = EntryBrowser(journal);
    addTearDown(browser.dispose);
    return browser;
  }

  /// The ids in [browser], by month.
  Map<String, List<String>> ids(EntryBrowser browser) => {
    for (final (:day, :size, :entries) in browser.months!)
      '${day.year}-${day.month}, $size': [for (final each in entries) each.id],
  };

  int count(EntryBrowser browser) =>
      browser.months!.fold(0, (sum, month) => sum + month.entries.length);

  test('has the entries by month, and follows every change', () async {
    await save('christmas', day: const Day(2026, 12, 25));
    await save('winter', day: const Day(2026, 12, 21));
    await save('last december', day: const Day(2025, 12, 31));
    final browser = browse();
    expect(browser.months, isNull);
    await pumpEventQueue();

    expect(ids(browser), {
      '2026-12, 2': ['christmas', 'winter'],
      '2025-12, 1': ['last december'],
    });
    expect(browser.total, 3);

    await save('november', day: const Day(2026, 11, 1));
    await journal.deleteEntry('last december');
    await pumpEventQueue();
    expect(ids(browser), {
      '2026-12, 2': ['christmas', 'winter'],
      '2026-11, 1': ['november'],
    });

    for (final id in ['christmas', 'winter', 'november']) {
      await journal.deleteEntry(id);
    }
    await pumpEventQueue();
    expect(browser.months, isEmpty);
    expect(browser.total, 0);
  });

  test('reads on when asked, and only then', () async {
    await fillJournal(database, count: 250);
    final browser = browse();
    await pumpEventQueue();
    expect(count(browser), 100);
    expect(browser.total, 250);

    // As someone who scrolls asks again and again.
    for (var times = 0; times < 5; times++) {
      browser.more();
    }
    expect(count(browser), 100);
    await pumpEventQueue();
    expect(count(browser), 200);

    browser.more();
    await pumpEventQueue();
    expect(count(browser), 250);

    var heard = 0;
    browser
      ..addListener(() => heard++)
      ..more();
    await pumpEventQueue();
    expect(heard, 0, reason: 'there are no more');

    // The sizes were right from the start.
    for (final (:day, :size, :entries) in browser.months!) {
      expect(entries, hasLength(size), reason: '$day');
    }
  });

  test('shows the last filter until the next one is read', () async {
    await fillJournal(database, count: 250);
    final browser = browse();
    await pumpEventQueue();
    browser.more();
    await pumpEventQueue();

    const notes = EntryFilter(kind: EntryKind.quickNote);
    browser.filter = notes;
    expect(browser.filter, notes);
    expect(browser.shown, const EntryFilter());
    expect(count(browser), 200);
    // The list is still long, but it isn't the one to go on with.
    browser.more();

    await pumpEventQueue();
    expect(browser.shown, notes);
    expect(browser.total, allOf(greaterThan(10), lessThan(100)));
    expect(count(browser), browser.total);

    browser.filter = const EntryFilter();
    await pumpEventQueue();
    expect(count(browser), 100, reason: 'it starts from the top again');
  });

  test('ends up with the last of several filters', () async {
    await fillJournal(database, count: 50);
    final browser = browse();
    for (final words in ['t', 'th', 'thx', 'th']) {
      browser.filter = browser.filter.copyWith(words: words);
    }
    await pumpEventQueue();

    expect(browser.shown.words, 'th');
    final found = await journal.watchEntries(browser.shown, limit: 100).first;
    expect(browser.total, found.length);
    expect(browser.total, isPositive);
  });

  test('takes a folder and tags out of the filter when they go', () async {
    final folder = await journal.createFolder(name: 'Travel', color: 1);
    final sea = await journal.tagNamed('sea');
    final wind = await journal.tagNamed('wind');
    await save('a', folderId: folder, tagIds: [sea, wind]);
    await save('b', tagIds: [sea]);
    final browser = browse()
      ..filter = EntryFilter(folderId: folder, tagIds: {sea, wind});
    await pumpEventQueue();
    expect(ids(browser).values, [
      ['a'],
    ]);
    expect(browser.folders.single.folder.name, 'Travel');
    expect([for (final each in browser.tags) each.tag.name], ['sea', 'wind']);

    await journal.deleteTag(wind);
    await pumpEventQueue();
    expect(browser.filter, EntryFilter(folderId: folder, tagIds: {sea}));

    await journal.deleteFolder(folder);
    await pumpEventQueue();
    expect(browser.filter, EntryFilter(tagIds: {sea}));
    expect(ids(browser).values, [
      ['b', 'a'],
    ]);
    expect(browser.folders, isEmpty);
  });

  group('when an entry is damaged', () {
    /// Gives the one that is [place]th in the list a mood that there isn't.
    Future<void> damage(int place) => database.customStatement(
      'UPDATE entries SET mood = 9 WHERE local_id = '
      '(SELECT local_id FROM entries ORDER BY entry_date DESC, '
      'entry_time DESC, created_at DESC LIMIT 1 OFFSET $place)',
    );

    test('further down, what is above it stays', () async {
      await fillJournal(database, count: 250);
      await damage(150);
      final browser = browse();
      await pumpEventQueue();
      expect(browser.failure, isNull);

      browser.more();
      await pumpEventQueue();
      expect(browser.failure?.$1, isA<JournalUnreadable>());
      expect(count(browser), 100);
      expect(browser.total, 250);

      // It doesn't try again and again.
      var heard = 0;
      browser
        ..addListener(() => heard++)
        ..more();
      await pumpEventQueue();
      expect(heard, 0);

      // Only when asked to, which may help if it was something else.
      browser.tryAgain();
      await pumpEventQueue();
      expect(browser.failure, isNotNull);
      expect(count(browser), 100);
      await database.customStatement('UPDATE entries SET mood = NULL');
      browser.tryAgain();
      await pumpEventQueue();
      expect(browser.failure, isNull);
      expect(count(browser), 200);
    });

    test('at the top, there is nothing to see until it is not', () async {
      await fillJournal(database, count: 20);
      await damage(3);
      final browser = browse();
      await pumpEventQueue();
      expect(browser.failure?.$1, isA<JournalUnreadable>());
      expect(browser.months, isEmpty);

      const notes = EntryFilter(kind: EntryKind.quickNote);
      await database.customStatement(
        "UPDATE entries SET kind = 'entry' WHERE mood = 9",
      );
      browser.filter = notes;
      await pumpEventQueue();
      expect(browser.failure, isNull);
      expect(browser.months, isNotEmpty);

      browser.filter = const EntryFilter();
      await pumpEventQueue();
      expect(browser.failure, isNotNull);
      expect(browser.months, isEmpty, reason: 'those were only the notes');
    });
  });
}
