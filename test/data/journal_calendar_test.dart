import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_browser.dart';
import 'package:privatium/data/entry_filter.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_calendar.dart';
import 'package:privatium/data/journal_database.dart';

import '../support/big_journal.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late JournalDatabase database;
  late Journal journal;
  late EntryBrowser browser;
  late JournalCalendar calendar;

  setUp(() {
    database = JournalDatabase(NativeDatabase.memory());
    journal = Journal(database);
  });
  tearDown(() => database.close());

  void open() {
    browser = EntryBrowser(journal);
    addTearDown(browser.dispose);
    calendar = JournalCalendar(journal, browser);
    addTearDown(calendar.dispose);
  }

  Future<void> save(
    String title,
    Day day, {
    EntryKind kind = EntryKind.entry,
    String? folderId,
  }) => journal.saveEntry(
    title,
    EntryContent(kind: kind, day: day, title: title, folderId: folderId),
  );

  List<String> titles(EntryResults? results) => [
    for (final entry in results!.entries)
      entry.title.replaceAll(RegExp('[\x02\x03]'), ''),
  ];

  const sunday = Day(2026, 8, 30);
  const tuesday = Day(2026, 9, 1);
  const saturday = Day(2026, 9, 5);

  /// Some entries around the end of August 2026.
  Future<void> fillWeek() async {
    await save('saturday before', sunday.previous);
    await save('sunday', sunday);
    await save('tuesday', tuesday);
    await save('tuesday note', tuesday, kind: EntryKind.quickNote);
    await save('saturday', saturday);
    await save('sunday after', saturday.next);
  }

  test('has the days of one week, also when that is in two months', () async {
    await fillWeek();
    open();
    expect(calendar.week, isNull);
    calendar.show(sunday);
    expect(calendar.week, sunday);
    expect(calendar.sizes, isNull, reason: 'it is still being read');
    await pumpEventQueue();
    expect(calendar.sizes, {sunday: 1, tuesday: 2, saturday: 1});

    calendar.show(sunday.plus(-7));
    expect(calendar.sizes, isNull, reason: 'that was another week');
    await pumpEventQueue();
    expect(calendar.sizes, {sunday.previous: 1});

    calendar.close();
    expect((calendar.week, calendar.sizes), (null, null));
  });

  test('follows every change, and the filter', () async {
    await fillWeek();
    open();
    calendar.show(sunday);
    await pumpEventQueue();
    await journal.deleteEntry('sunday');
    await pumpEventQueue();
    expect(calendar.sizes, {tuesday: 2, saturday: 1});

    browser.filter = const EntryFilter(kind: EntryKind.quickNote);
    expect(calendar.sizes, isNull, reason: 'that was without the filter');
    await pumpEventQueue();
    expect(calendar.sizes, {tuesday: 1});
  });

  test('ends up with the last of what is asked in a hurry', () async {
    await fillWeek();
    open();
    final seen = <Map<Day, int>?>{};
    calendar
      ..addListener(() => seen.add(calendar.sizes))
      ..show(sunday)
      ..choose(tuesday);
    for (final words in ['s', 'su', 'n', 'no', 'not']) {
      browser.filter = browser.filter.copyWith(words: words);
    }
    calendar
      ..show(sunday.plus(7))
      ..choose(saturday)
      ..show(sunday)
      ..choose(tuesday);
    await pumpEventQueue();
    expect(calendar.sizes, {tuesday: 1});
    expect(titles(calendar.results), ['tuesday note']);
    expect(titles(browser), ['tuesday note']);
    // Nothing of what was asked before ever got here.
    expect(seen.nonNulls, [
      {tuesday: 1},
    ]);
  });

  test('looks at one day, and leaves the list as it is', () async {
    await fillJournal(database, count: 450);
    open();
    await pumpEventQueue();
    browser.more();
    await pumpEventQueue();
    expect(browser.entries, hasLength(200));

    // Long before what has been read.
    final all = await journal.watchEntries(browser.filter, limit: 1000).first;
    final day = all.last.entryDate;
    expect(browser.entries.last.entryDate.compareTo(day), isPositive);
    calendar.choose(day);
    await pumpEventQueue();
    expect(
      [for (final entry in calendar.results!.entries) entry.id],
      [
        for (final entry in all)
          if (entry.entryDate == day) entry.id,
      ],
    );
    expect(browser.entries, hasLength(200));

    calendar.leaveDay();
    expect((calendar.day, calendar.results), (null, null));
    await pumpEventQueue();
    expect(browser.entries, hasLength(200));
    expect(browser.filter, const EntryFilter());
  });

  test('knows nothing about another day until that is read', () async {
    await fillWeek();
    open();
    // Not that there is nothing on it, and not what is on the one before.
    for (final day in [sunday.next, tuesday, saturday]) {
      calendar.choose(day);
      expect(calendar.results!.months, isNull);
      await pumpEventQueue();
      expect(calendar.results!.months, isNotNull);
    }
    expect(titles(calendar.results), ['saturday']);
  });

  test('has only what gets through the filter as well', () async {
    final folder = await journal.createFolder(name: 'Travel', color: 1);
    await save('at home', tuesday);
    await save('away', tuesday, folderId: folder);
    await save('back', saturday, folderId: folder);
    open();
    browser.filter = EntryFilter(folderId: folder);
    calendar.choose(tuesday);
    await pumpEventQueue();
    expect(titles(calendar.results), ['away']);

    // Also when that changes meanwhile.
    browser.filter = EntryFilter(folderId: folder, firstDay: saturday);
    await pumpEventQueue();
    expect(calendar.day, tuesday);
    expect(calendar.results!.months, isEmpty);
    expect(titles(browser), ['back']);

    browser.filter = EntryFilter(folderId: folder);
    await journal.deleteFolder(folder);
    await pumpEventQueue();
    expect(titles(calendar.results), unorderedEquals(['at home', 'away']));
  });
}
