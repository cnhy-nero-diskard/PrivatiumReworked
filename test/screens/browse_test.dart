import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/app.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/widgets/biometrics.dart';
import 'package:privatium/widgets/dates.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/marked_text.dart';
import 'package:privatium/widgets/private_text_field.dart';

import '../support/big_journal.dart';
import '../support/journal_app.dart';
import '../support/test_vault.dart';

EntryContent _entry(String title, Day day, {String text = ''}) => EntryContent(
  kind: EntryKind.entry,
  day: day,
  title: title,
  body: text.isEmpty ? EntryBody.empty : plainText(text),
);

/// The app with [count] made-up entries in its journal.
Future<TestVault> _openBigJournal(
  WidgetTester tester, {
  required int count,
}) async {
  final test = await TestVault.withJournal(tester);
  await tester.runAsync(() => fillJournal(test.database, count: count));
  await tester.pumpApp(test);
  await tester.see(find.byType(EntryTile));
  return test;
}

extension on WidgetTester {
  /// The titles on screen, from top to bottom, without the marks of a search.
  List<String> get titles => [
    for (final tile in widgetList<EntryTile>(find.byType(EntryTile)))
      tile.entry.title.replaceAll(RegExp('[\x02\x03]'), ''),
  ];

  /// Closes the filters, once they say that they let [count] through.
  Future<void> show(String count) async {
    await see(find.text('Show $count'));
    await choose(find.text('Show $count'));
  }

  /// What the search marked, from top to bottom.
  List<String> get marked {
    final marked = <String>[];
    for (final text in widgetList<MarkedText>(find.byType(MarkedText))) {
      final parts = text.text.split(RegExp('[\x02\x03]'));
      marked.addAll([for (var i = 1; i < parts.length; i += 2) parts[i]]);
    }
    return marked;
  }

  /// How far the list is scrolled.
  ScrollPosition get position =>
      Scrollable.of(element(find.byType(EntryTile).first)).position;
}

