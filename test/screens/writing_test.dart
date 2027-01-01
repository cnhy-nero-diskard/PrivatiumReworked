import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show ChangeSource, QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/screens/entry_screen.dart';
import 'package:privatium/screens/unlock_screen.dart';
import 'package:privatium/widgets/entry_list.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/filter_panel.dart';
import 'package:privatium/widgets/rich_text.dart';
import 'package:privatium/widgets/save_problem.dart';
import 'package:privatium/widgets/word_count.dart';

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

final _toolbar = find.byType(RichTextToolbar);
final _focusMode = find.byTooltip(RegExp('^Focus mode'));
final _leaveFocusMode = find.byTooltip(RegExp('^Leave focus mode'));

/// One entry with everything that an entry can have.
Future<TestVault> _openSea(WidgetTester tester) =>
    openJournal(tester, const {}, (journal) async {
      await journal.saveEntry(
        'sea',
        EntryContent(
          kind: EntryKind.entry,
          day: const Day(2026, 6, 8),
          time: const ClockTime(21, 0),
          title: 'By the sea',
          body: plainText('We swam.'),
          mood: Mood.happy,
          folderId: await journal.createFolder(name: 'Travel', color: 1),
          tagIds: [await journal.tagNamed('lake')],
        ),
      );
    }, 1);

extension on WidgetTester {
  void placeCursor(int start, int end) => body.updateSelection(
    TextSelection(baseOffset: start, extentOffset: end),
    ChangeSource.local,
  );

  /// Covers the lower [height] of the screen, as a keyboard does.
  Future<void> raiseKeyboard(double height) async {
    view.viewInsets = FakeViewPadding(bottom: height * view.devicePixelRatio);
    await pumpAndSettle();
  }
}

