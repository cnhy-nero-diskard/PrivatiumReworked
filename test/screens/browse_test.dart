import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/app.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_filter.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/widgets/biometrics.dart';
import 'package:privatium/widgets/dates.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/journal_theme.dart';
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
            'Sun, Jun 7, 2026\nQuick note\nBuy milk',
            'Sat, Jun 6, 2026\nOnly words',
            'Fri, Jun 5, 2026\nNo text\nSad',
          ])
            isSemantics(label: label, isButton: true, hasTapAction: true),
        ],
      );
    });

    testWidgets('has one date for all of a day', (tester) async {
      const day = Day(2026, 9, 20);
      const evening = ClockTime(18, 5);
      await openJournal(tester, {
        for (final (title, day, time, kind) in [
          // The newest comes first, and what has no time comes last.
          ('no time', day, null, EntryKind.quickNote),
          ('morning', day, const ClockTime(9, 12), EntryKind.quickNote),
          ('evening', day, evening, EntryKind.entry),
          ('the same evening', day, evening, EntryKind.entry),
          ('', day.previous, null, EntryKind.entry),
          // The same day of another month.
          ('august', const Day(2026, 8, 20), null, EntryKind.entry),
        ])
          'entry $title': _entry(
            title,
            day,
            text: title.isEmpty ? 'It rained all day.' : '',
          ).copyWith(kind: kind, time: () => time),
      });
      final tiles = tester.widgetList<EntryTile>(find.byType(EntryTile));
      expect(
        [for (final tile in tiles) (tile.entry.title, tile.startsDay)],
        [
          ('the same evening', true),
          ('evening', false),
          ('morning', false),
          ('no time', false),
          ('', true),
          ('august', true),
        ],
      );
      expect(find.text('20'), findsNWidgets(2));
      expect(find.text('Sun'), findsOneWidget);

      // Whoever can't see the page hears it with each of them.
      for (final tile in tiles) {
        expect(
          tester.getSemantics(find.byWidget(tile)).label,
          startsWith(
            dayText(tester.element(find.byWidget(tile)), tile.entry.entryDate),
          ),
        );
      }

      // Their texts all start at the same place.
      expect({
        for (final title in ['the same evening', 'evening', 'august'])
          tester.getRect(find.text(title)).left,
      }, hasLength(1));
    });

    testWidgets('goes on with a day that was only read halfway', (
      tester,
    ) async {
      final test = await TestVault.withJournal(tester);
      await tester.finish(() async {
        await fillJournal(test.database, count: 250);
        // From the 90th to the 129th, and so on both sides of the first 100.
        await test.database.customStatement(
          'UPDATE entries SET entry_date = '
          "(SELECT entry_date FROM entries WHERE id = 'entry90') "
          'WHERE created_at BETWEEN 90 AND 129',
        );
      });
      final all = await tester.finish(
        () => test.journal.watchEntries(const EntryFilter(), limit: 1000).first,
      );
      await tester.pumpApp(test);
      await tester.see(find.byType(EntryTile));

      final seen = <String, EntryTile>{};
      final sizes = <String, Set<String>>{};
      await tester.until(() {
        final view = tester.getRect(find.byType(CustomScrollView));
        for (final tile in tester.widgetList<EntryTile>(
          find.byType(EntryTile),
        )) {
          // Further down, a month already has a row that isn't in its place yet.
          if (tester.getRect(find.byWidget(tile)).top < view.bottom) {
            seen[tile.entry.id] = tile;
          }
        }
        for (final heading
            in find
                .bySemanticsLabel(RegExp(r'^\w+ \d{4}, (\d+ entries|1 entry)$'))
                .evaluate()) {
          final label = tester
              .getSemantics(find.byElementPredicate((it) => it == heading))
              .label;
          final [month, size] = label.split(', ');
          sizes.putIfAbsent(month, () => {}).add(size);
        }
        final position = tester.position;
        final isAtEnd = position.extentAfter == 0;
        position.jumpTo(
          (position.pixels + 300).clamp(0, position.maxScrollExtent),
        );
        return isAtEnd && seen.length >= 250;
      }, reason: 'for the end of the list');

      expect(seen.keys, [for (final entry in all) entry.id]);
      final days = [
        for (final tile in seen.values)
          if (tile.startsDay) tile.entry.entryDate,
      ];
      expect(days, {for (final entry in all) entry.entryDate}.toList());
      // Each month said how many it has, before all of them were read.
      expect(sizes.values, everyElement(hasLength(1)));
      expect(
        sizes.values.fold(0, (sum, each) {
          return sum + int.parse(each.single.split(' ').first);
        }),
        250,
      );
    });

    testWidgets('has an entry without a title by its text', (tester) async {
      await openJournal(tester, {
        'no title': _entry(
          '',
          const Day(2026, 9, 18),
          text: 'It rained all day. ${'Nobody minded. ' * 20}',
        ),
        'title': _entry('Rain', const Day(2026, 9, 17)),
      });
      final text = tester.widget<MarkedText>(
        find.byWidgetPredicate(
          (each) =>
              each is MarkedText && each.text.startsWith('It rained all day.'),
        ),
      );
      final title = tester.widget<MarkedText>(
        find.widgetWithText(MarkedText, 'Rain'),
      );
      // In the font of the entries, but it isn't a title.
      expect(text.style!.fontFamily, title.style!.fontFamily);
      expect(text.style!.fontWeight, isNot(title.style!.fontWeight));
      expect(find.byIcon(Icons.sticky_note_2_outlined), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Quick note')), findsNothing);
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

  group('a quick note in the list', () {
    const day = Day(2026, 9, 20);
    final long =
        'The baker closes early on Wednesdays, so go ${'before ' * 40}';

    Future<void> openNotes(WidgetTester tester) => openJournal(tester, {
      'entry': _entry(
        'Low tide',
        day,
        text: 'We walked.',
      ).copyWith(time: () => const ClockTime(18, 5)),
      'stamps': _entry(
        'Buy stamps',
        day,
      ).copyWith(kind: EntryKind.quickNote, time: () => const ClockTime(9, 12)),
      'baker': _entry(long, day).copyWith(kind: EntryKind.quickNote),
    });

    /// The paper that the row called [id] is on, if it has some of its own.
    Material paper(WidgetTester tester, String id) => tester
        .widgetList<Material>(
          find.descendant(
            of: find.byWidgetPredicate(
              (each) => each is EntryTile && each.entry.id == id,
            ),
            matching: find.byType(Material),
          ),
        )
        .first;

    for (final brightness in Brightness.values) {
      testWidgets('is an amber card in the ${brightness.name} theme', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await openNotes(tester);
        await tester.choose(find.text('Not now'));
        final style = JournalStyle.of(tester.element(find.text('Low tide')));
        expect(
          Theme.of(tester.element(find.text('Low tide'))).brightness,
          brightness,
        );
        for (final id in ['stamps', 'baker']) {
          expect(paper(tester, id).color, style.note);
        }
        expect(paper(tester, 'entry').type, MaterialType.transparency);
        expect(find.byType(EntryTile), findsNWidgets(3));

        // One card each, below the one date that they share.
        expect(find.text('20'), findsOneWidget);
        final icons = tester.widgetList<Icon>(
          find.descendant(
            of: find.byType(EntryTile),
            matching: find.byIcon(Icons.sticky_note_2_outlined),
          ),
        );
        expect(
          [for (final icon in icons) (icon.color, icon.semanticLabel)],
          [(style.noteEdge, 'Quick note'), (style.noteEdge, 'Quick note')],
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      });
    }

    testWidgets('says what it is, and wraps when it is long', (tester) async {
      await openNotes(tester);
      expect(
        find.bySemanticsLabel(
          'Sun, Sep 20, 2026\nQuick note\nBuy stamps\n9:12 AM',
        ),
        findsOneWidget,
      );
      final thought = find.textContaining('The baker closes early');
      final line = tester.getRect(find.text('Buy stamps')).height;
      expect(tester.getRect(thought).height, 4 * line);

      // All of it is there once it is open.
      await tester.tap(thought);
      await tester.see(find.byTooltip('Delete'));
      expect(find.text(long), findsOneWidget);
    });

    testWidgets('is all there is with only quick notes', (tester) async {
      await openNotes(tester);
      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Quick notes'));
      await tester.until(
        () =>
            find.byType(EntryTile, skipOffstage: false).evaluate().length == 2,
      );
      expect(
        [
          for (final tile in tester.widgetList<EntryTile>(
            find.byType(EntryTile),
          ))
            (tile.entry.id, tile.startsDay),
        ],
        // The date moves on to the first that is left.
        [('stamps', true), ('baker', false)],
      );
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
      // In the sheet, which is over the one next to the list.
      await tester.tap(find.text('Clear filters').last);
      await tester.show('4 entries');
      await seeOnly(tester, [
        'Lighthouse',
        'Night train',
        'First week',
        'Buy light bulbs',
      ]);
      expect(find.byType(InputChip), findsNothing);
      expect(find.text('Clear filters'), findsNothing);
    });

    testWidgets('show only entries, or only quick notes', (tester) async {
      await openFew(tester);
      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Quick notes'));
      await tester.show('1 quick note');
      await seeOnly(tester, ['Buy light bulbs']);
      expect(part('Quick notes'), findsOneWidget);
      // Whatever counts them calls them that.
      expect(find.text('1 quick note'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^\w+ 2026, 1 quick note$')),
        findsOneWidget,
      );

      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Entries'));
      await tester.see(find.text('Show 3 entries'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.show('4 entries');
      expect(find.byType(InputChip), findsNothing);
    });

    testWidgets('does not say there are none when entries cannot be read', (
      tester,
    ) async {
      final test = await openFew(tester);
      await tester.finish(
        () => test.database.customStatement('UPDATE entries SET mood = 9'),
      );
      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Entries'));
      await tester.see(find.text('Show entries'));
      expect(find.text('Show 0 entries'), findsNothing);
      await tester.choose(find.text('Show entries'));

      await tester.see(find.text("Your entries can't be read right now"));
      expect(find.text('No entries'), findsNothing);
      expect(find.text('0 entries'), findsNothing);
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
      await tester.choose(find.text('Clear filters'));
      await tester.see(find.text('3 entries'));
      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.byTooltip('Sad'));
      await tester.show('1 entry');
      await tester.choose(find.byTooltip('Clear search'));
      await tester.until(() => tester.marked.isEmpty);
      expect(tester.titles, ['Night train']);
      expect(find.text('1 entry'), findsOneWidget);
    });

    testWidgets('narrows to the quick notes that it found', (tester) async {
      final kinds = {
        'entry': EntryKind.entry,
        'note': EntryKind.quickNote,
        'elsewhere': EntryKind.quickNote,
      };
      await openJournal(tester, const {}, (journal) async {
        final garden = await journal.createFolder(name: 'Garden', color: 1);
        for (final MapEntry(key: id, value: kind) in kinds.entries) {
          await journal.saveEntry(
            id,
            EntryContent(
              kind: kind,
              day: const Day(2026, 9, 20),
              body: EntryBody.plain('The seeds of the $id'),
              folderId: id == 'elsewhere' ? null : garden,
            ),
          );
        }
      }, 3);
      await tester.choose(find.byTooltip('Search'));
      await search(tester, 'seed');
      await tester.see(find.text('3 entries'));
      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Garden'));
      await tester.show('2 entries');
      List<String> ids() => [
        for (final tile in tester.widgetList<EntryTile>(find.byType(EntryTile)))
          tile.entry.id,
      ];
      expect(ids(), unorderedEquals(['entry', 'note']));
      expect(tester.marked, ['seeds', 'seeds']);
      expect(find.bySemanticsLabel(RegExp('Quick note')), findsOneWidget);

      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Quick notes'));
      await tester.show('1 quick note');
      expect(ids(), ['note']);
      expect(tester.marked, ['seeds']);
    });

    testWidgets('stays when the filters are cleared, unlike with everything', (
      tester,
    ) async {
      await openFew(tester);
      await tester.choose(find.byTooltip('Search'));
      await search(tester, 'bulbs');
      await tester.see(find.text('1 entry'));
      expect(find.text('Clear filters'), findsNothing);

      Future<void> filterToNothing() async {
        await tester.choose(find.byTooltip('Filter'));
        await tester.tap(find.widgetWithText(ChoiceChip, 'Entries'));
        await tester.show('0 entries');
        expect(find.text('Nothing found.'), findsOneWidget);
      }

      String text() => tester.widget<PrivateTextField>(words).controller.text;

      await filterToNothing();
      await tester.choose(find.widgetWithText(FilledButton, 'Clear filters'));
      await tester.until(() => tester.titles.length == 1);
      expect(tester.titles, ['Buy light bulbs']);
      expect(text(), 'bulbs');
      expect(find.byType(InputChip), findsNothing);

      await filterToNothing();
      await tester.choose(find.text('Show everything'));
      await tester.until(() => tester.titles.length == 4);
      expect(text(), isEmpty);
      expect(find.byType(InputChip), findsNothing);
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
