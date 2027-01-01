import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';

import '../support/journal_app.dart';
import '../support/rich_text.dart';
import '../support/test_vault.dart';

void main() {
  final sea = EntryContent(
    kind: EntryKind.entry,
    day: const Day(2026, 6, 8),
    time: const ClockTime(21, 0),
    title: 'By the sea',
    body: plainText('We swam.'),
  );

  testWidgets('the date and the time can be changed', (tester) async {
    final test = await openJournal(tester, {'sea': sea});
    final before = await test.row(tester);
    await tester.openEntry('By the sea');
    await tester.openDetails();

    await tester.choose(find.text('Mon, Jun 8, 2026'));
    await tester.tap(find.text('15'));
    await tester.choose(find.text('OK'));
    expect(find.text('Mon, Jun 15, 2026'), findsOneWidget);

    await tester.choose(find.text('9:00 PM'));
    await tester.tap(find.text('AM'));
    await tester.choose(find.text('OK'));
    expect(find.text('9:00 AM'), findsOneWidget);
    await tester.see(find.text('Saved'));

    final after = await test.row(tester);
    expect(after.entryDate, const Day(2026, 6, 15));
    expect(after.entryTime, const ClockTime(9, 0));
    expect(after.createdAt, before.createdAt);
    expect(after.updatedHlc.compareTo(before.updatedHlc), isPositive);

    await tester.choose(find.byTooltip('Remove the time'));
    expect(find.text('Add a time'), findsOneWidget);
    await tester.see(find.text('Saved'));
    expect((await test.row(tester)).entryTime, isNull);

    // Cancelling leaves it as it is.
    await tester.choose(find.text('Mon, Jun 15, 2026'));
    await tester.tap(find.text('20'));
    await tester.choose(find.text('Cancel'));
    await tester.choose(find.text('Add a time'));
    await tester.choose(find.text('Cancel'));
    expect(find.text('Saved'), findsOneWidget);

    await tester.goBack();
    await tester.see(find.bySemanticsLabel(RegExp('^Mon, Jun 15, 2026\n')));
    expect((await test.row(tester)).createdAt, before.createdAt);
  });

  testWidgets('takes a day long ago', (tester) async {
    await openJournal(tester, {
      'old': sea.copyWith(day: const Day(1850, 1, 1), title: 'Old letter'),
    });
    await tester.openEntry('Old letter');
    await tester.openDetails();
    await tester.choose(find.byTooltip('Change the date'));
    expect(tester.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsOneWidget);
  });

  testWidgets('goes in a folder, new or old, and out again', (tester) async {
    final test = await openJournal(tester, {'sea': sea}, (journal) async {
      await journal.createFolder(name: 'Travel', color: 0x1e88e5);
    });
    await tester.openEntry('By the sea');
    await tester.openDetails();
    final folder = find.byTooltip('Change the folder');
    Future<String?> stored() async {
      await tester.see(find.text('Saved'));
      final id = (await test.row(tester)).folderId;
      if (id == null) return null;
      final folders = await tester.finish(
        () => test.database.select(test.database.folders).get(),
      );
      return folders.singleWhere((folder) => folder.id == id).name;
    }

    expect(find.text('No folder'), findsOneWidget);
    await tester.choose(folder);
    await tester.choose(find.text('Travel'));
    expect(find.text('Travel'), findsOneWidget);
    expect(await stored(), 'Travel');

    await tester.choose(folder);
    await tester.choose(find.text('New folder…'));
    await tester.type('Name', 'Family');
    await tester.tap(find.text('Save'));
    await tester.see(find.widgetWithText(ActionChip, 'Family'));
    expect(await stored(), 'Family');
    await tester.pumpAndSettle();

    await tester.choose(folder);
    await tester.choose(find.text('New folder…'));
    await tester.choose(find.text('Cancel'));
    expect(find.widgetWithText(ActionChip, 'Family'), findsOneWidget);

    await tester.goBack();
    await tester.see(find.text('Family'));
    await tester.openEntry('By the sea');
    await tester.openDetails();
    await tester.choose(folder);
    await tester.choose(find.text('No folder'));
    expect(await stored(), isNull);
  });

  testWidgets('gets tags, and suggests the ones there are', (tester) async {
    final test = await openJournal(tester, {'sea': sea}, (journal) async {
      for (final name in ['Swimming', 'Summer', 'mountains', 'work']) {
        await journal.tagNamed(name);
      }
    });
    await tester.openEntry('By the sea');
    await tester.openDetails();
    final add = find.byType(TextField).last;
    Future<List<String>> stored() async {
      await tester.see(find.text('Saved'));
      final ids = (await test.row(tester)).tagIds;
      final tags = await tester.finish(
        () => test.database.select(test.database.tags).get(),
      );
      return [
        for (final id in ids) tags.singleWhere((tag) => tag.id == id).name,
      ];
    }

    Future<void> seeTag(String name) =>
        tester.see(find.widgetWithText(InputChip, name));

    final list = find
        .ancestor(
          of: find.byIcon(Icons.label_outline),
          matching: find.byType(SingleChildScrollView),
        )
        .first;

    // What is typed comes first, then the tags that start with it, and then
    // the ones that have it in them.
    await tester.enterText(add, 'm');
    await tester.pumpAndSettle();
    expect(
      [
        for (final text in tester.widgetList<Text>(
          find.descendant(of: list, matching: find.byType(Text)),
        ))
          text.data,
      ],
      ['New tag “m”', 'mountains', 'Summer', 'Swimming'],
    );
    // The field is at the bottom, so there is more space above it, and all the
    // more with a keyboard in the way.
    for (final keyboard in [0.0, 500.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(add).dy - tester.getBottomLeft(list).dy,
        inInclusiveRange(0, 16),
        reason: 'right above the field',
      );
      expect(tester.getTopLeft(list).dy, greaterThanOrEqualTo(0));
    }
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();

    await tester.tap(find.text('Swimming'));
    await seeTag('Swimming');
    expect(await stored(), ['Swimming']);

    // Enter takes what was typed. The field is ready for the next one.
    await tester.pumpAndSettle();
    tester.testTextInput.enterText('Lake');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await seeTag('Lake');
    expect(await stored(), ['Swimming', 'Lake']);

    // Coming back to the empty field doesn't bring back what it suggested.
    await tester.choose(find.byTooltip('Change the date'));
    await tester.choose(find.text('Cancel'));
    expect(tester.widget<TextField>(add).focusNode!.hasFocus, isTrue);
    expect(find.byIcon(Icons.label_outline), findsNothing);

    // One that is there already is not made again, however it is typed.
    tester.testTextInput.enterText(' WORK ');
    await tester.pumpAndSettle();
    expect(find.textContaining('New tag'), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await seeTag('work');
    tester.testTextInput.enterText('lake');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(InputChip), findsNWidgets(3 + 1), reason: '3 + time');
    expect(await stored(), ['Swimming', 'Lake', 'work']);

    await tester.choose(find.byTooltip('Remove tag Lake'));
    expect(await stored(), ['Swimming', 'work']);
    await tester.goBack();
    await tester.see(find.text('#Swimming'));
    expect(find.text('#work'), findsOneWidget);
    expect(find.text('#Lake'), findsNothing);
  });

  testWidgets('a tag typed but not added is added when the entry is left', (
    tester,
  ) async {
    final test = await openJournal(tester, {'sea': sea}, (journal) async {
      await journal.tagNamed('work');
    });
    await tester.openEntry('By the sea');
    await tester.openDetails();
    await tester.enterText(find.byType(TextField).last, ' WORK ');
    await tester.pump();
    await tester.goBack();

    // The tag there is, however it was typed, and not a second one like it.
    final tags = await tester.finish(
      () => test.database.select(test.database.tags).get(),
    );
    expect(tags, hasLength(1));
    expect(
      [
        for (final id in (await test.row(tester)).tagIds)
          tags.singleWhere((tag) => tag.id == id).name,
      ],
      ['work'],
    );
  });

  testWidgets('has one of five moods, or none', (tester) async {
    final test = await openJournal(tester, {'sea': sea});
    await tester.openEntry('By the sea');
    await tester.openDetails();
    expect(find.text('Mood'), findsOneWidget);

    for (final (place, name) in [
      'Very sad',
      'Sad',
      'Neutral',
      'Happy',
      'Very happy',
    ].indexed) {
      await tester.pressIcon(name);
      expect(find.text(name), findsOneWidget);
      await tester.see(find.text('Saved'));
      expect((await test.row(tester)).mood!.number, place + 1);
    }

    await tester.pressIcon('Very happy');
    expect(find.text('Mood'), findsOneWidget);
    await tester.see(find.text('Saved'));
    expect((await test.row(tester)).mood, isNull);
  });

  group('a quick note', () {
    testWidgets('is one line, and Enter puts it in the journal', (
      tester,
    ) async {
      final test = await openJournal(tester);
      await tester.createNote();
      expect(find.text('Quick note'), findsOneWidget);
      expect(tester.hasEditor, isFalse);
      expect(find.byTooltip('Bold'), findsNothing);

      tester.testTextInput.enterText('Buy\ntowels');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.seeHome();
      await tester.see(find.text('Buy towels'));
      expect(find.bySemanticsLabel(RegExp('Quick note')), findsOneWidget);

      final note = await test.row(tester);
      expect(note.kind, EntryKind.quickNote);
      expect(note.title, 'Buy towels');
      expect(note.bodyText, '');
    });

    testWidgets('can be turned into an entry', (tester) async {
      final test = await openJournal(tester, {
        'note': sea.copyWith(
          kind: EntryKind.quickNote,
          title: 'Buy towels',
          body: EntryBody.empty,
        ),
      });
      await tester.openEntry('Buy towels');
      await tester.pressIcon('Turn into an entry');
      expect(find.byTooltip('Turn into an entry'), findsNothing);
      await tester.write('The blue ones.');
      await tester.goBack();

      final entry = await test.row(tester);
      expect(entry.kind, EntryKind.entry);
      expect(entry.title, 'Buy towels');
      expect(entry.bodyText, 'The blue ones.');
    });

    testWidgets('that came with more text shows it', (tester) async {
      await openJournal(tester, {
        'note': sea.copyWith(kind: EntryKind.quickNote),
      });
      await tester.openEntry('By the sea');
      expect(find.text('Quick note'), findsOneWidget);
      expect(tester.hasEditor, isTrue);
    });
  });
}
