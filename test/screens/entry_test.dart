import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/screens/unlock_screen.dart';
import 'package:privatium/widgets/private_text_field.dart';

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
    mood: Mood.happy,
  );

  group('a new entry', () {
    testWidgets('is in the journal without pressing anything', (tester) async {
      final test = await openJournal(tester);
      final today = Day.of(DateTime.now());
      await tester.create();
      expect(find.text('Saved'), findsNothing);

      // The title can wait, and Enter goes on from it to the text.
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.writeTitle('By the sea');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text('Saving…'), findsOneWidget);
      expect(await test.rows(tester), isEmpty);
      await tester.write('We swam.');
      await tester.see(find.text('Saved'));

      final all = await test.everything(tester);
      final stored = await test.row(tester);
      expect(stored.kind, EntryKind.entry);
      expect(stored.title, 'By the sea');
      expect(stored.bodyText, 'We swam.');
      expect(jsonDecode(stored.bodyDelta), [
        {'insert': 'We swam.\n'},
      ]);
      expect(stored.entryDate, today);
      expect(stored.entryTime, isNotNull);
      expect(stored.source, EntrySource.app);

      await tester.goBack();
      await tester.see(find.text('By the sea'));
      expect(find.text('We swam.'), findsOneWidget);
      expect(find.text(emptyJournal), findsNothing);
      expect(await test.everything(tester), all);
    });

    testWidgets('is only there while it says something', (tester) async {
      final test = await openJournal(tester);
      await tester.create();
      await tester.goBack();
      expect(await test.rows(tester), isEmpty);

      await tester.create();
      await tester.writeTitle('Never mind');
      await tester.see(find.text('Saved'));
      tester.testTextInput.enterText('');
      await tester.pump();
      await tester.until(
        () => find.text('Saving…').evaluate().isEmpty,
        reason: 'for it to be gone',
      );
      expect(find.text('Saved'), findsNothing);
      expect((await test.row(tester)).deletedHlc, isNotNull);

      tester.testTextInput.enterText('On second thought');
      await tester.goBack();
      await tester.see(find.text('On second thought'));
      final stored = await test.row(tester);
      expect(stored.title, 'On second thought');
      expect(stored.deletedHlc, isNull);
    });
  });

  group('an entry', () {
    testWidgets('can be read without changing it', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      final before = await test.everything(tester);

      await tester.openEntry('By the sea');
      expect(find.text('Mon, Jun 8, 2026'), findsOneWidget);
      expect(find.text('9:00 PM'), findsOneWidget);
      expect(find.text('Happy'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 3));
      await tester.goBack();
      expect(await test.everything(tester), before);
    });

    testWidgets('stays as it is, even if this editor would write it another '
        'way', (tester) async {
      const inParts = EntryBody(
        delta: r'[{"insert":"We "}, {"insert":"swam.\n"}]',
        text: 'We swam.',
      );
      final test = await openJournal(tester, {
        'sea': sea.copyWith(body: inParts),
      });
      final before = await test.everything(tester);
      await tester.openEntry('By the sea');
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.goBack();
      expect(await test.everything(tester), before);
    });

    testWidgets('can be changed, and is saved on the way out', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      final before = await test.row(tester);

      await tester.openEntry('By the sea');
      await tester.enterText(find.byType(EditableText).first, 'By the lake');
      await tester.write(' It was cold.');
      // Right away, and pressed twice. The second must not close the journal.
      await tester.tap(find.byTooltip('Back'));
      await tester.tap(find.byTooltip('Back'));
      await tester.seeHome();
      await tester.see(find.text('By the lake'));

      final after = await test.row(tester);
      expect(after.title, 'By the lake');
      expect(after.bodyText, 'We swam. It was cold.');
      expect(after.createdAt, before.createdAt);
      expect(after.updatedHlc.compareTo(before.updatedHlc), isPositive);
      expect(after.entryDate, before.entryDate);
      expect(after.mood, Mood.happy);
    });

    testWidgets('goes on at the end after a tap below the text', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      final text = tester.getRect(find.byType(QuillEditor));

      // Next to it is not below it.
      await tester.tapAt(text.topLeft + const Offset(-8, 8));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.tapAt(text.bottomCenter + const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.write(' It was cold.');
      await tester.goBack();
      expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    });

    testWidgets('can be deleted, after a question', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.pressIcon('Delete');
      await tester.pumpAndSettle();
      expect(find.text('Delete this entry?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect((await test.row(tester)).deletedHlc, isNull);

      // What was typed last doesn't bring it back.
      await tester.write(' It was cold.');
      await tester.pressIcon('Delete');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.see(find.text(emptyJournal));
      await tester.pump(const Duration(seconds: 5));

      final tombstone = await test.row(tester);
      expect(tombstone.deletedHlc, tombstone.updatedHlc);
      expect(tombstone.title, '');
      expect(tombstone.bodyText, '');
      expect(newEntry, findsOneWidget);
    });

    testWidgets('is not shown, or saved over, if its text is damaged', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.finish(
        () => test.database.customStatement(
          "UPDATE entries SET body_delta = '[{\"insert\":3}]'",
        ),
      );
      final before = await test.everything(tester);

      await tester.tap(find.text('By the sea'));
      await tester.see(find.textContaining('is damaged'));
      expect(find.byType(QuillEditor), findsNothing);
      expect(find.byType(EditableText), findsNothing);
      await tester.pumpAndSettle();
      await tester.pressIcon('Back');
      await tester.pumpAndSettle();
      expect(await test.everything(tester), before);
    });

    testWidgets('that is gone says so', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      // Without telling the list, as if this happened just before the tap.
      await tester.finish(
        () => test.database.customStatement(
          "UPDATE entries SET deleted_hlc = updated_hlc",
        ),
      );
      await tester.tap(find.text('By the sea'));
      await tester.see(find.text('This has been deleted.'));
    });
  });

  group('when another device changes it, an open entry', () {
    testWidgets('shows that right away', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await test.getFromElsewhere(
        tester,
        'sea',
        title: 'By the lake',
        text: 'We rowed.',
      );
      final before = await test.everything(tester);
      await tester.see(find.text('By the lake'));
      expect(find.text('By the sea'), findsNothing);
      expect(find.text('We rowed.', findRichText: true), findsOneWidget);
      expect(find.text('Saved'), findsOneWidget);

      // It is the same page as before, to go on writing in.
      await tester.write(' And fished.');
      await tester.goBack();
      final row = await test.row(tester);
      expect(row.bodyText, 'We rowed. And fished.');
      expect(before, isNot(await test.everything(tester)));
      await tester.see(find.text('By the lake'));
    });

    testWidgets('changes nothing by showing it', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await test.getFromElsewhere(tester, 'sea', text: 'We rowed.');
      final before = await test.everything(tester);
      await tester.see(find.text('We rowed.', findRichText: true));
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 3));
      await tester.goBack();
      expect(await test.everything(tester), before);
    });

    testWidgets('keeps what is being typed, and that as a copy', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.write(' It was cold.');
      await test.getFromElsewhere(tester, 'sea', text: 'We rowed.');
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.text('We swam. It was cold.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Saving…'), findsOneWidget);
      await tester.see(find.text('Saved'));
      expect(
        [for (final row in await test.rows(tester)) (row.title, row.bodyText)],
        unorderedEquals([
          ('By the sea', 'We swam. It was cold.'),
          ('By the sea (conflict copy)', 'We rowed.'),
        ]),
      );
      // The page goes on from there, so the copy is made only once.
      await tester.write(' Then it rained.');
      await tester.goBack();
      expect(await test.rows(tester), hasLength(2));
    });

    testWidgets('keeps a tag that is only typed, and that as a copy', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.openDetails();
      await tester.enterText(field('Add a tag'), 'travel');
      await tester.pump();
      await test.getFromElsewhere(
        tester,
        'sea',
        title: 'By the lake',
        text: 'We rowed.',
      );
      // Long enough for the page to take in what another device did.
      await tester.wait(const Duration(seconds: 1));
      // Nothing here has changed, and the tag is still only typed.
      expect(find.text('By the sea'), findsOneWidget);
      expect(find.text('We swam.', findRichText: true), findsOneWidget);
      expect(
        tester.widget<PrivateTextField>(field('Add a tag')).controller.text,
        'travel',
      );

      await tester.goBack();
      final rows = await test.rows(tester);
      expect(
        [for (final row in rows) (row.title, row.bodyText, row.tagIds.length)],
        unorderedEquals([
          ('By the sea', 'We swam.', 1),
          ('By the lake (conflict copy)', 'We rowed.', 0),
        ]),
      );
      final tags = await tester.finish(
        () => test.database.select(test.database.tags).get(),
      );
      expect(tags.single.name, 'travel');
    });

    testWidgets('shows it once a typed tag is taken back', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.openDetails();
      await tester.enterText(field('Add a tag'), 'tra');
      await test.getFromElsewhere(
        tester,
        'sea',
        title: 'By the lake',
        text: 'We rowed.',
      );
      // Long enough for the page to take in what another device did.
      await tester.wait(const Duration(seconds: 1));
      expect(find.text('By the sea'), findsOneWidget);

      // Taking the typed tag back lets the other version in.
      await tester.enterText(field('Add a tag'), '');
      await tester.see(find.text('By the lake'));
      expect(find.text('We rowed.', findRichText: true), findsOneWidget);

      // Writing on makes no copy of what the other device wrote.
      await tester.write(' And fished.');
      await tester.goBack();
      final rows = await test.rows(tester);
      expect(
        [for (final row in rows) (row.title, row.bodyText, row.tagIds.length)],
        [('By the lake', 'We rowed. And fished.', 0)],
      );
    });

    testWidgets('shows it once a tag that is there is entered', (tester) async {
      final test = await openJournal(tester, const {}, (journal) async {
        await journal.saveEntry(
          'sea',
          sea.copyWith(tagIds: [await journal.tagNamed('travel')]),
        );
      }, 1);
      await tester.openEntry('By the sea');
      await tester.openDetails();
      await tester.enterText(field('Add a tag'), 'travel');
      await test.getFromElsewhere(
        tester,
        'sea',
        title: 'By the lake',
        text: 'We rowed.',
      );
      await tester.wait(const Duration(seconds: 1));
      expect(find.text('By the sea'), findsOneWidget);

      // Entering a tag the entry already has adds nothing, and lets the
      // other version in too.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.see(find.text('By the lake'));
      expect(find.text('We rowed.', findRichText: true), findsOneWidget);

      await tester.write(' And fished.');
      await tester.goBack();
      final rows = await test.rows(tester);
      expect(
        [for (final row in rows) (row.title, row.bodyText, row.tagIds.length)],
        [('By the lake', 'We rowed. And fished.', 1)],
      );
    });

    testWidgets('one Back leaves, with a tag typed that is already there and a '
        'change from elsewhere waiting', (tester) async {
      final test = await openJournal(tester, const {}, (journal) async {
        await journal.saveEntry(
          'sea',
          sea.copyWith(tagIds: [await journal.tagNamed('travel')]),
        );
      }, 1);
      await tester.openEntry('By the sea');
      await tester.openDetails();
      // A tag the entry already has: typing it adds nothing when leaving,
      // but emptying the field lets the other version in, if it may show
      // while the page is leaving.
      await tester.enterText(field('Add a tag'), 'travel');
      await test.getFromElsewhere(
        tester,
        'sea',
        title: 'By the lake',
        text: 'We rowed.',
      );
      // Long enough for the page to take in what another device did: it
      // must wait while the tag is only typed.
      await tester.wait(const Duration(seconds: 1));
      expect(find.text('By the sea'), findsOneWidget);

      await tester.goBack();
      final rows = await test.rows(tester);
      expect(
        [for (final row in rows) (row.title, row.bodyText, row.tagIds.length)],
        [('By the lake', 'We rowed.', 1)],
      );
    });

    testWidgets('shows every change, also if it was made on this page', (
      tester,
    ) async {
      final test = await openJournal(tester);
      await tester.create();
      await tester.writeTitle('By the sea');
      await tester.see(find.text('Saved'));
      final id = (await test.row(tester)).id;
      for (final text in ['We rowed.', 'We rowed, and fished.']) {
        await test.getFromElsewhere(tester, id, text: text);
        await tester.see(find.text(text, findRichText: true));
        expect(find.text('Saved'), findsOneWidget);
      }
      // Nobody has written anything here since, so there is nothing to save.
      final before = await test.everything(tester);
      await tester.goBack();
      expect(await test.everything(tester), before);
      expect((await test.row(tester)).bodyText, 'We rowed, and fished.');
    });

    testWidgets('keeps that as a copy, also after it was emptied here', (
      tester,
    ) async {
      final test = await openJournal(tester);
      await tester.create();
      await tester.writeTitle('By the sea');
      await tester.see(find.text('Saved'));
      final id = (await test.row(tester)).id;
      // A new entry is only in the journal while it says something.
      tester.testTextInput.enterText('');
      await tester.pump();
      expect(find.text('Saving…'), findsOneWidget);
      await tester.until(
        () => find.text('Saving…').evaluate().isEmpty,
        reason: 'for it to be gone',
      );
      expect((await test.row(tester)).deletedHlc, isNotNull);
      expect(find.text('This has been deleted.'), findsNothing);

      tester.testTextInput.enterText('In the hills');
      await tester.pump();
      await test.getFromElsewhere(tester, id, title: 'By the lake');
      await tester.goBack();
      expect([
        for (final row in await test.rows(tester)) row.title,
      ], unorderedEquals(['In the hills', 'By the lake (conflict copy)']));
    });

    testWidgets('says when it was deleted', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await test.getFromElsewhere(tester, 'sea', deleted: true);
      await tester.see(find.text('This has been deleted.'));
      await tester.pressIcon('Back');
      await tester.see(find.text(emptyJournal));
    });

    testWidgets('comes back if someone is writing in it', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.write(' It was cold.');
      await test.getFromElsewhere(tester, 'sea', deleted: true);
      await tester.goBack();
      final row = await test.row(tester);
      expect((row.bodyText, row.deletedHlc), ('We swam. It was cold.', null));
    });

    testWidgets('can still be deleted here, and leaves that as a copy', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.pressIcon('Delete');
      await tester.pumpAndSettle();
      // While the question is on the screen, and long before it is answered.
      await test.getFromElsewhere(tester, 'sea', text: 'We rowed.');
      await tester.wait(const Duration(seconds: 1));
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      await tester.until(
        () => find.text('Saved').evaluate().isEmpty,
        reason: 'for the page to close',
      );
      final live = [
        for (final row in await test.rows(tester))
          if (row.deletedHlc == null) row.bodyText,
      ];
      expect(live, ['We rowed.']);
    });

    testWidgets('can still be deleted here when it is gone already', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.pressIcon('Delete');
      await tester.pumpAndSettle();
      await test.getFromElsewhere(tester, 'sea', deleted: true);
      await tester.wait(const Duration(seconds: 1));
      await tester.choose(find.text('Delete').last);
      await tester.seeHome();
      expect((await test.row(tester)).deletedHlc, isNotNull);
    });

    testWidgets('waits with that until someone says not to delete it', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.pressIcon('Delete');
      await tester.pumpAndSettle();
      await test.getFromElsewhere(tester, 'sea', text: 'We rowed.');
      await tester.wait(const Duration(seconds: 1));
      expect(find.text('We swam.', findRichText: true), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.see(find.text('We rowed.', findRichText: true));
      expect((await test.row(tester)).bodyText, 'We rowed.');
    });
  });

  group('what was typed last is kept', () {
    Future<TestVault> writing(WidgetTester tester) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.write(' It was cold.');
      expect(find.text('Saving…'), findsOneWidget);
      return test;
    }

    testWidgets('when the journal locks', (tester) async {
      final test = await writing(tester);
      await tester.finish(test.vault.lock);
      await tester.pump();
      expect(find.byType(QuillEditor), findsNothing);
      expect(find.text('Unlock'), findsOneWidget);

      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    });

    testWidgets('when the app goes to the background', (tester) async {
      final test = await writing(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      // Not the two seconds that a change may wait otherwise.
      expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
      expect(find.text('Saved'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    testWidgets('when a change is taken back while it is saved', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      final title = find.byType(EditableText).first;
      await tester.enterText(title, 'By the lake');
      // Starts to save, and won't be done before the next line.
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.enterText(title, 'By the sea');
      await tester.goBack();
      expect((await test.row(tester)).title, 'By the sea');
    });

    testWidgets('when the app quits', (tester) async {
      final test = await writing(tester);
      final left = await tester.quit(test);
      expect(await tester.textIn(left), 'We swam. It was cold.');
    });

    testWidgets('when the app quits while it is still locking', (tester) async {
      final test = await writing(tester);
      final locking = test.vault.lock();
      await tester.pump();
      expect(find.byType(QuillEditor), findsNothing);
      final left = await tester.quit(test);
      expect(await tester.textIn(left), 'We swam. It was cold.');
      await tester.finish(() => locking);
    });

    testWidgets('when it locks by itself while the app quits', (tester) async {
      final test = await writing(tester);
      final (:holding, :release) = test.holdStorage();
      await tester.askToQuit();
      final locking = test.vault.lock();
      await tester.pump();
      expect(test.ended, isFalse);
      release();
      await tester.finish(() => Future.wait([holding, locking]));
      await tester.until(() => test.ended, reason: 'for the app to end');
      expect(find.byType(UnlockScreen), findsNothing);
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    });

    testWidgets('with a new tag, however fast someone leaves', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.openDetails();
      await tester.tap(field('Add a tag'));
      await tester.pump();
      tester.testTextInput.enterText('Lake');
      await tester.pump();
      // Without a frame in between.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.goBack();
      await tester.see(find.text('#Lake'));
      expect((await test.row(tester)).tagIds, hasLength(1));
    });

    testWidgets('on the page, when it cannot be saved', (tester) async {
      final test = await writing(tester);
      await fillDisk(tester, test);
      await tester.see(find.text('Not saved'));
      expect(find.textContaining("can't be used right now"), findsOneWidget);
      expect(find.text('Saving…'), findsNothing);

      await tester.pressIcon('Back');
      await tester.see(find.text('Leave without saving?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stay'));
      await tester.pumpAndSettle();
      expect(find.byType(QuillEditor), findsOneWidget);
      expect(find.text('Not saved'), findsOneWidget);

      await emptyDisk(tester, test);
      await tester.goBack();
      expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    });

    testWidgets('a tag that is only typed, when leaving cannot be saved', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.openDetails();
      await tester.see(find.text('Saved'));
      await fillDisk(tester, test);
      await tester.enterText(field('Add a tag'), 'travel');
      await tester.pump();

      await tester.pressIcon('Back');
      await tester.see(find.text('Leave without saving?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stay'));
      await tester.pumpAndSettle();
      expect(find.byType(QuillEditor), findsOneWidget);

      await emptyDisk(tester, test);
      await tester.goBack();
      expect((await test.row(tester)).tagIds, hasLength(1));
      final tags = await tester.finish(
        () => test.database.select(test.database.tags).get(),
      );
      expect(tags.single.name, 'travel');
    });

    testWidgets('a blank tag field is nothing when leaving', (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.openDetails();
      await fillDisk(tester, test);
      await tester.enterText(field('Add a tag'), '  ');
      await tester.pump();
      // There is nothing to ask about, and no tag is made of spaces.
      await tester.goBack();
      expect((await test.row(tester)).tagIds, isEmpty);
      expect(
        await tester.finish(
          () => test.database.select(test.database.tags).get(),
        ),
        isEmpty,
      );
    });

    testWidgets('a tag that is only typed, when locking cannot be saved', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.resize(1280, 760);
      await tester.openEntry('By the sea');
      await tester.openDetails();
      await fillDisk(tester, test);
      await tester.enterText(field('Add a tag'), 'travel');
      await tester.pump();

      await tester.command(LogicalKeyboardKey.keyL);
      await tester.see(find.text('Lock without saving?'));
      await tester.pumpAndSettle();
      await tester.choose(find.text('Stay'));
      expect(find.byType(QuillEditor), findsOneWidget);

      await emptyDisk(tester, test);
      await tester.command(LogicalKeyboardKey.keyL);
      await tester.see(find.byType(UnlockScreen));
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      expect((await test.row(tester)).tagIds, hasLength(1));
      final tags = await tester.finish(
        () => test.database.select(test.database.tags).get(),
      );
      expect(tags.single.name, 'travel');
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('unless someone leaves it behind', (tester) async {
      final test = await writing(tester);
      await fillDisk(tester, test);
      // Pressed twice, which still asks once.
      await tester.tap(find.byTooltip('Back'));
      await tester.tap(find.byTooltip('Back'));
      await tester.see(find.text('Leave without saving?'));
      expect((await test.row(tester)).bodyText, 'We swam.');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(newEntry, findsOneWidget);
      expect((await test.row(tester)).bodyText, 'We swam.');
    });

    testWidgets('or someone quits all the same', (tester) async {
      final test = await writing(tester);
      await fillDisk(tester, test);
      await tester.askToQuit();
      await tester.see(find.text('Quit without saving?'));
      expect(find.byType(QuillEditor), findsNothing);
      await tester.choose(find.text('Stay'));
      expect(find.byType(QuillEditor), findsOneWidget);

      // Also when it was being asked already, for someone who went back.
      await tester.pressIcon('Back');
      await tester.see(find.text('Leave without saving?'));
      await tester.pumpAndSettle();
      for (final button in ['Stay', 'Quit']) {
        await tester.askToQuit();
        await tester.see(find.text('Quit without saving?'));
        expect(find.text('Leave without saving?'), findsNothing);
        expect(test.ended, isFalse);
        await tester.choose(find.text(button));
        if (button == 'Stay') {
          expect(find.text('Leave without saving?'), findsOneWidget);
        }
      }
      await tester.until(() => test.ended, reason: 'for the app to end');
    });

    testWidgets('and is asked about once, on top of another dialog', (
      tester,
    ) async {
      final test = await writing(tester);
      await fillDisk(tester, test);
      await tester.openDetails();
      await tester.choose(find.byTooltip('Change the date'));
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.askToQuit();
      await tester.askToQuit();
      await tester.see(find.text('Quit without saving?'));
      await tester.askToQuit();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(DatePickerDialog), findsNothing);
      await tester.choose(find.text('Stay'));
      expect(find.text('Quit without saving?'), findsNothing);
      expect(find.byType(DatePickerDialog), findsOneWidget);
      expect(test.ended, isFalse);
      // The last request may still be trying to save.
      await tester.finish(test.vault.lock);
    });

    testWidgets('or the storage never answers', (tester) async {
      final test = await writing(tester);
      final (:holding, :release) = test.holdStorage();
      await tester.askToQuit();
      await tester.see(find.text('Quit without saving?'));
      expect(find.text('Not saved', skipOffstage: false), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.choose(find.text('Quit'));
      await tester.until(() => test.ended, reason: 'for the app to end');
      release();
      await tester.finish(() => holding);
    });

    testWidgets('and an entry that cannot be deleted stays', (tester) async {
      final test = await writing(tester);
      await fillDisk(tester, test);
      await tester.pressIcon('Delete');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.see(find.textContaining("can't be used right now"));
      await emptyDisk(tester, test);
      await tester.goBack();
      final stored = await test.row(tester);
      expect(stored.deletedHlc, isNull);
      expect(stored.bodyText, 'We swam. It was cold.');
    });
  });
}