void main() {
  group('the list', () {
    testWidgets('has a heading for every month, with its size', (tester) async {
      await openJournal(tester, {
        for (final entry in [
          _entry('one', const Day(2026, 12, 3)),
          _entry('two', const Day(2026, 12, 26)),
          _entry('three', const Day(2026, 11, 30)),
          _entry('four', const Day(2025, 12, 31)),
        ])
          entry.title: entry,
      });

      final shown = [
        for (final text in tester.widgetList<Text>(
          find.byWidgetPredicate(
            (each) =>
                each is Text &&
                RegExp(r'^(\w+ \d{4}|\d+)$')
                    .hasMatch(each.data ?? each.textSpan!.toPlainText()),
          ),
        ))
          text.data,
      ];
      expect(shown, [
        ...['December 2026', '2', '26', '3'],
        ...['November 2026', '1', '30'],
        ...['December 2025', '1', '31'],
      ]);
      expect(tester.titles, ['two', 'one', 'three', 'four']);
      expect(
        tester.getSemantics(find.text('December 2026')),
        isSemantics(label: 'December 2026, 2 entries', isHeader: true),
      );
    });

    testWidgets('says all there is to know about an entry', (tester) async {
      await openJournal(tester, const {}, (journal) async {
        final folder = await journal.createFolder(name: 'Travel', color: 1);
        final tags = [
          await journal.tagNamed('swimming'),
          await journal.tagNamed('sea'),
        ];
        await journal.saveEntry(
          'an entry',
          _entry(
            'By the sea',
            const Day(2026, 6, 8),
            text: 'We swam.\n\nAnd  slept.',
          ).copyWith(
            time: () => const ClockTime(21, 0),
            mood: () => Mood.happy,
            folderId: () => folder,
            tagIds: tags,
          ),
        );
        await journal.saveEntry(
          'a note',
          _entry(
            'Buy milk',
            const Day(2026, 6, 7),
          ).copyWith(kind: EntryKind.quickNote),
        );
        await journal.saveEntry(
          'no title',
          _entry('', const Day(2026, 6, 6), text: 'Only words'),
        );
        await journal.saveEntry(
          'nothing',
          _entry('', const Day(2026, 6, 5)).copyWith(mood: () => Mood.sad),
        );
      }, 4);

      expect(
        [
          for (final tile in find.byType(EntryTile).evaluate())
            tester.getSemantics(find.byElementPredicate((it) => it == tile)),
        ],
        [
          for (final label in [
            'Mon, Jun 8, 2026\nBy the sea\nWe swam. And slept.\n'
                '9:00 PM\nTravel\n#sea\n#swimming\nHappy',
            'Sun, Jun 7, 2026\nBuy milk\nQuick note',
            'Sat, Jun 6, 2026\nOnly words',
            'Fri, Jun 5, 2026\nNo text\nSad',
          ])
            isSemantics(label: label, isButton: true, hasTapAction: true),
        ],
      );
    });

    testWidgets('reads on while it is scrolled, to the very end', (
      tester,
    ) async {
      await _openBigJournal(tester, count: 450);
      int read() => tester
          .widgetList<SliverList>(find.byType(SliverList, skipOffstage: false))
          .fold(0, (sum, list) => sum + list.delegate.estimatedChildCount!);
      expect(read(), 100);

      // The first that was made is the newest, and this is the oldest.
      final last = find.byKey(const ValueKey('entry449'));
      final position = tester.position;
      final sizes = {read()};
      await tester.until(() {
        position.jumpTo(position.maxScrollExtent);
        sizes.add(read());
        return last.evaluate().isNotEmpty;
      }, reason: 'for the end of the list');
      expect(sizes, {100, 200, 400, 450});

      await tester.pumpAndSettle();
      expect(position.extentAfter, 0);
      expect(find.byType(EntryTile).evaluate().length, lessThan(30));
    });

    testWidgets('starts at the top again for another search', (tester) async {
      await _openBigJournal(tester, count: 100);
      await tester.choose(find.byTooltip('Search'));
      for (final (words, place) in [('s', 500.0), ('', 700.0), ('t', 300.0)]) {
        final position = tester.position..jumpTo(place);
        tester.testTextInput.enterText(words);
        await tester.until(
          () => position.pixels == 0,
          reason: 'to be at the top',
        );
        await tester.pump();
      }

      // But it stays where it is when only an entry changes.
      final position = tester.position..jumpTo(300);
      final test = tester.widget<PrivatiumApp>(find.byType(PrivatiumApp));
      final id = tester.widgetList<EntryTile>(find.byType(EntryTile)).last;
      await tester.finish(
        () => Journal(test.vault.database).deleteEntry(id.entry.id),
      );
      await tester.until(() => find.byWidget(id).evaluate().isEmpty);
      expect(position.pixels, 300);
    });

    testWidgets('keeps the month in view while its entries scroll past', (
      tester,
    ) async {
      await _openBigJournal(tester, count: 100);
      final top = tester.getRect(find.byType(CustomScrollView)).top;
      final months = <String>{};
      // Past what is above the first of them.
      tester.position.jumpTo(300);
      for (var tries = 0; tries < 20; tries++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -170));
        await tester.pumpAndSettle();

        // Of the first entry that is below where the heading is.
        final entry = tester
            .widgetList<EntryTile>(find.byType(EntryTile))
            .firstWhere(
              (tile) => tester.getRect(find.byWidget(tile)).bottom > top + 60,
            )
            .entry;
        final month = monthText(
          tester.element(find.byType(EntryTile).first),
          entry.entryDate,
        );
        months.add(month);
        final heading = tester.getRect(find.text(month));
        expect(heading.top, inInclusiveRange(top, top + 60), reason: month);
      }
      expect(months.length, greaterThan(1));
    });
  });

  /// Two entries in Travel, one in Work and a quick note.
  Future<TestVault> openFew(WidgetTester tester) =>
      openJournal(tester, const {}, (journal) async {
        final travel = await journal.createFolder(name: 'Travel', color: 1);
        final work = await journal.createFolder(name: 'Work', color: 2);
        final sea = await journal.tagNamed('sea');
        final food = await journal.tagNamed('food');
        for (final entry in [
          _entry(
            'Lighthouse',
            const Day(2026, 9, 8),
            text: 'At the sea again.',
          ).copyWith(
            mood: () => Mood.happy,
            folderId: () => travel,
            tagIds: [sea, food],
          ),
          _entry(
            'Night train',
            const Day(2026, 9, 7),
            text: 'It was light out.',
          ).copyWith(
            mood: () => Mood.sad,
            folderId: () => travel,
            tagIds: [food],
          ),
          _entry(
            'First week',
            const Day(2026, 8, 3),
            text: 'So many names.',
          ).copyWith(mood: () => Mood.happy, folderId: () => work),
          _entry(
            'Buy light bulbs',
            const Day(2026, 7, 1),
          ).copyWith(kind: EntryKind.quickNote),
        ]) {
          await journal.saveEntry(entry.title, entry);
        }
      }, 4);

  group('the filters', () {
    /// Waits for the list to have [titles], from top to bottom.
    Future<void> seeOnly(WidgetTester tester, List<String> titles) async {
      await tester.until(
        () => listEquals(tester.titles, titles),
        reason: 'to see only $titles',
      );
      await tester.pumpAndSettle();
    }

    Finder part(String name) => find.widgetWithText(InputChip, name);

    testWidgets('go together, and can be taken away one by one', (
      tester,
    ) async {
      await openFew(tester);
      expect(find.text('4 entries'), findsNothing);

      await tester.choose(find.byTooltip('Filter'));
      await tester.see(find.text('Show 4 entries'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Travel'));
      await tester.see(find.text('Show 2 entries'));
      await tester.tap(find.byTooltip('Happy'));
      await tester.see(find.text('Show 1 entry'));
      await tester.tap(find.byTooltip('Sad'));
      await tester.see(find.text('Show 2 entries'));
      await tester.tap(find.widgetWithText(FilterChip, 'food'));
      await tester.tap(find.widgetWithText(FilterChip, 'sea'));
      await tester.show('1 entry');
      await seeOnly(tester, ['Lighthouse']);

      // What is set is next to the list, and says how many there are.
      expect(find.text('1 entry'), findsOneWidget);
      expect(find.widgetWithText(Badge, '5'), findsOneWidget);
      expect(find.bySemanticsLabel('Filter, 5 on'), findsOneWidget);
      for (final name in ['Travel', 'Sad', 'Happy', '#food', '#sea']) {
        expect(part(name), findsOneWidget);
      }
      await tester.scrollAndTap(find.byTooltip('Remove #sea'));
      await seeOnly(tester, ['Lighthouse', 'Night train']);
      expect(find.text('2 entries'), findsOneWidget);
      expect(part('#sea'), findsNothing);
      await tester.scrollAndTap(find.byTooltip('Remove Happy'));
      await seeOnly(tester, ['Night train']);

      // The same is chosen when the filters are opened again.
      await tester.choose(find.byTooltip('Filter'));
      ChoiceChip choice(String name) =>
          tester.widget(find.widgetWithText(ChoiceChip, name));
      expect(choice('Travel').selected, isTrue);
      expect(choice('Work').selected, isFalse);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Travel'));
      await tester.pump();
      expect(choice('Travel').selected, isFalse);
      await tester.tap(find.text('Clear').last);
      await tester.show('4 entries');
      await seeOnly(tester, [
        'Lighthouse',
        'Night train',
        'First week',
        'Buy light bulbs',
      ]);
      expect(find.byType(InputChip), findsNothing);
      expect(find.text('Clear'), findsNothing);
    });

    testWidgets('show only entries, or only quick notes', (tester) async {
      await openFew(tester);
      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Quick notes'));
      await tester.show('1 entry');
      await seeOnly(tester, ['Buy light bulbs']);
      expect(part('Quick notes'), findsOneWidget);

      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Entries'));
      await tester.see(find.text('Show 3 entries'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.show('4 entries');
      expect(find.byType(InputChip), findsNothing);
    });

    testWidgets('take a first and a last day, never the wrong way around', (
      tester,
    ) async {
      await openFew(tester);
      Future<void> pick(String chip, String day) async {
        await tester.choose(find.text(chip));
        await tester.choose(find.byTooltip('Switch to input'));
        await tester.enterText(
          find.descendant(
            of: find.byType(DatePickerDialog),
            matching: find.byType(EditableText),
          ),
          day,
        );
        await tester.choose(find.text('OK'));
      }

      await tester.choose(find.byTooltip('Filter'));
      await pick('Until any day', '09/07/2026');
      await tester.see(find.text('Show 3 entries'));
      expect(find.text('Until Sep 7, 2026'), findsWidgets);

      await pick('From any day', '09/08/2026');
      expect(find.text('Out of range.'), findsOneWidget);
      await tester.choose(find.text('Cancel'));
      await pick('From any day', '08/03/2026');
      await tester.show('2 entries');
      await seeOnly(tester, ['Night train', 'First week']);
      expect(part('From Aug 3, 2026'), findsOneWidget);
      expect(part('Until Sep 7, 2026'), findsOneWidget);

      await tester.scrollAndTap(find.byTooltip('Remove Until Sep 7, 2026'));
      await seeOnly(tester, ['Lighthouse', 'Night train', 'First week']);
      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.byTooltip('From any day'));
      await tester.see(find.text('Show 4 entries'));
      expect(find.text('From any day'), findsOneWidget);
    });

    testWidgets('lead to where folders are made, and have them right away', (
      tester,
    ) async {
      await openJournal(tester, {
        'an entry': _entry('An entry', const Day(2026, 6, 8)),
      });
      await tester.choose(find.byTooltip('Filter'));
      expect(find.text('No folders yet'), findsOneWidget);
      expect(find.text('No tags yet'), findsOneWidget);

      await tester.choose(find.byTooltip('Change folders'));
      await tester.choose(find.text('New folder'));
      await tester.type('Name', 'Travel');
      await tester.tap(find.text('Save'));
      await tester.see(find.widgetWithText(ListTile, 'Travel'));
      await tester.pumpAndSettle();
      await tester.choose(find.byTooltip('Back'));

      expect(find.text('No folders yet'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Travel'));
      await tester.show('0 entries');
      expect(find.text('No entries'), findsOneWidget);
      expect(find.text('Nothing found.'), findsOneWidget);
      await tester.tap(find.text('Show everything'));
      await seeOnly(tester, ['An entry']);
    });
  });

  group('the search', () {
    final words = find.byType(PrivateTextField);

    Future<void> search(WidgetTester tester, String text) async {
      tester.testTextInput.enterText(text);
      await tester.pump();
    }

    testWidgets('marks what it finds, while it is typed', (tester) async {
      await openFew(tester);
      expect(words, findsNothing);
      await tester.choose(find.byTooltip('Search'));
      expect(tester.testTextInput.isVisible, isTrue);

      await search(tester, 'light');
      await tester.see(find.text('3 entries'));
      expect(tester.titles, ['Lighthouse', 'Night train', 'Buy light bulbs']);
      expect(tester.marked, ['Lighthouse', 'light', 'light']);

      // Every word counts, and only the start of it is needed.
      await search(tester, 'light ou');
      await tester.see(find.text('1 entry'));
      expect(tester.titles, ['Night train']);
      expect(tester.marked, ['light', 'out']);

      await search(tester, 'light ouch');
      await tester.see(find.text('Nothing found.'));
      expect(find.text('No entries'), findsOneWidget);
      await tester.tap(find.text('Show everything'));
      await tester.until(() => tester.titles.length == 4);
      expect(tester.widget<PrivateTextField>(words).controller.text, isEmpty);
      expect(tester.marked, isEmpty);
    });

    testWidgets('goes together with the filters', (tester) async {
      await openFew(tester);
      await tester.choose(find.byTooltip('Search'));
      await search(tester, 'light');
      await tester.see(find.text('3 entries'));
      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.byTooltip('Sad'));
      await tester.show('1 entry');
      expect(tester.titles, ['Night train']);

      // Each of them can go on its own.
      await tester.choose(find.text('Clear'));
      await tester.see(find.text('3 entries'));
      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.byTooltip('Sad'));
      await tester.show('1 entry');
      await tester.choose(find.byTooltip('Clear search'));
      await tester.until(() => tester.marked.isEmpty);
      expect(tester.titles, ['Night train']);
      expect(find.text('1 entry'), findsOneWidget);
    });

    testWidgets('is still there after opening what it found', (tester) async {
      await openFew(tester);
      await tester.choose(find.byTooltip('Search'));
      await search(tester, 'week');
      await tester.see(find.text('1 entry'));

      await tester.openEntry('First week');
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.choose(find.byTooltip('Back'));
      expect(tester.titles, ['First week']);
      expect(find.text('week'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);

      // Back leaves the search, not the app.
      await tester.binding.handlePopRoute();
      await tester.until(() => tester.titles.length == 4);
      expect(words, findsNothing);
      expect(newEntry, findsOneWidget);
    });

    testWidgets('tries again when asked, if it could not be read', (
      tester,
    ) async {
      final test = await openFew(tester);
      Future<void> setMoods(int mood) => tester.finish(
        () => test.database.customStatement('UPDATE entries SET mood = $mood'),
      );
      // There is no such mood.
      await setMoods(9);
      await tester.choose(find.byTooltip('Search'));
      await search(tester, 'light');
      await tester.see(find.textContaining('is damaged'));
      expect(tester.titles, isEmpty);

      await tester.choose(find.text('Try again'));
      await tester.see(find.textContaining('is damaged'));
      await setMoods(3);
      await tester.choose(find.text('Try again'));
      await tester.see(find.text('3 entries'));
      expect(tester.titles, hasLength(3));
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('moves the offer above the list out of the way', (
      tester,
    ) async {
      await openFew(tester);
      final offer = find.byType(BiometricOffer);
      await tester.see(find.text('Not now'));
      expect(offer, findsOneWidget);
      await tester.choose(find.byTooltip('Search'));
      await search(tester, 'light');
      await tester.see(find.text('3 entries'));
      expect(offer, findsNothing);
      await tester.choose(find.byTooltip('Close search'));
      await tester.until(() => tester.titles.length == 4);
      expect(offer, findsOneWidget);
    });

    testWidgets('hides the keyboard once the results are scrolled', (
      tester,
    ) async {
      await _openBigJournal(tester, count: 100);
      await tester.choose(find.byTooltip('Search'));
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(words, findsOneWidget);
    });
  });
}
