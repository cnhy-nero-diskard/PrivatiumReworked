import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_filter.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/widgets/calendar_bar.dart';
import 'package:privatium/widgets/dates.dart';
import 'package:privatium/widgets/entry_tile.dart';

import '../support/big_journal.dart';
import '../support/journal_app.dart';
import '../support/test_vault.dart';

const _computers = TargetPlatformVariant({
  TargetPlatform.macOS,
  TargetPlatform.windows,
});

Finder get _bar => find.byType(CalendarBar);
Finder get _heading => find.byType(DayHeading);

/// The buttons on the headings of the months.
Finder get _findDay => find.byTooltip(RegExp('^Find a day in '));

/// The button of a day in the week, by how the reader hears it.
Finder _day(String label) => find.bySemanticsLabel(label);

extension on WidgetTester {
  List<String> get titles => [
    for (final tile in widgetList<EntryTile>(find.byType(EntryTile)))
      tile.entry.title.replaceAll(RegExp('[\x02\x03]'), ''),
  ];

  Future<void> seeTitles(List<String> wanted) async {
    await until(() => '$titles' == '$wanted', reason: 'to see only $wanted');
    await pumpAndSettle();
  }

  Future<void> chooseDay(String label) async {
    await see(_day(label));
    await choose(_day(label));
  }

  /// Picks a date in the dialog, as someone who types it.
  Future<void> pickDate(Day day) async {
    await choose(find.byTooltip('Pick a date'));
    await choose(find.byTooltip('Switch to input'));
    await enterText(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.byType(EditableText),
      ),
      '${day.month}/${day.day}/${day.year}',
    );
    await choose(find.text('OK'));
  }

  ScrollPosition get position =>
      Scrollable.of(element(find.byType(EntryTile).first)).position;

  /// The rows in view, with their places on the screen.
  Map<String, Rect> get rows => {
    for (final tile in widgetList<EntryTile>(find.byType(EntryTile)))
      tile.entry.id: getRect(find.byWidget(tile)),
  };
}

/// Entries around the end of August 2026, which ends on a Monday. All of them are
/// in view, also below the calendar.
Future<TestVault> _openFew(WidgetTester tester) async {
  final test = await openJournal(tester, const {}, (journal) async {
    final travel = await journal.createFolder(name: 'Travel', color: 1);
    for (final (title, day, kind, folder) in [
      ('Harbour', const Day(2026, 9, 1), EntryKind.entry, travel),
      ('Call home', const Day(2026, 9, 1), EntryKind.quickNote, null),
      ('Harvest', const Day(2026, 8, 31), EntryKind.entry, null),
      ('Packing', const Day(2026, 8, 30), EntryKind.entry, travel),
      ('Heat', const Day(2026, 7, 14), EntryKind.entry, null),
    ]) {
      await journal.saveEntry(
        title,
        EntryContent(kind: kind, day: day, title: title, folderId: folder),
      );
    }
  }, 5);
  tester.view.physicalSize = const Size(400, 1300);
  await tester.pumpAndSettle();
  return test;
}

