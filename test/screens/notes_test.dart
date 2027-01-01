import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show ChangeSource, QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/screens/entry_screen.dart';
import 'package:privatium/screens/note_in_front.dart';
import 'package:privatium/widgets/entry_list.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/tag_field.dart';

import '../support/journal_app.dart';
import '../support/rich_text.dart';
import '../support/test_vault.dart';

const _computers = TargetPlatformVariant({
  TargetPlatform.macOS,
  TargetPlatform.windows,
});
const _phoneAndMac = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.macOS,
});

const _thought =
    'Ask the harbour office when the small ferry starts again, and whether '
    'bicycles go for free in the week before the summer';

/// A quick note in front of something, and not on a page or in a pane.
Finder get _inFront =>
    find.ancestor(of: _done, matching: find.byType(EntryScreen));
Finder get _done => find.widgetWithText(FilledButton, 'Done');
Finder get _turnInto => find.byTooltip('Turn into an entry');

/// The field for a tag, once the details are open.
Finder get _tagField => find.descendant(
  of: find.byType(TagField),
  matching: find.byType(TextField),
);

/// The names of the tags [row] has.
Future<List<String>> _tagNames(
  TestVault test,
  WidgetTester tester,
  EntryRow row,
) async {
  final tags = await tester.finish(
    () => test.database.select(test.database.tags).get(),
  );
  return [
    for (final id in row.tagIds) tags.singleWhere((t) => t.id == id).name,
  ];
}

final _sea = EntryContent(
  kind: EntryKind.entry,
  day: const Day(2026, 6, 8),
  time: const ClockTime(21, 0),
  title: 'By the sea',
  body: plainText('We swam.'),
);
const _stamps = EntryContent(
  kind: EntryKind.quickNote,
  day: Day(2026, 6, 7),
  title: 'Buy stamps',
);

/// As another app has left some.
final _withBody = EntryBody(
  delta: jsonEncode([
    {'insert': 'The '},
    {
      'insert': 'green',
      'attributes': {'bold': true},
    },
    {'insert': ' ones.\n'},
  ]),
  text: 'The green ones.',
);

extension on WidgetTester {
  bool get _isPhone => defaultTargetPlatform == TargetPlatform.android;

  Future<void> seeClosed() async {
    await until(() => _inFront.evaluate().isEmpty, reason: 'to see it closed');
    await pumpAndSettle();
  }

  /// The ways to be done with a note, by what someone does.
  Map<String, Future<void> Function()> get waysOut => {
    'Done': () => choose(_done),
    'Enter': () => testTextInput.receiveAction(TextInputAction.done),
    'outside': () => tapAt(const Offset(200, 30)),
    if (_isPhone) ...{
      'Back': binding.handlePopRoute,
      'a swipe': () =>
          fling(find.text('Quick note'), const Offset(0, 400), 2000),
    } else ...{
      'the keys for it': () => command(LogicalKeyboardKey.enter),
      'Escape': () => pressKey(LogicalKeyboardKey.escape),
      'the keys to go back': () => command(LogicalKeyboardKey.bracketLeft),
    },
  };
}

