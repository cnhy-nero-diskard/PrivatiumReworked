import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/screens/import_preview_screen.dart';
import 'package:privatium/widgets/action_state.dart';
import 'package:privatium/widgets/entry_tile.dart';

import '../support/fake_supabase.dart';
import '../support/import_app.dart';
import '../support/import_files.dart';
import '../support/journal_app.dart';
import '../support/test_vault.dart';

final _sample = File('test/imports/old_sample.csv').readAsStringSync();

const _assurance = 'None of this is in your journal yet.';

extension on WidgetTester {
  Future<void> openImport(String from) async {
    await choose(find.byTooltip(RegExp('^Settings')));
    await scrollUntilVisible(find.text('Import'), 100);
    await choose(find.text('Import'));
    await choose(find.text(from));
  }

  Future<void> chooseFile() async {
    await tap(find.text('Choose a file'));
    await pump();
    await until(
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
      reason: 'the file to be read',
    );
    await pumpAndSettle();
  }

  /// Presses the button at the bottom, and waits until it has done its work.
  Future<void> add(String label) async {
    await tap(find.text(label));
    await see(find.text('All done'));
    await pumpAndSettle();
  }

  /// Presses "Done", and waits until the journal is there again.
  Future<void> finishImport() async {
    await tap(find.text('Done'));
    await until(
      () => find.byType(ImportPreviewScreen).evaluate().isEmpty,
      reason: 'to be back in the journal',
    );
    await pumpAndSettle();
  }

  /// The numbers on the page, by what they are of.
  Map<String, String> get counts => {
    for (final tile in widgetList<ListTile>(find.byType(ListTile)))
      if (tile.trailing case Text(data: final number?))
        (tile.title! as Text).data!: number,
  };

  /// What is listed as left out.
  List<String> get leftOut => [
    for (final tile in widgetList<ListTile>(find.byType(ListTile)))
      if (tile.trailing == null)
        '${(tile.title! as Text).data}: ${(tile.subtitle! as Text).data}',
  ];

  String get problem => widget<ProblemText>(find.byType(ProblemText)).problem;
}