void main() {
  testWidgets(
    'a month leads to its last days, with those that have something',
    (tester) async {
      await _openFew(tester);
      expect(_bar, findsNothing);
      await tester.choose(find.byTooltip('Find a day in August 2026'));
      expect(find.text('Aug 30 – Sep 5, 2026'), findsOneWidget);
      // Each says how many it has, and one without any says that.
      await tester.see(_day('Sunday, August 30, 2026, 1 entry'));
      expect(_day('Monday, August 31, 2026, 1 entry'), findsOneWidget);
      expect(_day('Tuesday, September 1, 2026, 2 entries'), findsOneWidget);
      expect(_day('Wednesday, September 2, 2026, No entries'), findsOneWidget);
      expect(
        tester.getSemantics(_day('Sunday, August 30, 2026, 1 entry')),
        isSemantics(isButton: true, isSelected: false, hasTapAction: true),
      );
      // The list stays while someone looks for a day.
      expect(tester.titles, hasLength(5));

      await tester.choose(find.byTooltip('Week before'));
      expect(find.text('Aug 23 – Aug 29, 2026'), findsOneWidget);
      await tester.see(_day('Saturday, August 29, 2026, No entries'));
      await tester.choose(find.byTooltip('Week after'));
      await tester.choose(find.byTooltip('Week after'));
      expect(find.text('Sep 6 – Sep 12, 2026'), findsOneWidget);

      // Another month does the same while it is open.
      await tester.choose(find.byTooltip('Find a day in July 2026'));
      await tester.see(_day('Tuesday, July 14, 2026, 1 entry'));
      await tester.choose(find.byTooltip('Close calendar'));
      expect(_bar, findsNothing);
      expect(tester.titles, hasLength(5));
    },
  );

  testWidgets('a day has what is on it, and leads to the next', (tester) async {
    await _openFew(tester);
    await tester.choose(_findDay.first);
    await tester.chooseDay('Tuesday, September 1, 2026, 2 entries');
    // Until the day is read, no count is said.
    expect(find.text('No entries'), findsNothing);
    expect(find.text('2 entries'), findsNothing);
    await tester.seeTitles(['Call home', 'Harbour']);
    expect(find.text('Tuesday, September 1, 2026'), findsOneWidget);
    expect(find.text('2 entries'), findsOneWidget);
    expect(
      tester.getSemantics(_day('Tuesday, September 1, 2026, 2 entries')),
      isSemantics(isButton: true, isSelected: true),
    );
    // Its month would only have a part of what is in there.
    expect(find.text('September 2026'), findsNothing);

    await tester.chooseDay('Monday, August 31, 2026, 1 entry');
    // Again, until Monday is read: nothing is said, not even Tuesday's.
    expect(find.text('No entries'), findsNothing);
    expect(find.text('1 entry'), findsNothing);
    expect(find.text('2 entries'), findsNothing);
    await tester.seeTitles(['Harvest']);
    // An entry is opened from here like from anywhere else.
    await tester.openEntry('Harvest');
    await tester.goBack();
    expect(tester.titles, ['Harvest']);
    expect(find.text('Monday, August 31, 2026'), findsOneWidget);

    // The chosen one again takes it away, as with a filter.
    await tester.chooseDay('Monday, August 31, 2026, 1 entry');
    expect(tester.titles, hasLength(5));
    expect(_heading, findsNothing);
    expect(_bar, findsOneWidget);
  });

  testWidgets('a failed read on a chosen day is not called empty', (
    tester,
  ) async {
    final test = await _openFew(tester);
    await tester.choose(_findDay.first);
    await tester.finish(
      () => test.database.customStatement('UPDATE entries SET mood = 9'),
    );
    await tester.pickDate(const Day(2026, 9, 1));
    await tester.see(find.text("Your entries can't be read right now"));
    expect(find.text('No entries'), findsNothing);
    expect(find.text('0 entries'), findsNothing);
  }, variant: _computers);

  testWidgets('a day with nothing on it says so, and leads back', (
    tester,
  ) async {
    await _openFew(tester);
    await tester.choose(_findDay.first);
    await tester.chooseDay('Thursday, September 3, 2026, No entries');
    await tester.see(find.text('Nothing on Sep 3, 2026'));
    expect(find.text('Thursday, September 3, 2026'), findsOneWidget);
    expect(
      find.text('No entry and no quick note is about that day.'),
      findsOneWidget,
    );
    expect(find.text('Show everything'), findsNothing);
    await tester.choose(find.text('Back to all entries'));
    expect(tester.titles, hasLength(5));
  });

  testWidgets('a date that was never scrolled to is found, and the list is as '
      'it was after that', (tester) async {
    final test = await TestVault.withJournal(tester);
    await tester.finish(() => fillJournal(test.database, count: 450));
    final all = await tester.finish(
      () => test.journal.watchEntries(const EntryFilter(), limit: 1000).first,
    );
    await tester.pumpApp(test);
    await tester.see(find.byType(EntryTile));
    // As far down as twice what is read at first.
    final position = tester.position;
    await tester.until(() {
      if (position.pixels < 14000) {
        position.jumpTo(
          (position.pixels + 700).clamp(0, position.maxScrollExtent),
        );
      }
      return position.pixels >= 14000;
    }, reason: 'to be far down');
    await tester.pumpAndSettle();
    final place = position.pixels;
    final before = tester.rows;

    // The heading of this month is still in view, at the top.
    await tester.choose(_findDay.hitTestable().first);
    expect(position.pixels, place);
    final day = all.last.entryDate;
    await tester.pickDate(day);
    await tester.see(find.byType(EntryTile));
    expect(
      [
        for (final tile in tester.widgetList<EntryTile>(find.byType(EntryTile)))
          tile.entry.id,
      ],
      [
        for (final EntryListItem(:id, :entryDate) in all)
          if (entryDate == day) id,
      ],
    );
    final context = tester.element(_heading);
    expect(find.text(fullDayText(context, day)), findsOneWidget);
    // The week went along with it.
    final week = weekOf(context, day);
    expect(find.text(daysText(context, week, week.plus(6))), findsOneWidget);

    await tester.choose(find.text('Back to all entries'));
    expect(position.pixels, place);
    await tester.choose(find.byTooltip('Close calendar'));
    expect(position.pixels, place);
    expect(tester.rows, before);
  });

  testWidgets('every day starts at its top', (tester) async {
    const days = [Day(2026, 9, 1), Day(2026, 9, 2)];
    final test = await TestVault.withJournal(tester);
    await tester.finish(() async {
      for (final day in days) {
        for (var number = 0; number < 30; number++) {
          await test.journal.saveEntry(
            '$day $number',
            EntryContent(kind: EntryKind.entry, day: day, title: '$number'),
          );
        }
      }
    });
    await tester.pumpApp(test);
    await tester.see(find.byType(EntryTile));
    await tester.choose(_findDay.hitTestable().first);
    for (final label in ['Tuesday, September 1', 'Wednesday, September 2']) {
      await tester.chooseDay('$label, 2026, 30 entries');
      await tester.see(find.text('29'));
      await tester.pumpAndSettle();
      expect(tester.position.pixels, 0);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(tester.position.pixels, greaterThan(300));
    }
  });

  testWidgets('the search and the filters still count, and stay', (
    tester,
  ) async {
    await _openFew(tester);
    await tester.choose(find.byTooltip('Search'));
    tester.testTextInput.enterText('ha');
    await tester.seeTitles(['Harbour', 'Harvest']);
    await tester.choose(find.byTooltip('Find a day in September 2026'));
    await tester.see(_day('Sunday, August 30, 2026, No entries'));
    await tester.chooseDay('Tuesday, September 1, 2026, 1 entry');
    await tester.seeTitles(['Harbour']);
    expect(find.text('Back to results'), findsOneWidget);

    // Whatever changes meanwhile, it is about the same day.
    for (final words in ['h', 'ho', 'home', 'harv']) {
      tester.testTextInput.enterText(words);
      await tester.pump();
    }
    await tester.see(find.text('Nothing on Sep 1, 2026'));
    expect(
      find.text('Nothing of that day gets through the search and the filters.'),
      findsOneWidget,
    );
    await tester.see(_day('Tuesday, September 1, 2026, No entries'));
    expect(_day('Monday, August 31, 2026, 1 entry'), findsOneWidget);
    tester.testTextInput.enterText('ha');
    await tester.seeTitles(['Harbour']);

    await tester.choose(find.byTooltip('Filter'));
    await tester.see(find.text('Show 1 entry'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Travel'));
    await tester.pumpAndSettle();
    await tester.choose(find.text('Show 1 entry'));
    await tester.see(_day('Monday, August 31, 2026, No entries'));

    await tester.choose(find.text('Back to results'));
    expect(tester.titles, ['Harbour']);
    expect(find.text('ha'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Travel'), findsOneWidget);
  });

  testWidgets('Back leaves the search, then the day, and then the calendar', (
    tester,
  ) async {
    await _openFew(tester);
    await tester.choose(_findDay.first);
    await tester.chooseDay('Tuesday, September 1, 2026, 2 entries');
    await tester.seeTitles(['Call home', 'Harbour']);
    await tester.choose(find.byTooltip('Search'));
    tester.testTextInput.enterText('call');
    await tester.seeTitles(['Call home']);

    await tester.binding.handlePopRoute();
    await tester.seeTitles(['Call home', 'Harbour']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_heading, findsNothing);
    expect(tester.titles, hasLength(5));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_bar, findsNothing);
  });

  testWidgets('every day is large enough to tap, and can be read', (
    tester,
  ) async {
    await _openFew(tester);
    await tester.choose(find.text('Not now'));
    await tester.choose(_findDay.first);
    await tester.chooseDay('Tuesday, September 1, 2026, 2 entries');
    for (final guideline in [
      androidTapTargetGuideline,
      labeledTapTargetGuideline,
      textContrastGuideline,
    ]) {
      await expectLater(tester, meetsGuideline(guideline));
    }
  });

  for (final (name, size, keyboard, platform) in [
    ('a small phone', const Size(320, 568), 0.0, TargetPlatform.android),
    ('a phone on its side', const Size(568, 320), 0.0, TargetPlatform.android),
    (
      'a phone on its side with the keyboard',
      const Size(740, 360),
      200.0,
      TargetPlatform.android,
    ),
    ('a small window', const Size(360, 400), 0.0, TargetPlatform.macOS),
  ]) {
    testWidgets('large text fits on $name', (tester) async {
      await _openFew(tester);
      // Anything that doesn't fit is an error.
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        _findDay.hitTestable(),
        find.byType(CustomScrollView),
        const Offset(0, -40),
      );
      await tester.choose(_findDay.hitTestable().first);
      final day = _day('Tuesday, September 1, 2026, 2 entries');
      await tester.see(day);
      await tester.scrollAndTap(day);
      await tester.see(_heading);
      await tester.pumpAndSettle();
      if (keyboard > 0) {
        await tester.choose(find.byTooltip('Search'));
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await tester.pumpAndSettle();
      }
      // There is always some of the list, and a way back.
      expect(
        tester.getSize(find.byType(CustomScrollView)).height,
        greaterThan(30),
      );
      await tester.scrollAndTap(find.text('Back to all entries'));
      await tester.pumpAndSettle();
      expect(_heading, findsNothing);
    }, variant: TargetPlatformVariant.only(platform));
  }

  for (final (name, size, textScale) in [
    ('on its side', const Size(740, 360), 1.0),
    ('in large text', const Size(360, 640), 1.6),
  ]) {
    testWidgets('the way back from a day is in view on a phone $name', (
      tester,
    ) async {
      await _openFew(tester);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        _findDay.hitTestable(),
        find.byType(CustomScrollView),
        const Offset(0, -40),
      );
      await tester.choose(_findDay.hitTestable().first);
      for (final day in ['Tuesday, September 1', 'Sunday, August 30']) {
        final button = find.bySemanticsLabel(RegExp('^$day'));
        await tester.see(button);
        await tester.scrollAndTap(button);
        await tester.see(find.text('$day, 2026'));
        await tester.pumpAndSettle();
        expect(find.text('$day, 2026').hitTestable(), findsOneWidget);
        expect(find.text('Back to all entries').hitTestable(), findsOneWidget);
      }
    });
  }

  testWidgets('the keys get to every day, and Escape leaves it', (
    tester,
  ) async {
    await _openFew(tester);
    await tester.resize(1000, 760);
    await tester.choose(_findDay.first);
    await tester.see(_day('Sunday, August 30, 2026, 1 entry'));

    /// The label of the button that has the focus.
    String? focused() {
      final node = primaryFocus?.context;
      return node == null ||
              node.findAncestorWidgetOfExactType<CalendarBar>() == null
          ? null
          : node.findAncestorWidgetOfExactType<Semantics>()?.properties.label;
    }

    final stops = <String?>[];
    for (var times = 0; times < 40; times++) {
      await tester.pressKey(LogicalKeyboardKey.tab);
      stops.add(focused());
      if (focused()?.startsWith('Tuesday') ?? false) break;
    }
    expect(stops.nonNulls, hasLength(3));
    await tester.pressKey(LogicalKeyboardKey.arrowLeft);
    expect(focused(), startsWith('Monday, August 31'));
    await tester.pressKey(LogicalKeyboardKey.enter);
    await tester.seeTitles(['Harvest']);
    await tester.pressKey(LogicalKeyboardKey.escape);
    expect(tester.titles, hasLength(5));
    expect(_bar, findsOneWidget);
    await tester.pressKey(LogicalKeyboardKey.escape);
    expect(_bar, findsNothing);
  }, variant: _computers);
}