void main() {
  group('a new quick note', () {
    testWidgets('is a thought and nothing else, above the keyboard', (
      tester,
    ) async {
      final test = await openJournal(tester);
      await tester.createNote();
      expect(_inFront, findsOneWidget);
      expect(find.byType(EntryList), findsOneWidget);
      expect(tester.isInTitle, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(tester.hasEditor, isFalse);
      expect(field('Add a tag'), findsNothing);

      final line = tester.getSize(entryTitle).height;
      await tester.writeTitle(_thought);
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pumpAndSettle();
      expect(tester.getSize(entryTitle).height, greaterThan(line * 2));
      expect(tester.getRect(entryTitle).bottom, lessThan(580));
      expect(tester.getRect(_done).bottom, lessThan(580));

      // Also with all that can be added, on a small phone that lies on its side.
      await tester.openDetails();
      await tester.choose(find.byTooltip('Happy'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 160);
      await tester.resize(640, 360);
      await tester.pumpAndSettle();
      expect(tester.getRect(_done).bottom, lessThan(200));
      expect(tester.takeException(), isNull);

      await tester.choose(_done);
      await tester.seeClosed();
      final row = await test.row(tester);
      expect((row.kind, row.title), (EntryKind.quickNote, _thought));
      expect((row.bodyText, row.mood), ('', Mood.happy));
      expect(row.entryTime, isNotNull);
    });

    testWidgets('is saved, whichever way someone is done with it', (
      tester,
    ) async {
      final test = await openJournal(tester);
      final ways = [...tester.waysOut.keys];
      for (final (place, way) in ways.indexed) {
        await tester.createNote();
        await tester.writeTitle(way);
        await tester.waysOut[way]!();
        await tester.seeClosed();
        expect([
          for (final row in await test.rows(tester)) row.title,
        ], unorderedEquals(ways.take(place + 1)));
      }
    }, variant: _phoneAndMac);

    testWidgets(
      'keeps a tag that was typed but not added, however it is left',
      (tester) async {
        final test = await openJournal(tester);
        // Enter is left out: it is for the thought, and in the tag field it
        // adds the tag itself, which is tested with the details.
        final ways = [
          for (final way in tester.waysOut.keys)
            if (way != 'Enter') way,
        ];
        for (final (place, way) in ways.indexed) {
          await tester.createNote();
          await tester.writeTitle('Note $place');
          await tester.openDetails();
          await tester.enterText(_tagField, 'trip$place');
          await tester.pump();
          // The thought is saved, so only the tag is still just typed.
          await tester.see(find.text('Saved'));
          await tester.waysOut[way]!();
          await tester.pump();
          if (_inFront.evaluate().isNotEmpty) {
            // The suggestions can be in the way of the first try, such as
            // over Done. Then the way out is taken again.
            await tester.waysOut[way]!();
          }
          await tester.seeClosed();
          final row = (await test.rows(tester))
              .singleWhere((row) => row.title == 'Note $place');
          expect(await _tagNames(test, tester, row), [
            'trip$place',
          ], reason: way);
        }
      },
      variant: _phoneAndMac,
    );

    testWidgets('adds no tag for a blank tag field when it is left', (
      tester,
    ) async {
      final test = await openJournal(tester);
      await tester.createNote();
      await tester.writeTitle('No tag');
      await tester.openDetails();
      await tester.enterText(_tagField, '  ');
      await tester.pump();
      await tester.choose(_done);
      await tester.seeClosed();
      final row = await test.row(tester);
      expect(row.tagIds, isEmpty);
      expect(
        await tester.finish(
          () => test.database.select(test.database.tags).get(),
        ),
        isEmpty,
      );
    }, variant: _phoneAndMac);

    testWidgets('leaves nothing if it says nothing', (tester) async {
      final test = await openJournal(tester, {'sea': _sea});
      final before = await test.everything(tester);
      for (final MapEntry(key: way, value: leave) in tester.waysOut.entries) {
        await tester.createNote();
        await leave();
        await tester.seeClosed();
        expect(await test.everything(tester), before, reason: way);
      }
      expect(find.byType(EntryTile), findsOneWidget);
    }, variant: _phoneAndMac);

    testWidgets('stays when it cannot be saved, whatever someone does', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': _sea});
      await tester.createNote();
      await tester.writeTitle('Buy stamps');
      await fillDisk(tester, test, alsoForNew: true);
      for (final MapEntry(key: way, value: leave) in tester.waysOut.entries) {
        await leave();
        await tester.see(find.text('Leave without saving?'));
        await tester.pumpAndSettle();
        await tester.choose(find.text('Stay'));
        expect(_inFront, findsOneWidget, reason: way);
        expect(find.text('Buy stamps'), findsOneWidget);
        expect(find.text('Not saved'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        // To go on typing where it stopped.
        expect(tester.isInTitle, isTrue, reason: way);
      }
      tester.testTextInput.enterText('Buy green stamps');
      await tester.pump();
      await emptyDisk(tester, test);
      await tester.choose(_done);
      await tester.seeClosed();
      final titles = [for (final row in await test.rows(tester)) row.title];
      expect(titles, unorderedEquals(['By the sea', 'Buy green stamps']));
    }, variant: _phoneAndMac);

    testWidgets('goes only if someone gives up on it', (tester) async {
      final test = await openJournal(tester);
      await tester.createNote();
      await tester.writeTitle('Buy stamps');
      await fillDisk(tester, test, alsoForNew: true);
      await tester.choose(_done);
      await tester.see(find.text('Leave without saving?'));
      await tester.pumpAndSettle();
      await tester.choose(find.text('Leave'));
      await tester.seeClosed();
      expect(await test.rows(tester), isEmpty);
    }, variant: _phoneAndMac);

    testWidgets('can be deleted', (tester) async {
      final test = await openJournal(tester);
      await tester.createNote();
      await tester.writeTitle('Never mind');
      await tester.see(find.text('Saved'));
      await tester.choose(find.byTooltip('Delete'));
      expect(find.text('Delete this note?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.seeClosed();
      expect((await test.row(tester)).deletedHlc, isNotNull);
    }, variant: _phoneAndMac);
  });

  group('after a thought in the middle of an entry', () {
    for (final isDone in [true, false]) {
      testWidgets('it goes on at the same place '
          '${isDone ? 'when the note is there' : 'without a note'}', (
        tester,
      ) async {
        final test = await openJournal(tester, {'sea': _sea});
        if (!tester._isPhone) await tester.resize(1280, 760);
        await tester.openEntry('By the sea');
        await tester.write(' It was cold.');
        const selection = TextSelection(baseOffset: 3, extentOffset: 7);
        tester.body.updateSelection(selection, ChangeSource.local);
        await tester.pump();
        final editor = tester.element(find.byType(QuillEditor));

        if (tester._isPhone) {
          await tester.choose(newNote);
        } else {
          await tester.command(LogicalKeyboardKey.keyN, shift: true);
        }
        expect(_inFront, findsOneWidget);
        expect(tester.isInTitle, isTrue);
        if (isDone) {
          await tester.writeTitle('Buy stamps');
          tester._isPhone
              ? await tester.choose(_done)
              : await tester.command(LogicalKeyboardKey.enter);
        } else {
          await tester.waysOut['outside']!();
        }
        await tester.seeClosed();

        expect(tester.element(find.byType(QuillEditor)), editor);
        expect(tester.isInBody, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.body.selection, selection);
        await tester.write('rowed');
        await tester.pressIcon(tester._isPhone ? 'Back' : 'Close');
        await tester.seeHome();
        expect(
          [
            for (final row in await test.rows(tester))
              (row.kind, row.title, row.bodyText),
          ],
          unorderedEquals([
            (EntryKind.entry, 'By the sea', 'We rowed. It was cold.'),
            if (isDone) (EntryKind.quickNote, 'Buy stamps', ''),
          ]),
        );
      }, variant: _phoneAndMac);
    }
  });

  group('one that is there', () {
    testWidgets('opens in front of the list on a phone', (tester) async {
      final test = await openJournal(tester, {'stamps': _stamps});
      await tester.openEntry('Buy stamps');
      expect(_inFront, findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.writeTitle('Buy green stamps');
      await tester.choose(_done);
      await tester.seeClosed();
      final row = await test.row(tester);
      expect((row.id, row.title), ('stamps', 'Buy green stamps'));
    });

    testWidgets('its keys finish it in the pane, on a computer', (
      tester,
    ) async {
      await openJournal(tester, {'stamps': _stamps});
      await tester.openEntry('Buy stamps');
      expect(_inFront, findsNothing);
      await tester.tap(entryTitle);
      await tester.pumpAndSettle();
      expect(tester.isInTitle, isTrue);
      await tester.command(LogicalKeyboardKey.enter);
      await tester.seeHome();
    }, variant: _computers);

    testWidgets('keys finish one with more to it in the pane', (tester) async {
      await openJournal(tester, {'stamps': _stamps.copyWith(body: _withBody)});
      await tester.openEntry('Buy stamps');
      expect(_inFront, findsNothing);
      await tester.choose(find.byType(QuillEditor));
      expect(tester.isInBody, isTrue);
      await tester.command(LogicalKeyboardKey.enter);
      await tester.seeHome();
    }, variant: _computers);

    testWidgets('says when it was deleted on another device', (tester) async {
      final test = await openJournal(tester, {'stamps': _stamps});
      await tester.openEntry('Buy stamps');
      await test.getFromElsewhere(tester, 'stamps', deleted: true);
      await tester.see(find.text('This has been deleted.'));
      await tester.choose(find.text('Close'));
      expect(find.byType(EntryScreen), findsNothing);
    });

    testWidgets('one Done leaves, with a tag typed that is already there and a '
        'change from elsewhere waiting', (tester) async {
      final test = await openJournal(tester, const {}, (journal) async {
        await journal.saveEntry(
          'stamps',
          _stamps.copyWith(tagIds: [await journal.tagNamed('post')]),
        );
      }, 1);
      await tester.openEntry('Buy stamps');
      await tester.openDetails();
      // A tag the note already has: typing it adds nothing when leaving,
      // but emptying the field lets the other version in, if it may show
      // while the note is being finished.
      await tester.enterText(_tagField, 'post');
      await tester.pump();
      await test.getFromElsewhere(tester, 'stamps', title: 'Buy green stamps');
      // Long enough for the note to take in what another device did: it
      // must wait while the tag is only typed.
      await tester.wait(const Duration(seconds: 1));
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: entryTitle,
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        'Buy stamps',
      );

      await tester.choose(_done);
      await tester.seeClosed();
      final row = await test.row(tester);
      expect((row.title, row.tagIds.length), ('Buy green stamps', 1));
    });

    testWidgets('has a whole page if it says more, and stays as it is', (
      tester,
    ) async {
      final test = await openJournal(tester, {
        'stamps': _stamps.copyWith(body: _withBody),
      });
      final before = await test.everything(tester);
      await tester.openEntry('Buy stamps');
      expect(_inFront, findsNothing);
      expect(find.text('Quick note'), findsOneWidget);
      expect(find.text('The green ones.', findRichText: true), findsOneWidget);
      expect(find.byTooltip(RegExp('^Focus mode')), findsOneWidget);
      await tester.goBack();
      expect(await test.everything(tester), before);

      await tester.openEntry('Buy stamps');
      await tester.choose(find.byType(QuillEditor));
      tester.body.moveCursorToEnd();
      await tester.write(' Ten.');
      await tester.goBack();
      final row = await test.row(tester);
      expect(row.kind, EntryKind.quickNote);
      expect(row.bodyText, 'The green ones. Ten.');
      expect(row.bodyDelta, contains('"bold":true'));
    }, variant: _phoneAndMac);
  });

  group('a quick note becomes an entry', () {
    /// All but what is meant to change.
    Object? rest(EntryRow row) => (
      row.id,
      row.createdAt,
      row.entryDate,
      row.entryTime,
      row.title,
      row.mood,
      row.folderId,
      '${row.tagIds}',
      row.source,
    );

    for (final (name, body, time) in [
      ('with nothing but the thought', EntryBody.empty, null),
      ('with more to it', _withBody, const ClockTime(7, 5)),
    ]) {
      testWidgets('and stays the same one, $name', (tester) async {
        final test = await openJournal(tester, {'sea': _sea}, (journal) async {
          await journal.saveEntry(
            'stamps',
            _stamps.copyWith(
              body: body,
              time: () => time,
              mood: () => Mood.happy,
              folderId: () => null,
              tagIds: [await journal.tagNamed('post')],
            ),
          );
        }, 2);
        await tester.finish(() async {
          final folder = await test.journal.createFolder(
            name: 'Errands',
            color: 1,
          );
          final note = (await test.journal.readEntry('stamps'))!;
          await test.journal.saveEntry(
            'stamps',
            note.content.copyWith(folderId: () => folder),
            madeFrom: note.stamp,
          );
        });
        await tester.resize(tester._isPhone ? 400 : 1280, 900);
        final before = (await test.rows(tester))
            .singleWhere((row) => row.id == 'stamps');
        if (!tester._isPhone) {
          await tester.choose(find.text('Quick notes'));
          await tester.until(
            () => find.byType(EntryTile).evaluate().length == 1,
            reason: 'to see only the notes',
          );
        }

        await tester.openEntry('Buy stamps');
        await tester.choose(_turnInto);
        await tester.see(find.text('Saved'));
        await tester.pumpAndSettle();
        expect(_inFront, findsNothing);
        expect(_turnInto, findsNothing);
        expect(find.byType(EntryScreen), findsOneWidget);
        expect(find.text('Entry'), findsOneWidget);
        expect(tester.isInBody, isTrue);
        if (!tester._isPhone) {
          // It is no quick note, so they don't have it any more.
          await tester.until(
            () => find.byType(EntryTile).evaluate().isEmpty,
            reason: 'to see it gone',
          );
          await tester.choose(find.text('Entries'));
          await tester.until(
            () => find.byType(EntryTile).evaluate().length == 2,
            reason: 'to see it with the entries',
          );
        }

        final rows = await test.rows(tester);
        expect(rows, hasLength(2));
        final after = rows.singleWhere((row) => row.id == 'stamps');
        expect(after.kind, EntryKind.entry);
        expect(rest(after), rest(before));
        expect(after.bodyText, before.bodyText);
        expect(jsonDecode(after.bodyDelta), jsonDecode(before.bodyDelta));

        await tester.finish(test.vault.lock);
        await tester.finish(() => test.vault.unlockWithPassword(testPassword));
        await tester.see(find.text('Buy stamps'));
        await tester.openEntry('Buy stamps');
        expect(find.text('Entry'), findsOneWidget);
        expect(find.text('Errands'), findsWidgets);
      }, variant: _phoneAndMac);
    }

    testWidgets(
      'keeps a tag that was typed but not added, when it becomes an entry',
      (tester) async {
        final test = await openJournal(tester);
        await tester.createNote();
        await tester.writeTitle('In the hills');
        await tester.openDetails();
        await tester.enterText(_tagField, 'travel');
        await tester.pump();
        await tester.choose(_turnInto);
        await tester.seeClosed();
        await tester.see(find.text('Saved'));
        final row = await test.row(tester);
        expect(row.kind, EntryKind.entry);
        expect(await _tagNames(test, tester, row), ['travel']);
      },
      variant: _phoneAndMac,
    );

    testWidgets('while it is still being written', (tester) async {
      final test = await openJournal(tester, {'sea': _sea});
      if (!tester._isPhone) {
        await tester.resize(1280, 900);
        await tester.openEntry('By the sea');
        await tester.write(' It was cold.');
      }
      await tester.choose(newNote);
      await tester.writeTitle('In the hills');
      await tester.openDetails();
      await tester.choose(find.byTooltip('Happy').last);
      await tester.choose(_turnInto);
      await tester.seeClosed();
      await tester.see(find.text('Saved'));
      expect(find.byType(EntryScreen), findsOneWidget);
      expect(find.text('In the hills'), findsWidgets);
      expect(find.byTooltip('Hide details'), findsOneWidget);

      await tester.write('We walked.');
      tester._isPhone
          ? await tester.pressIcon('Back')
          : await tester.pressIcon('Close');
      await tester.seeHome();
      expect(
        [
          for (final row in await test.rows(tester))
            (row.kind, row.title, row.bodyText, row.mood),
        ],
        unorderedEquals([
          (
            EntryKind.entry,
            'By the sea',
            tester._isPhone ? 'We swam.' : 'We swam. It was cold.',
            null,
          ),
          (EntryKind.entry, 'In the hills', 'We walked.', Mood.happy),
        ]),
      );
    }, variant: _phoneAndMac);

    testWidgets('and keeps everything if that cannot be saved', (tester) async {
      final test = await openJournal(tester);
      await tester.createNote();
      await tester.writeTitle('In the hills');
      await tester.see(find.text('Saved'));
      await fillDisk(tester, test, alsoForNew: true);
      await tester.choose(_turnInto);
      await tester.see(find.text('Not saved'));
      expect((await test.row(tester)).kind, EntryKind.quickNote);
      await tester.write('We walked.');
      await emptyDisk(tester, test);
      await tester.tap(find.text('Try again'));
      await tester.see(find.text('Saved'));
      final row = await test.row(tester);
      expect((row.kind, row.bodyText), (EntryKind.entry, 'We walked.'));
    }, variant: _phoneAndMac);
  });

  group('on a computer', () {
    testWidgets('it is where there is room for it', (tester) async {
      await openJournal(tester, {'sea': _sea});
      for (final (width, height) in [
        (1280.0, 760.0),
        (900.0, 600.0),
        (560.0, 400.0),
        (320.0, 300.0),
      ]) {
        await tester.resize(width, height);
        await tester.command(LogicalKeyboardKey.keyN, shift: true);
        await tester.see(_done);
        await tester.writeTitle(_thought);
        await tester.openDetails();
        final window = Offset.zero & Size(width, height);
        final card = tester.getRect(_inFront);
        expect(window.expandToInclude(card), window, reason: '$window');
        expect(card.width, lessThanOrEqualTo(440));
        final done = tester.getRect(_done);
        expect(card.expandToInclude(done), card, reason: '$window');
        if (width == 1280) {
          final list = tester.getRect(find.byType(EntryList));
          expect(card.right, closeTo(list.right, 16));
          expect(card.top, greaterThan(tester.getRect(newNote).bottom - 1));
        }
        expect(tester.takeException(), isNull);
        await tester.command(LogicalKeyboardKey.enter);
        await tester.seeClosed();
      }
    }, variant: _computers);

    testWidgets('there is one at a time, and other keys wait for it', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': _sea});
      await tester.resize(1280, 760);
      await tester.command(LogicalKeyboardKey.keyN, shift: true);
      await tester.writeTitle('Buy stamps');
      await tester.command(LogicalKeyboardKey.keyN, shift: true);
      expect(find.byType(NotePopover), findsOneWidget);
      expect(find.text('Buy stamps'), findsOneWidget);
      expect(tester.isInTitle, isTrue);

      // Tab stays in there.
      final focus = FocusScope.of(tester.element(_done));
      for (var presses = 0; presses < 12; presses++) {
        await tester.pressKey(LogicalKeyboardKey.tab);
        expect(primaryFocus!.nearestScope, focus);
      }

      // The search and a new entry come after it.
      await tester.command(LogicalKeyboardKey.keyF);
      await tester.seeClosed();
      tester.testTextInput.enterText('stamps');
      await tester.see(find.byType(EntryTile));
      expect((await test.rows(tester)), hasLength(2));
      await tester.command(LogicalKeyboardKey.keyN, shift: true);
      await tester.writeTitle('Post them');
      await tester.command(LogicalKeyboardKey.keyN);
      await tester.until(() => tester.hasEditor, reason: 'for the new entry');
      await tester.pumpAndSettle();
      expect(find.byType(NotePopover), findsNothing);
      expect(tester.isInBody, isTrue);
      expect((await test.rows(tester)), hasLength(3));
    }, variant: _computers);

    testWidgets('one that cannot be saved keeps an entry from opening', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': _sea});
      await tester.resize(1280, 760);
      await tester.command(LogicalKeyboardKey.keyN, shift: true);
      await tester.writeTitle('Buy stamps');
      await fillDisk(tester, test, alsoForNew: true);
      await tester.command(LogicalKeyboardKey.keyN);
      await tester.see(find.text('Leave without saving?'));
      await tester.pumpAndSettle();
      await tester.choose(find.text('Stay'));
      expect(find.byType(EntryScreen), findsOneWidget);
      expect(_inFront, findsOneWidget);
      expect(find.text('Buy stamps'), findsOneWidget);
    }, variant: _computers);

    testWidgets('nor does an entry that cannot be saved go after the note', (
      tester,
    ) async {
      final test = await openJournal(tester, {'sea': _sea});
      await tester.resize(1280, 760);
      await tester.openEntry('By the sea');
      await tester.write(' It was cold.');
      await fillDisk(tester, test);
      await tester.command(LogicalKeyboardKey.keyN, shift: true);
      await tester.writeTitle('Buy stamps');
      await tester.command(LogicalKeyboardKey.keyN);
      await tester.see(find.text('Leave without saving?'));
      await tester.pumpAndSettle();
      expect(_inFront, findsNothing);
      await tester.choose(find.text('Stay'));
      expect(tester.isInBody, isTrue);
      expect(find.text('By the sea'), findsWidgets);
      expect((await test.rows(tester)), hasLength(2));
    }, variant: _computers);

    testWidgets('Escape ends a letter first, and then the note', (
      tester,
    ) async {
      final test = await openJournal(tester);
      // As after an accent, before the letter that it is for.
      void typeAccent(String before) => tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: '$before´',
          selection: TextSelection.collapsed(offset: before.length + 1),
          composing: TextRange(start: before.length, end: before.length + 1),
        ),
      );
      await tester.command(LogicalKeyboardKey.keyN, shift: true);
      await tester.writeTitle('Caf');
      typeAccent('Caf');
      await tester.pump();
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(_inFront, findsOneWidget);
      expect(tester.isInTitle, isTrue);
      expect(find.text('Caf´'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeClosed();
      expect((await test.row(tester)).title, 'Caf´');

      // And in the text of an entry.
      await tester.command(LogicalKeyboardKey.keyN);
      await tester.see(find.byType(QuillEditor));
      await tester.pumpAndSettle();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '´\n',
          selection: TextSelection.collapsed(offset: 1),
          composing: TextRange(start: 0, end: 1),
        ),
      );
      await tester.pump();
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(find.byType(QuillEditor), findsOneWidget);
      expect(tester.isInBody, isTrue);
      expect(tester.body.words, '´\n');
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeHome();
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('a letter that is not finished keeps its keys', (tester) async {
      await openJournal(tester);
      await tester.command(LogicalKeyboardKey.keyN, shift: true);
      await tester.writeTitle('Caf');
      // As in the test of the other fields: the Mac gets these first, and here
      // it doesn't answer.
      for (final key in [LogicalKeyboardKey.escape, LogicalKeyboardKey.enter]) {
        expect(await KeyEventSimulator.simulateKeyDownEvent(key), isFalse);
        await KeyEventSimulator.simulateKeyUpEvent(key);
        await tester.pumpAndSettle();
        expect(_inFront, findsOneWidget);
        expect(tester.isInTitle, isTrue);
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });
}