void main() {
  group('from Diaro', () {
    testWidgets('a CSV file is shown first, and then added', (tester) async {
      final picker = FakeFilePicker(tester)
        ..chosen = FakeFile.text('$_sample\n,No date,,,,,,\n');
      final test = await openJournal(tester);
      await tester.openImport('From Diaro');
      expect(find.text('Step 1 of 3: Source'), findsOneWidget);
      await tester.chooseFile();

      expect(find.text('Step 2 of 3: Review'), findsOneWidget);
      expect(find.text('Add these entries?'), findsOneWidget);
      expect(find.text(_assurance), findsOneWidget);
      expect(tester.counts, {'To add': '5', 'Skipped': '0', 'Left out': '1'});
      expect(find.text('From Nov 5, 2024 to Jun 8, 2025'), findsOneWidget);
      expect(tester.leftOut, ['Row 8: It has no date.']);
      expect(picker.isOpen, isFalse);
      expect(await test.rows(tester), isEmpty);

      await tester.add('Add 5 entries');
      expect(find.text('Step 3 of 3: Done'), findsOneWidget);
      expect(tester.counts['Added'], '5');
      expect(tester.leftOut, hasLength(1));
      expect(await test.rows(tester), hasLength(5));

      // And there they are.
      await tester.choose(find.text('Done'));
      await tester.see(find.byType(EntryTile));
      expect(find.text('Morning Reflection'), findsOneWidget);
      expect(find.text('9:00 PM'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Family Time'), 100);
    });

    testWidgets('the same file again adds nothing', (tester) async {
      FakeFilePicker(tester).chosen = FakeFile.text(_sample);
      final test = await openJournal(tester);
      for (var time = 1; time <= 2; time++) {
        await tester.openImport('From Diaro');
        await tester.chooseFile();
        if (time == 1) await tester.add('Add 5 entries');
        if (time == 2) {
          expect(find.text('Nothing new'), findsOneWidget);
          expect(tester.counts, {
            'To add': '0',
            'Skipped': '5',
            'Left out': '0',
          });
        }
        await tester.finishImport();
      }
      expect(await test.rows(tester), hasLength(5));
    });

    testWidgets('what another entry says stays skipped', (tester) async {
      FakeFilePicker(tester).chosen = FakeFile.text(
        'Date,Title,Text\n"8 JUNE 2025, 09:00 PM",A walk,By the river.\n',
      );
      final test = await openJournal(tester, {
        'mine': EntryContent(
          kind: EntryKind.entry,
          day: const Day(2025, 6, 8),
          time: const ClockTime(21, 0),
          title: 'A walk',
          body: plainText('By the river.'),
        ),
      });
      for (var time = 1; time <= 2; time++) {
        await tester.openImport('From Diaro');
        await tester.chooseFile();
        expect(find.text('Nothing new'), findsOneWidget);
        // The second time, that one is gone. Then someone may want this one.
        expect(tester.counts['Skipped'], time == 1 ? '1' : '0');
        expect(tester.counts['Not sure'], time == 1 ? null : '1');
        await tester.finishImport();
        final rows = await test.rows(tester);
        expect(rows, hasLength(2));
        expect([for (final row in rows) ?row.deletedHlc], hasLength(time));
        // Also once that entry is gone.
        await tester.finish(() => test.journal.deleteEntry('mine'));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('nothing is added that was not asked about', (tester) async {
      FakeFilePicker(tester).chosen = FakeFile.text(
        'Date,Title,Text\n"8 JUNE 2025, 09:00 PM",A walk,By the river.\n',
      );
      final test = await openJournal(tester, {
        'mine': EntryContent(
          kind: EntryKind.entry,
          day: const Day(2025, 6, 8),
          time: const ClockTime(21, 0),
          title: 'A walk',
          body: plainText('By the river.'),
        ),
      });
      await tester.openImport('From Diaro');
      await tester.chooseFile();
      expect(find.text('Nothing new'), findsOneWidget);
      // Such as by a sync.
      await tester.finish(() => test.journal.deleteEntry('mine'));
      await tester.tap(find.text('Done'));
      await tester.see(find.text('Add these entries?'));
      expect(find.textContaining('has changed in the meantime'), findsOne);
      expect(tester.counts['To add'], '1');
      expect(await test.rows(tester), hasLength(1));

      await tester.add('Add 1 entry');
      expect(tester.counts['Added'], '1');
      expect(tester.counts['Skipped'], '0');
      expect(find.textContaining('has changed in the meantime'), findsNothing);
      expect(await test.rows(tester), hasLength(2));
    });

    testWidgets('a change in the journal keeps the warning', (tester) async {
      FakeFilePicker(tester).chosen = FakeFile.text(
        'Date,Text,Folder\n2025-06-08,Gym,A\n2025-06-08,Gym,B\n'
        '2025-06-09,Walk,\n',
      );
      final test = await openJournal(tester, {
        for (final (id, day, text) in [('gym', 8, 'Gym'), ('walk', 9, 'Walk')])
          id: EntryContent(
            kind: EntryKind.entry,
            day: Day(2025, 6, day),
            body: plainText(text),
          ),
      });
      await tester.openImport('From Diaro');
      await tester.chooseFile();
      final row = find.textContaining('Row 2 · Jun 8, 2025');
      await tester.scrollUntilVisible(row, 100);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pump();
      // Such as by a sync.
      await tester.finish(() => test.journal.deleteEntry('walk'));
      await tester.tap(find.text('Add 1 entry'));
      await tester.see(find.text('Add 2 entries'));
      await tester.scrollUntilVisible(find.text('To add'), -100);
      final changed = find.textContaining('has changed in the meantime');
      final twice = find.textContaining('you could get it twice');
      expect(changed, findsOneWidget);
      expect(twice, findsOneWidget);
      expect(find.text(_assurance), findsNothing);

      await tester.scrollUntilVisible(row, 100);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pump();
      await tester.scrollUntilVisible(find.text('To add'), -100);
      expect(changed, findsOneWidget);
      expect(twice, findsNothing);
      expect(find.text(_assurance), findsNothing);
    });

    testWidgets('someone decides about rows that may be there', (tester) async {
      const top = 'Date,Text,Folder\n';
      final picker = FakeFilePicker(tester)
        ..chosen = FakeFile.text('${top}2025-06-08,Gym,A\n2025-06-08,Gym,B\n');
      final test = await openJournal(tester, {
        'mine': EntryContent(
          kind: EntryKind.entry,
          day: const Day(2025, 6, 8),
          body: plainText('Gym'),
        ),
      });
      expect(picker.isOpen, isFalse);
      await tester.openImport('From Diaro');
      await tester.chooseFile();
      expect(find.text('Nothing new'), findsOneWidget);
      expect(tester.counts['Not sure'], '2');
      expect(tester.counts['Skipped'], '0');
      expect(find.text('Done'), findsOneWidget);
      final second = find.textContaining('Row 3 · Jun 8, 2025 · B');
      await tester.scrollUntilVisible(second, 100);
      await tester.pumpAndSettle();
      // Why it isn't sure is right there.
      expect(
        find.descendant(
          of: find.ancestor(
            of: second,
            matching: find.byType(CheckboxListTile),
          ),
          matching: find.textContaining(RegExp(r'\n.+')),
        ),
        findsOneWidget,
      );
      await tester.tap(second);
      await tester.pump();
      // How many that makes can be seen before anything is added.
      expect(find.text('Add 1 entry'), findsOneWidget);
      await tester.tap(find.textContaining('Row 2 · Jun 8, 2025 · A'));
      await tester.pump();
      expect(find.text('Add 2 entries'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('To add'), -100);
      expect(find.text(_assurance), findsNothing);
      expect(find.textContaining('you could get it twice'), findsOneWidget);
      await tester.scrollUntilVisible(second, 100);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Row 2 · Jun 8, 2025 · A'));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('To add'), -100);
      expect(find.text('Add these entries?'), findsOneWidget);
      expect(tester.counts['To add'], '1');
      expect(tester.counts['Not sure'], '1');
      // What was chosen isn't said to be new.
      expect(find.text(_assurance), findsNothing);
      expect(find.textContaining('you could get it twice'), findsOneWidget);

      // And with both given up, nothing is to be added, so the assurance
      // stays away too.
      await tester.scrollUntilVisible(second, 100);
      await tester.pumpAndSettle();
      await tester.tap(second);
      await tester.pump();
      await tester.scrollUntilVisible(find.text('To add'), -100);
      expect(find.text('Nothing new'), findsOneWidget);
      expect(tester.counts['To add'], '0');
      expect(tester.counts['Not sure'], '2');
      expect(find.text(_assurance), findsNothing);
      expect(find.textContaining('you could get it twice'), findsNothing);
      expect(await test.rows(tester), hasLength(1));

      await tester.scrollUntilVisible(second, 100);
      await tester.pumpAndSettle();
      await tester.tap(second);
      await tester.pump();
      expect(find.text('Add 1 entry'), findsOneWidget);

      await tester.add('Add 1 entry');
      expect(tester.counts['Added'], '1');
      // The one left unchecked stays "Not sure": it may be there already,
      // but it was not added and is not said to be in the journal.
      expect(tester.counts['Not sure'], '1');
      expect(
        find.text(
          'You did not choose these, so they were not added. They may be '
          'in your journal already.',
        ),
        findsOneWidget,
      );
      expect(tester.counts['Skipped'], '0');
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(await test.rows(tester), hasLength(2));
    });

    testWidgets('a row repeated in the file is not in the journal already', (
      tester,
    ) async {
      FakeFilePicker(tester).chosen = FakeFile.text(
        'Date,Text,Folder\n2025-06-08,Gym,A\n2025-06-08,Gym,A\n',
      );
      final test = await openJournal(tester);
      await tester.openImport('From Diaro');
      await tester.chooseFile();
      final explanation = find.text(
        'Extra copies of the same row are ignored. Each distinct row is '
        'checked once.',
      );
      expect(tester.counts['To add'], '1');
      expect(find.text('On Jun 8, 2025'), findsOneWidget);
      expect(tester.counts['Repeated in the file'], '1');
      expect(explanation, findsOneWidget);
      expect(tester.counts['Skipped'], '0');

      await tester.add('Add 1 entry');
      expect(tester.counts['Added'], '1');
      expect(tester.counts['Repeated in the file'], '1');
      expect(tester.counts['Skipped'], '0');
      expect(await test.rows(tester), hasLength(1));

      // The same file again: nothing is new, and the one row that is checked
      // is now below, as skipped.
      await tester.finishImport();
      await tester.openImport('From Diaro');
      await tester.chooseFile();
      expect(tester.counts['To add'], '0');
      expect(tester.counts['Repeated in the file'], '1');
      expect(explanation, findsOneWidget);
      expect(tester.counts['Skipped'], '1');
      expect(await test.rows(tester), hasLength(1));
    });

    testWidgets('rows left unchecked are not skipped when the rest is added', (
      tester,
    ) async {
      FakeFilePicker(tester).chosen = FakeFile.text(
        'Date,Text,Folder\n'
        '2025-06-08,Gym,A\n2025-06-08,Gym,B\n2025-06-08,Gym,C\n'
        '2025-06-09,Walk,\n',
      );
      final test = await openJournal(tester, {
        'mine': EntryContent(
          kind: EntryKind.entry,
          day: const Day(2025, 6, 8),
          body: plainText('Gym'),
        ),
      });
      await tester.openImport('From Diaro');
      await tester.chooseFile();
      expect(tester.counts['To add'], '1');
      expect(tester.counts['Not sure'], '3');
      expect(tester.counts['Skipped'], '0');

      await tester.add('Add 1 entry');
      expect(tester.counts['Added'], '1');
      expect(tester.counts['Not sure'], '3');
      expect(
        find.text(
          'You did not choose these, so they were not added. They may be '
          'in your journal already.',
        ),
        findsOneWidget,
      );
      expect(tester.counts['Skipped'], '0');
      expect(await test.rows(tester), hasLength(2));
    });

    testWidgets('a backup, whose photos stay behind', (tester) async {
      final xml = diaroXml({
        'diaro_entries': [
          {'uid': 'a', 'date': '0', 'tz_offset': '+08:00', 'title': 'A walk'},
        ],
        'diaro_attachments': [
          {'uid': 'p', 'entry_uid': 'a', 'filename': 'one.jpg'},
          {'uid': 'q', 'entry_uid': 'a', 'filename': 'two.jpg'},
        ],
      });
      FakeFilePicker(tester).chosen = FakeFile(
        zipOf({
          'DiaroBackup.xml': utf8.encode(xml),
          // Larger than what is read in one go.
          'media/photo/one.jpg': List.filled(3 << 20, 7),
        }, packed: false),
      );
      final test = await openJournal(tester);
      await tester.openImport('From Diaro');
      await tester.chooseFile();
      expect(tester.counts, {
        'To add': '1',
        'Skipped': '0',
        'Left out': '0',
        'Photos and other files': '2',
      });
      await tester.add('Add 1 entry');
      final entry = await test.row(tester);
      expect(entry.source, EntrySource.diaro);
      expect(entry.sourceRef, 'a');
    });

    testWidgets('choosing nothing changes nothing', (tester) async {
      FakeFilePicker(tester);
      await openJournal(tester);
      await tester.openImport('From Diaro');
      await tester.chooseFile();
      expect(find.byType(ProblemText), findsNothing);
      expect(find.text('Choose a file'), findsOneWidget);
    });

    testWidgets('a file that is no good says why', (tester) async {
      final picker = FakeFilePicker(tester)..chosen = FakeFile.text('Hello');
      await openJournal(tester);
      await tester.openImport('From Diaro');
      await tester.chooseFile();
      expect(tester.problem, contains("isn't a CSV file from Diaro"));
      expect(picker.isOpen, isFalse);

      picker.problem = 'elsewhere';
      await tester.chooseFile();
      expect(tester.problem, contains('Save it on this device first'));

      picker.problem = 'unreadable';
      await tester.chooseFile();
      expect(tester.problem, contains("can't be read"));
    });

    testWidgets('locking the journal takes the choice away', (tester) async {
      final picker = FakeFilePicker(tester)
        ..chosen = FakeFile.text(_sample)
        ..choosing = Completer();
      final test = await openJournal(tester);
      await tester.openImport('From Diaro');
      await tester.tap(find.text('Choose a file'));
      await tester.pump();
      await tester.finish(() => test.vault.lock(byHand: true));
      await tester.see(find.text('Unlock'));
      expect(picker.choosing!.isCompleted, isTrue);
      expect(picker.isOpen, isFalse);
    });

    testWidgets('a file that is still read when they leave is closed, and '
        'the next one stays open', (tester) async {
      final first = Completer<void>();
      final second = Completer<void>();
      final picker = FakeFilePicker(tester)
        ..chosen = FakeFile.text('Hello')
        ..reading = first;
      await openJournal(tester);
      await tester.openImport('From Diaro');
      await tester.tap(find.text('Choose a file'));
      await tester.until(() => picker.isOpen, reason: 'the file to be open');
      await tester.pressIcon('Back');
      await tester.until(() => !picker.isOpen, reason: 'it to be closed');
      await tester.pump(const Duration(seconds: 1));

      picker
        ..chosen = FakeFile.text(_sample)
        ..reading = second;
      await tester.tap(find.text('From Diaro'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Choose a file'));
      await tester.until(() => picker.isOpen, reason: 'the next to be open');
      first.complete();
      for (var turn = 0; turn < 5; turn++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(picker.isOpen, isTrue);
      second.complete();
      await tester.see(find.text('Add these entries?'));
      expect(tester.counts['To add'], '5');
      expect(picker.isOpen, isFalse);
    });

    testWidgets('what goes wrong while adding is said', (tester) async {
      FakeFilePicker(tester).chosen = FakeFile.text(_sample);
      final test = await openJournal(tester);
      await tester.openImport('From Diaro');
      await tester.chooseFile();
      await tester.finish(
        () => test.database.customStatement(
          'CREATE TRIGGER full BEFORE INSERT ON entries '
          "BEGIN SELECT RAISE(ABORT, 'full'); END",
        ),
      );
      await tester.tap(find.text('Add 5 entries'));
      await tester.see(find.byType(ProblemText));
      expect(tester.problem, contains("can't be used right now"));
      expect(await test.rows(tester), isEmpty);

      await tester.finish(
        () => test.database.customStatement('DROP TRIGGER full'),
      );
      await tester.pumpAndSettle();
      await tester.add('Add 5 entries');
      expect(find.byType(ProblemText), findsNothing);
      expect(await test.rows(tester), hasLength(5));
    });
  });

  group('from the old Privatium', () {
    final address = Uri.parse('https://abcd.supabase.co');

    Future<FakeSupabase> start(WidgetTester tester, {Set<int>? only}) async {
      final project = (await tester.runAsync(
        () => FakeSupabase.startWithOldJournal(only: only),
      ))!;
      redirect(address, to: project.address);
      return project;
    }

    Future<void> fill(
      WidgetTester tester, {
      String address = 'https://abcd.supabase.co',
      String password = oldPassword,
    }) async {
      await tester.type('Address of the project', address);
      await tester.type('Key of the project', FakeSupabase.key);
      await tester.type('Encryption key', password);
    }

    final look = find.text("See what's there");

    testWidgets('its entries are shown first, and then added', (tester) async {
      final screen = watchScreen(tester);
      final project = await start(tester);
      final test = await openJournal(tester);
      await tester.openImport('From the old Privatium');
      await fill(tester);
      await tester.scrollAndTap(look);
      await tester.see(find.textContaining(RegExp(r'^Opened \d+ of 35 texts')));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Reading your old journal'), findsOneWidget);
      expect(find.text('Step 1 of 3: Source'), findsOneWidget);
      expect(screen, [true]);

      await tester.see(find.text('Add these entries?'));
      await tester.pumpAndSettle();
      expect(screen, [true, false]);
      expect(tester.counts, {
        'To add': '6',
        'Without a time': '1',
        'Skipped': '0',
        'Left out': '6',
      });
      await tester.scrollUntilVisible(find.text('Entry 10'), 100);
      expect(tester.leftOut, contains("Entry 10: Its date can't be read."));

      await tester.add('Add 6 entries');
      expect(await test.rows(tester), hasLength(6));
      expect({for (final asked in project.asked) asked.method}, {'GET'});

      await tester.choose(find.text('Done'));
      await tester.see(find.text('Buy milk'));
      expect(find.text('Secret one'), findsNothing);
    });

    testWidgets('nothing that was typed is kept', (tester) async {
      watchScreen(tester);
      await start(tester, only: {1});
      final test = await openJournal(tester);
      await tester.openImport('From the old Privatium');
      await fill(tester);
      await tester.scrollAndTap(look);
      await tester.see(find.text('Add these entries?'));
      await tester.pumpAndSettle();
      await tester.add('Add 1 entry');

      final meta = await tester.finish(
        () => test.database.select(test.database.meta).get(),
      );
      final written = '${await test.everything(tester)} $meta';
      for (final typed in [address.host, FakeSupabase.key, oldPassword]) {
        expect(written, isNot(contains(typed)));
      }
      await tester.choose(find.text('Done'));
      await tester.openImport('From the old Privatium');
      for (final label in [
        'Address of the project',
        'Key of the project',
        'Encryption key',
      ]) {
        final field = tester.widget<EditableText>(
          find.descendant(
            of: find.widgetWithText(TextField, label),
            matching: find.byType(EditableText),
          ),
        );
        expect(field.controller.text, isEmpty, reason: label);
      }
    });

    testWidgets('what is typed wrong is said', (tester) async {
      final screen = watchScreen(tester);
      final project = await start(tester, only: {1});
      await openJournal(tester);
      await tester.openImport('From the old Privatium');

      await fill(tester, address: 'http://abcd.supabase.co');
      await tester.scrollAndTap(look);
      await tester.see(find.byType(ProblemText));
      expect(tester.problem, contains("isn't the address"));
      expect(project.asked, isEmpty);

      await fill(tester, password: 'a wrong one');
      await tester.scrollAndTap(look);
      await tester.until(
        () =>
            find.byType(ProblemText).evaluate().isNotEmpty &&
            tester.problem.contains("doesn't open this journal"),
        reason: 'the wrong key to be noticed',
      );
      expect(screen, [true, false]);
      // What was right is still there, to try again.
      expect(find.text(address.toString()), findsOneWidget);
    });

    testWidgets('leaving the page ends it', (tester) async {
      final screen = watchScreen(tester);
      await start(tester);
      final test = await openJournal(tester);
      await tester.openImport('From the old Privatium');
      await fill(tester);
      await tester.scrollAndTap(look);
      await tester.see(find.textContaining(RegExp('^Opened')));
      await tester.pressIcon('Back');
      await tester.until(
        () => screen.length == 2,
        reason: 'the screen to be let go',
      );
      await tester.pumpAndSettle();
      expect(find.text('From Diaro'), findsOneWidget);
      expect(await test.rows(tester), isEmpty);
    });

    testWidgets('so does locking the journal', (tester) async {
      final screen = watchScreen(tester);
      await start(tester);
      final test = await openJournal(tester);
      await tester.openImport('From the old Privatium');
      await fill(tester);
      await tester.scrollAndTap(look);
      await tester.see(find.textContaining(RegExp('^Opened')));
      await tester.finish(() => test.vault.lock(byHand: true));
      await tester.until(
        () => screen.length == 2,
        reason: 'the screen to be let go',
      );
      await tester.pumpAndSettle();
      expect(find.text('Unlock'), findsOneWidget);
    });
  });
}
