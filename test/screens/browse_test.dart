import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/widgets/dates.dart';
import 'package:privatium/widgets/entry_tile.dart';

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
  /// The titles on screen, from top to bottom.
  List<String> get titles => [
    for (final tile in widgetList<EntryTile>(find.byType(EntryTile)))
      tile.entry.title,
  ];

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

    testWidgets('keeps the month in view while its entries scroll past', (
      tester,
    ) async {
      await _openBigJournal(tester, count: 100);
      final top = tester.getRect(find.byType(CustomScrollView)).top;
      final months = <String>{};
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
}