void main() {
  testWidgets('a new entry starts in its text, without anything to fill in', (
    tester,
  ) async {
    final test = await openJournal(tester);
    final today = Day.of(DateTime.now());
    await tester.create();
    expect(tester.isInBody, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.byTooltip('Show details'), findsOneWidget);
    expect(field('Add a tag'), findsNothing);

    await tester.write('We swam.');
    await tester.see(find.text('Saved'));
    final row = await test.row(tester);
    expect((row.title, row.bodyText), ('', 'We swam.'));
    expect(row.entryDate, today);
    expect(row.entryTime, isNotNull);
  }, variant: _phoneAndMac);

  group('an entry', () {
    testWidgets('opens to read it, with its details in short', (tester) async {
      await _openSea(tester);
      await tester.openEntry('By the sea');
      expect(tester.testTextInput.isVisible, isFalse);
      expect(tester.isInBody, isFalse);
      for (final detail in [
        'Mon, Jun 8, 2026',
        '9:00 PM',
        'Travel',
        'Happy',
        '#lake',
      ]) {
        expect(
          find.descendant(
            of: find.byTooltip('Show details'),
            matching: find.text(detail),
          ),
          findsOneWidget,
          reason: detail,
        );
      }
      expect(find.byTooltip('Change the date'), findsNothing);

      await tester.openDetails();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.byTooltip('Change the date'), findsOneWidget);
      expect(find.byTooltip('Change the time'), findsOneWidget);
      expect(find.byTooltip('Change the folder'), findsOneWidget);
      expect(field('Add a tag'), findsOneWidget);
      // Each on its own for a screen reader.
      expect(find.bySemanticsLabel('Add a tag'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Happy\nAdd')), findsNothing);
    }, variant: _phoneAndMac);

    testWidgets('keeps the text, the cursor and every change while the details '
        'open and close', (tester) async {
      final test = await _openSea(tester);
      await tester.openEntry('By the sea');
      await tester.write(' It was cold.');
      tester.placeCursor(3, 7);
      await tester.pump();
      await tester.openDetails();
      await tester.choose(find.byTooltip('Remove the time'));
      await tester.choose(find.byTooltip('Sad'));
      expect(tester.isInBody, isTrue);
      // The focus is in here now, with something that isn't a tag yet.
      await tester.type('Add a tag', 'cold wa');
      expect(tester.isInBody, isFalse);

      await tester.choose(find.byTooltip('Hide details'));
      expect(tester.isInBody, isTrue);
      expect(
        tester.body.selection,
        const TextSelection(baseOffset: 3, extentOffset: 7),
      );
      expect(find.text('9:00 PM'), findsNothing);
      expect(find.text('Sad'), findsOneWidget);
      await tester.write('rowed');
      await tester.openDetails();
      expect(find.text('cold wa'), findsOneWidget);

      await tester.goBack();
      final row = await test.row(tester);
      expect(row.bodyText, 'We rowed. It was cold.');
      expect((row.entryTime, row.mood), (null, Mood.sad));
    }, variant: _phoneAndMac);
  });

  group('it says what is saved', () {
    testWidgets('and saves two seconds after the first change', (tester) async {
      final test = await _openSea(tester);
      await tester.openEntry('By the sea');
      Future<String> stored() async => (await tester.finish(
        () => test.database.select(test.database.entries).getSingle(),
        step: Duration.zero,
      )).bodyText;

      await tester.write(' It was');
      await tester.pump(const Duration(milliseconds: 1500));
      expect(await stored(), 'We swam.');
      // Going on doesn't put it off.
      await tester.write(' cold.');
      await tester.pump(const Duration(milliseconds: 600));
      expect(await stored(), 'We swam. It was cold.');
      await tester.see(find.text('Saved'));
    });

    testWidgets('a failed delete does not make the next change look failed', (
      tester,
    ) async {
      final test = await _openSea(tester);
      await tester.openEntry('By the sea');
      await fillDisk(tester, test);
      await tester.pressIcon('Delete');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.byType(EntryScreen), findsOneWidget);
      expect(find.text('Try again'), findsNothing);

      await emptyDisk(tester, test);
      await tester.writeTitle('By the sea!');
      expect(find.text('Saving…'), findsOneWidget);
      expect(find.text('Not saved'), findsNothing);
      expect(find.text('Try again'), findsNothing);
      await tester.see(find.text('Saved'));
      expect((await test.row(tester)).title, 'By the sea!');
    });

    testWidgets('only once the last change is too', (tester) async {
      final test = await _openSea(tester);
      await tester.openEntry('By the sea');
      await tester.write(' It was');
      final (:holding, :release) = test.holdStorage();
      await tester.pump(const Duration(milliseconds: 2100));
      await tester.write(' cold.');
      final again = test.holdStorage();
      release();
      await tester.finish(() => holding, step: Duration.zero);
      await tester.pump();
      expect(find.text('Saving…'), findsOneWidget);
      expect(find.text('Saved'), findsNothing);
      again.release();
      await tester.see(find.text('Saved'));
      expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    });

    testWidgets('and can try again', (tester) async {
      final test = await _openSea(tester);
      await tester.openEntry('By the sea');
      await fillDisk(tester, test);
      await tester.write(' It was cold.');
      await tester.see(find.text('Not saved'));
      await tester.choose(find.text('Try again'));
      await tester.see(find.text('Not saved'));
      await emptyDisk(tester, test);
      await tester.tap(find.text('Try again'));
      await tester.see(find.text('Saved'));
      expect(find.text('Try again'), findsNothing);
      expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    }, variant: _phoneAndMac);

    testWidgets('a failed save is gone when its change is taken back', (
      tester,
    ) async {
      final test = await _openSea(tester);
      await tester.openEntry('By the sea');
      await fillDisk(tester, test);
      await tester.writeTitle('By the sea!');
      await tester.see(find.text('Not saved'));
      expect(find.byType(SaveProblem), findsOneWidget);

      await tester.writeTitle('By the sea');
      await tester.see(find.text('Saved'));
      expect(find.byType(SaveProblem), findsNothing);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('also after a write that took too long', (tester) async {
      final test = await _openSea(tester);
      await tester.openEntry('By the sea');
      final (:holding, :release) = test.holdStorage();
      await tester.write(' It was cold.');
      await tester.see(find.text('Not saved'));
      release();
      await tester.finish(() => holding);
      await tester.see(find.text('Saved'));
      expect(find.text('Try again'), findsNothing);
    });
  });

  group('focus mode', () {
    testWidgets('leaves only the writing, and then all is as it was', (
      tester,
    ) async {
      final test = await _openSea(tester);
      await tester.resize(1280, 760);
      await tester.openEntry('By the sea');
      await tester.write(' It was.');
      tester.placeCursor(15, 15);
      final editor = tester.element(find.byType(QuillEditor));
      final list = tester.getRect(find.byType(EntryList));

      await tester.command(LogicalKeyboardKey.keyF, shift: true);
      for (final hidden in [
        find.byType(EntryList),
        find.byType(FilterPanel),
        find.byType(WordCount),
        find.byTooltip('Delete'),
        find.byTooltip('Show details'),
        _toolbar,
        newEntry,
      ]) {
        expect(hidden, findsNothing);
      }
      expect(find.byTooltip(RegExp('^Lock')), findsOneWidget);
      expect(entryTitle, findsOneWidget);
      expect(tester.getCenter(find.byType(QuillEditor)).dx, closeTo(640, 1));
      expect(tester.isInBody, isTrue);
      await tester.write(' cold');

      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(tester.element(find.byType(QuillEditor)), editor);
      expect(tester.isInBody, isTrue);
      expect(tester.body.selection, const TextSelection.collapsed(offset: 20));
      expect(tester.getRect(find.byType(EntryList)), list);
      expect(tester.widget<EntryTile>(find.byType(EntryTile)).isOpen, isTrue);
      expect(find.byType(FilterPanel), findsOneWidget);
      expect(_toolbar, findsOneWidget);
      await tester.see(find.text('Saved'));
      expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    }, variant: _computers);

    testWidgets('ends with the keys for something else', (tester) async {
      final test = await _openSea(tester);
      await tester.resize(1280, 760);
      await tester.openEntry('By the sea');
      Future<void> enter() async {
        await tester.choose(_focusMode);
        expect(find.byType(EntryList), findsNothing);
      }

      await enter();
      await tester.command(LogicalKeyboardKey.keyF);
      expect(find.byType(EntryList), findsOneWidget);
      expect(find.byType(QuillEditor), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(tester.isInBody, isFalse);

      await enter();
      await tester.command(LogicalKeyboardKey.bracketLeft);
      expect(find.byType(EntryList), findsOneWidget);
      expect(find.byType(QuillEditor), findsOneWidget);

      await enter();
      expect(tester.isInBody, isFalse, reason: 'nobody writes yet');
      await tester.write(' It was cold.');
      await tester.command(LogicalKeyboardKey.keyL);
      await tester.see(find.byType(UnlockScreen));
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    }, variant: _computers);

    testWidgets('is the first to go back from on a phone', (tester) async {
      await _openSea(tester);
      await tester.openEntry('By the sea');
      await tester.write(' It was cold.');
      final editor = tester.element(find.byType(QuillEditor));
      await tester.choose(_focusMode);
      expect(_toolbar, findsNothing);
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_leaveFocusMode, findsNothing);
      expect(tester.element(find.byType(QuillEditor)), editor);
      expect(_toolbar, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.seeHome();
    });

    testWidgets('doesn\'t bring up the keyboard to someone who reads', (
      tester,
    ) async {
      await _openSea(tester);
      await tester.openEntry('By the sea');
      await tester.choose(_focusMode);
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.choose(_leaveFocusMode);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('its keys work before the cursor is in it', (tester) async {
      await _openSea(tester);
      await tester.resize(1280, 760);
      await tester.openEntry('By the sea');
      expect(tester.isInBody, isFalse);
      expect(tester.isInTitle, isFalse);

      await tester.command(LogicalKeyboardKey.keyF, shift: true);
      expect(find.byType(EntryList), findsNothing);
      expect(_leaveFocusMode, findsOneWidget);
      await tester.command(LogicalKeyboardKey.keyF, shift: true);
      expect(find.byType(EntryList), findsOneWidget);
      expect(_focusMode, findsOneWidget);

      await tester.choose(_focusMode);
      expect(find.byType(EntryList), findsNothing);
      await tester.command(LogicalKeyboardKey.keyF, shift: true);
      expect(find.byType(EntryList), findsOneWidget);
    }, variant: _computers);

    testWidgets('still says what cannot be saved', (tester) async {
      final test = await _openSea(tester);
      await tester.openEntry('By the sea');
      await tester.write(' It was cold.');
      await tester.choose(_focusMode);
      await fillDisk(tester, test);
      await tester.see(find.text('Not saved'));
      expect(find.text('Try again'), findsOneWidget);
      await emptyDisk(tester, test);
      await tester.tap(find.text('Try again'));
      await tester.see(find.text('Saved'));
      expect(_leaveFocusMode, findsOneWidget);
    }, variant: _phoneAndMac);
  });

  group('what is about an entry', () {
    Rect rectOf(WidgetTester tester, Finder finder) => tester.getRect(finder);
    final details = find.byTooltip(RegExp('^(Show|Hide) details'));
    final count = find.byType(WordCount);
    final page = find.ancestor(
      of: find.byType(QuillEditor),
      matching: find.byType(SingleChildScrollView),
    );

    testWidgets('is below its words, however long they are', (tester) async {
      await openJournal(tester, {
        'sea': EntryContent(
          kind: EntryKind.entry,
          day: const Day(2026, 6, 8),
          title: 'By the sea',
          body: plainText('We swam.\n' * 80),
        ),
      });
      await tester.openEntry('By the sea');
      // Nothing is in between the title and the text.
      final gap =
          rectOf(tester, find.byType(QuillEditor)).top -
          rectOf(tester, entryTitle).bottom;
      expect(gap, inInclusiveRange(0, 24));

      void expectBelow() {
        final bottom = tester.view.physicalSize / tester.view.devicePixelRatio;
        expect(
          rectOf(tester, details).top,
          greaterThanOrEqualTo(rectOf(tester, page).bottom),
        );
        expect(
          rectOf(tester, count).top,
          greaterThanOrEqualTo(rectOf(tester, details).bottom),
        );
        expect(rectOf(tester, count).bottom, closeTo(bottom.height, 12));
      }

      expectBelow();
      expect(
        find.text('160 words · 640 characters · about 1 min to read'),
        findsOneWidget,
      );
      // On its own for a screen reader, and not the name of the page.
      final read = tester.getSemantics(find.textContaining('640 characters'));
      expect(read.label, startsWith('160 words'));
      expect(read.rect.height, lessThan(40));
      final before = rectOf(tester, details);
      await tester.drag(page, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(entryTitle.hitTestable(), findsNothing);
      expect(rectOf(tester, details), before);

      await tester.openDetails();
      expectBelow();
      for (final control in [
        find.byTooltip('Change the date'),
        find.byTooltip('Happy'),
        field('Add a tag'),
      ]) {
        expect(rectOf(tester, control).top, greaterThan(before.top - 400));
        expect(
          rectOf(tester, control).bottom,
          lessThanOrEqualTo(rectOf(tester, count).top),
        );
      }
      expect(rectOf(tester, page).height, greaterThan(150));
    }, variant: _phoneAndMac);

    testWidgets('stays there while someone writes on a phone', (tester) async {
      await _openSea(tester);
      await tester.resize(400, 800);
      await tester.openEntry('By the sea');
      await tester.write(' It was cold.');
      await tester.raiseKeyboard(300);
      expect(
        rectOf(tester, count).bottom,
        lessThanOrEqualTo(rectOf(tester, _toolbar).top),
      );
      expect(rectOf(tester, _toolbar).bottom, lessThanOrEqualTo(500));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('5 words · 21 characters'), findsOneWidget);
      // A single line, as the words need the room.
      expect(rectOf(tester, details).height, 48);
      expect(rectOf(tester, page).height, greaterThan(250));
    });

    for (final (what, size, keyboard, scale) in [
      ('a small phone', const Size(320, 568), 250.0, 1.0),
      ('large text', const Size(320, 640), 260.0, 2.0),
      ('a phone on its side', const Size(740, 360), 190.0, 1.0),
    ]) {
      testWidgets('leaves room to add a tag on $what', (tester) async {
        final test = await _openSea(tester);
        await tester.openEntry('By the sea');
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.resize(size.width, size.height);
        await tester.openDetails();
        final add = field('Add a tag');
        await tester.ensureVisible(add);
        await tester.choose(add);
        await tester.raiseKeyboard(keyboard);
        await tester.pumpAndSettle();
        await tester.enterText(add, 'cold');
        await tester.pumpAndSettle();
        final caret = tester.getRect(
          find.descendant(of: add, matching: find.byType(EditableText)),
        );
        expect(caret.top, greaterThanOrEqualTo(0));
        expect(caret.bottom, lessThanOrEqualTo(size.height - keyboard));
        expect(find.text('New tag “cold”').hitTestable(), findsOneWidget);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        await fillDisk(tester, test);
        await tester.see(find.text('Not saved'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // The words come first once someone goes on with them.
        await emptyDisk(tester, test);
        await tester.scrollAndTap(find.text('Try again'));
        await tester.see(find.text('Saved'));
        await tester.ensureVisible(find.byType(QuillEditor));
        await tester.write(' It was cold.');
        await tester.pumpAndSettle();
        // With the details still open, unless there is no room for them.
        expect(
          rectOf(tester, page).height,
          greaterThan(size.height == 568 ? 80 : 50),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('every place to write is large enough for a finger', (
    tester,
  ) async {
    await openJournal(tester);
    for (final open in [tester.create, tester.createNote]) {
      await open();
      if (open == tester.create) await tester.openDetails();
      expect(tester.getSize(entryTitle).height, greaterThanOrEqualTo(48));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.binding.handlePopRoute();
      await tester.seeHome();
      await tester.pumpAndSettle();
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('everything to write with is above the keyboard', (tester) async {
    final test = await _openSea(tester);
    await tester.openEntry('By the sea');
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.resize(320, 640);
    expect(_toolbar, findsNothing, reason: 'nobody writes yet');
    expect(find.byType(WordCount), findsOneWidget);

    await tester.ensureVisible(find.byType(QuillEditor));
    await tester.write(' It was cold.');
    await tester.raiseKeyboard(260);
    expect(tester.getRect(_toolbar).bottom, lessThanOrEqualTo(380));
    expect(find.byType(WordCount), findsNothing);
    await fillDisk(tester, test);
    await tester.see(find.text('Not saved'));
    await tester.pumpAndSettle();
    // A long story about it leaves some room for the text.
    final toolbar = tester.getRect(_toolbar);
    expect(toolbar.bottom, lessThanOrEqualTo(380));
    final page = tester.getRect(
      find.ancestor(
        of: find.byType(QuillEditor),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(page.height, greaterThan(40));
    expect(tester.takeException(), isNull);
  });
}
