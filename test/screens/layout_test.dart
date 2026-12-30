import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/screens/entry_screen.dart';
import 'package:privatium/screens/settings_screen.dart';
import 'package:privatium/screens/unlock_screen.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/widgets/biometrics.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/filter_panel.dart';
import 'package:privatium/widgets/private_text_field.dart';

import '../support/journal_app.dart';
import '../support/test_vault.dart';

const _computers = TargetPlatformVariant({
  TargetPlatform.macOS,
  TargetPlatform.windows,
});

/// Four entries, two of them in Travel.
Future<TestVault> _openFew(WidgetTester tester) =>
    openJournal(tester, const {}, (journal) async {
      final travel = await journal.createFolder(name: 'Travel', color: 1);
      for (final (place, title) in [
        'Lighthouse',
        'Night train',
        'First week',
        'Light bulbs',
      ].indexed) {
        await journal.saveEntry(
          title,
          EntryContent(
            kind: EntryKind.entry,
            day: Day(2026, 9, 20 - place),
            title: title,
            body: plainText('It was light out.'),
            folderId: place < 2 ? travel : null,
            tagIds: [await journal.tagNamed('tag $place')],
          ),
        );
      }
    }, 4);

/// How well one color can be seen on another. A picture needs 3.
double _contrast(Color color, Color behind) {
  final [dark, light] = [color.computeLuminance(), behind.computeLuminance()]
    ..sort();
  return (light + 0.05) / (dark + 0.05);
}

extension on WidgetTester {
  /// Changes the size of the window, in logical pixels.
  Future<void> resize(double width, double height) async {
    view.physicalSize = Size(width, height) * view.devicePixelRatio;
    await pumpAndSettle();
  }

  /// Presses [key] together with Cmd on a Mac, and with Ctrl elsewhere.
  Future<void> command(LogicalKeyboardKey key, {bool shift = false}) async {
    final held = [
      defaultTargetPlatform == TargetPlatform.macOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft,
      if (shift) LogicalKeyboardKey.shiftLeft,
    ];
    for (final each in held) {
      await sendKeyDownEvent(each);
    }
    await sendKeyEvent(key);
    for (final each in held.reversed) {
      await sendKeyUpEvent(each);
    }
    await pumpAndSettle();
  }

  Future<void> pressKey(LogicalKeyboardKey key) async {
    await sendKeyEvent(key);
    await pumpAndSettle();
  }

  /// The title of the entry in the list that has the focus.
  String? get focused => primaryFocus?.context
      ?.findAncestorWidgetOfExactType<EntryTile>()
      ?.entry
      .title
      .replaceAll(RegExp('[\x02\x03]'), '');

  Future<void> seeTitles(int count) async {
    await until(
      () => find.byType(EntryTile).evaluate().length == count,
      reason: 'to see $count entries',
    );
    await pumpAndSettle();
  }
}

Finder get _words => find.byType(PrivateTextField);
Finder get _page => find.byType(EntryScreen);

void main() {
  group('on a phone', () {
    testWidgets('everything to press is where a thumb gets to', (tester) async {
      await _openFew(tester);
      await tester.choose(find.text('Not now'));
      final buttons = find.byWidgetPredicate(
        (each) =>
            each is FloatingActionButton ||
            // A month has its calendar next to its name.
            each is IconButton && !each.tooltip!.startsWith('Find a day in '),
      );
      expect(buttons, findsNWidgets(6));
      for (final button in buttons.evaluate()) {
        final place = tester.getRect(find.byWidget(button.widget));
        expect(place.top, greaterThan(900 * 0.8), reason: '${button.widget}');
      }
      for (final guideline in [
        androidTapTargetGuideline,
        labeledTapTargetGuideline,
        textContrastGuideline,
      ]) {
        await expectLater(tester, meetsGuideline(guideline));
      }

      // Also what they open.
      await tester.choose(find.byTooltip('Filter'));
      await tester.see(find.text('Show 4 entries'));
      expect(
        tester.getRect(find.text('Show 4 entries')).top,
        greaterThan(900 * 0.8),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.choose(find.widgetWithText(ChoiceChip, 'Travel'));
      await tester.see(find.text('Show 2 entries'));
      await tester.choose(find.text('Show 2 entries'));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });

    testWidgets('the search is right above the keyboard', (tester) async {
      await _openFew(tester);
      await tester.choose(find.byTooltip('Search'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 330);
      tester.testTextInput.enterText('light');
      await tester.see(find.text('4 entries'));
      await tester.pumpAndSettle();
      expect(tester.getRect(_words).bottom, inInclusiveRange(540, 570));
      expect(tester.getRect(find.text('4 entries')).bottom, lessThan(520));
    });

    testWidgets('there is something to see when it lies on its side', (
      tester,
    ) async {
      await _openFew(tester);
      await tester.resize(740, 360);
      await tester.choose(find.byTooltip('Search'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      tester.testTextInput.enterText('lighth');
      await tester.seeTitles(1);
      final list = tester.getRect(find.byType(CustomScrollView));
      expect(tester.getRect(_words).bottom, lessThanOrEqualTo(160));
      expect(
        tester.getRect(find.text('Lighthouse')).bottom,
        lessThan(list.bottom),
      );
    });

    testWidgets('every filter can be reached when it lies on its side', (
      tester,
    ) async {
      await _openFew(tester);
      await tester.resize(740, 360);
      await tester.choose(find.byTooltip('Search'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      tester.testTextInput.enterText('light');
      await tester.see(find.text('Lighthouse'));
      // What is found can be scrolled to, however little is in view.
      await tester.dragUntilVisible(
        find.text('Light bulbs').hitTestable(),
        find.byType(CustomScrollView),
        const Offset(0, -40),
      );

      // The keyboard makes way for the filters, of which the last are the tags.
      await tester.choose(find.byTooltip('Filter'));
      expect(tester.testTextInput.isVisible, isFalse);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      final show = find.widgetWithText(FilledButton, 'Show 4 entries');
      expect(show.hitTestable(), findsOneWidget);
      final last = find.widgetWithText(FilterChip, 'tag 3');
      await tester.dragUntilVisible(
        last.hitTestable(),
        find.ancestor(
          of: find.byType(FilterPanel),
          matching: find.byType(SingleChildScrollView),
        ),
        const Offset(0, -40),
      );
      await tester.choose(last);
      final showOne = find.widgetWithText(FilledButton, 'Show 1 entry');
      await tester.see(showOne);
      expect(tester.getSize(showOne).height, greaterThanOrEqualTo(48));
      await tester.choose(find.text('Show 1 entry').hitTestable());
      expect(find.byType(EntryTile), findsOneWidget);
      expect(find.text('light'), findsWidgets);
    });

    testWidgets('the ways to write stand out, and all can be told apart', (
      tester,
    ) async {
      for (final brightness in Brightness.values) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        if (find.byType(EntryTile).evaluate().isEmpty) await _openFew(tester);
        await tester.pumpAndSettle();
        final entry = tester.widget<FloatingActionButton>(
          find.byType(FloatingActionButton),
        );
        final note = tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.sticky_note_2_outlined),
        );
        for (final (icon, behind) in [
          (entry.foregroundColor!, entry.backgroundColor!),
          (
            note.style!.foregroundColor!.resolve({})!,
            note.style!.backgroundColor!.resolve({})!,
          ),
        ]) {
          expect(
            _contrast(icon, behind),
            greaterThan(3),
            reason: '$brightness $icon',
          );
        }
      }
    });

    testWidgets('large text fits on a small screen', (tester) async {
      await _openFew(tester);
      // Anything that doesn't fit is an error.
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.resize(320, 568);
      await tester.choose(find.byTooltip('Filter'));
      await tester.scrollAndTap(find.widgetWithText(ChoiceChip, 'Travel'));
      await tester.see(find.text('Show 2 entries'));
      await tester.choose(find.text('Show 2 entries'));
      await tester.choose(find.byTooltip('Search'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      tester.testTextInput.enterText('light');
      await tester.see(find.text('2 entries'));
      await tester.pumpAndSettle();
      // There is no room for these words, so they are said.
      expect(find.text('Clear filters'), findsNothing);
      await tester.choose(find.byTooltip('Clear filters'));
      await tester.see(find.text('4 entries'));
    });
  });

  group('on a computer', () {
    testWidgets('the filters are next to the list', (tester) async {
      await _openFew(tester);
      await tester.resize(1100, 760);
      expect(find.byTooltip('Filter'), findsNothing);
      final panel = tester.getRect(find.byType(FilterPanel));
      final list = tester.getRect(find.byType(CustomScrollView));
      expect(panel.right, lessThanOrEqualTo(list.left));

      await tester.tap(find.widgetWithText(ChoiceChip, 'Travel'));
      await tester.seeTitles(2);
      expect(find.text('2 entries'), findsOneWidget);
    }, variant: _computers);

    testWidgets('they are behind a button in a narrow window', (tester) async {
      await _openFew(tester);
      await tester.resize(500, 700);
      expect(find.byType(FilterPanel), findsNothing);
      await tester.choose(find.byTooltip('Filter'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Travel'));
      await tester.seeTitles(2);

      // Escape takes away the filters in front of the list, and then the search.
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(find.byType(FilterPanel), findsNothing);
      expect(find.widgetWithText(Badge, '1'), findsOneWidget);

      // Making the window wider with the filters open doesn't lose anything.
      await tester.choose(find.byTooltip('Filter'));
      await tester.resize(1000, 700);
      expect(find.byType(FilterPanel), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Travel'))
            .selected,
        isTrue,
      );
      await tester.resize(360, 400);
    }, variant: _computers);

    testWidgets('there are keys for everything', (tester) async {
      final test = await _openFew(tester);
      await tester.resize(1100, 760);

      await tester.command(LogicalKeyboardKey.keyN);
      await tester.see(_page);
      await tester.pumpAndSettle();
      tester.testTextInput.enterText('Written without a mouse');
      await tester.pump();
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeHome();
      await tester.seeTitles(5);

      await tester.command(LogicalKeyboardKey.keyN, shift: true);
      await tester.see(find.text("What's on your mind?"));
      await tester.pumpAndSettle();
      await tester.command(LogicalKeyboardKey.bracketLeft);
      await tester.seeHome();

      // From the search to what it found, and from there to an entry and back.
      await tester.command(LogicalKeyboardKey.keyF);
      tester.testTextInput.enterText('light');
      await tester.seeTitles(4);
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      expect(tester.focused, 'Lighthouse');
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      expect(tester.focused, 'Night train');
      await tester.pressKey(LogicalKeyboardKey.enter);
      await tester.see(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(PrivateTextField, 'Night train'),
        findsOneWidget,
      );
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeHome();
      expect(tester.focused, 'Night train');
      await tester.pressKey(LogicalKeyboardKey.arrowUp);
      expect(tester.focused, 'Lighthouse');

      // The search is still there, to type another one over it.
      await tester.command(LogicalKeyboardKey.keyF);
      final field = tester.widget<PrivateTextField>(_words);
      expect(field.focusNode!.hasPrimaryFocus, isTrue);
      expect(field.controller.selection.textInside('light'), 'light');
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeTitles(5);
      expect(field.controller.text, isEmpty);

      // Nothing has the focus now, so the arrow starts with the list.
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      expect(tester.focused, 'Written without a mouse');

      await tester.command(LogicalKeyboardKey.comma);
      expect(find.byType(SettingsScreen), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(find.byType(SettingsScreen), findsNothing);

      await tester.command(LogicalKeyboardKey.keyL);
      expect(test.vault.status, VaultStatus.locked);
    }, variant: _computers);

    testWidgets('Tab goes from the search to what it found', (tester) async {
      await _openFew(tester);
      await tester.resize(500, 700);
      await tester.see(find.byType(BiometricOffer));
      await tester.see(find.text('Not now'));
      await tester.command(LogicalKeyboardKey.keyF);
      tester.testTextInput.enterText('lighth');
      await tester.seeTitles(1);

      // The offer is hidden now, and nobody could tell that it has the focus.
      final stops = <String?>[];
      for (var times = 0; times < 12; times++) {
        await tester.pressKey(LogicalKeyboardKey.tab);
        final button = primaryFocus!.context!;
        expect(
          button.findAncestorWidgetOfExactType<BiometricOffer>(),
          isNull,
          reason: 'stop ${times + 1}',
        );
        stops.add(tester.focused);
      }
      expect(stops, contains('Lighthouse'));
    }, variant: _computers);

    testWidgets('Escape closes only what is in front', (tester) async {
      await _openFew(tester);
      await tester.resize(1100, 760);
      await tester.openEntry('First week');

      Future<void> escapeFrom(Finder front, {required String reason}) async {
        expect(front, findsWidgets, reason: reason);
        await tester.pressKey(LogicalKeyboardKey.escape);
        expect(front, findsNothing, reason: reason);
        expect(_page, findsOneWidget, reason: reason);
      }

      await tester.choose(find.byTooltip('Delete'));
      await escapeFrom(find.byType(AlertDialog), reason: 'a question');
      await tester.choose(find.byTooltip('Change the date'));
      await escapeFrom(find.byType(DatePickerDialog), reason: 'the calendar');
      await tester.choose(find.byTooltip('Change the folder'));
      await escapeFrom(find.text('New folder…'), reason: 'a menu');
      await tester.type('Add a tag', 'tag');
      await tester.pumpAndSettle();
      await escapeFrom(find.text('New tag “tag”'), reason: 'the suggestions');

      // The menu of the editor.
      await tester.tapAt(
        tester.getTopLeft(find.byType(QuillEditor)) + const Offset(40, 12),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      await escapeFrom(
        find.textContaining(RegExp('select all', caseSensitive: false)),
        reason: 'the menu of the text',
      );

      // There is nothing in front any more.
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeHome();
    }, variant: _computers);

    testWidgets('a Mac gets the keys in a text before the app', (tester) async {
      await _openFew(tester);
      await tester.resize(1100, 760);

      // Someone may be in the middle of a character, such as é or a Japanese
      // one, and choose it with the arrows or take it back with Escape. The Mac
      // then keeps the key to itself. Here it does so by not answering, as it
      // does in other tests.
      Future<void> pressIn(Finder field, LogicalKeyboardKey key) async {
        await tester.choose(field);
        final before = primaryFocus;
        expect(await KeyEventSimulator.simulateKeyDownEvent(key), isFalse);
        await KeyEventSimulator.simulateKeyUpEvent(key);
        await tester.pumpAndSettle();
        expect(field, findsOneWidget);
        expect(primaryFocus, before);
      }

      await tester.enterText(_words, 'light');
      await pressIn(_words, LogicalKeyboardKey.escape);
      await pressIn(_words, LogicalKeyboardKey.arrowDown);
      expect(find.widgetWithText(PrivateTextField, 'light'), findsOneWidget);
      await tester.openEntry('First week');
      for (final field in [
        find.widgetWithText(PrivateTextField, 'First week'),
        find.byType(QuillEditor),
        find.widgetWithText(PrivateTextField, 'Add a tag'),
      ]) {
        await pressIn(field, LogicalKeyboardKey.escape);
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('the keys to lock work everywhere, and nothing gets lost', (
      tester,
    ) async {
      final test = await _openFew(tester);
      await tester.openEntry('First week');
      await tester.enterText(find.byType(PrivateTextField).first, 'New title');
      await tester.choose(find.byTooltip('Delete'));
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.command(LogicalKeyboardKey.keyL);
      await tester.see(find.byType(UnlockScreen));
      expect(test.vault.status, VaultStatus.locked);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      await tester.see(find.text('New title'));
      expect(find.byType(EntryTile), findsNWidgets(4));
    }, variant: _computers);

    testWidgets('and hide everything at once, while it is saved', (
      tester,
    ) async {
      final test = await _openFew(tester);
      await tester.openEntry('First week');
      await tester.enterText(_words.first, 'New title');
      await tester.choose(find.byTooltip('Change the date'));
      final (:holding, :release) = test.holdStorage();

      await tester.command(LogicalKeyboardKey.keyL);
      expect(_page, findsNothing);
      expect(find.byType(DatePickerDialog), findsNothing);
      // Nothing brings it back, whatever someone presses.
      await tester.command(LogicalKeyboardKey.keyL);
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_page, findsNothing);
      expect(find.byType(DatePickerDialog), findsNothing);

      release();
      await tester.finish(() => holding);
      await tester.see(find.byType(UnlockScreen));
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      await tester.see(find.text('New title'));
    }, variant: _computers);

    testWidgets('and keep a folder that was just being made', (tester) async {
      final test = await _openFew(tester);
      await tester.openEntry('First week');
      await tester.enterText(_words.first, 'New title');
      await tester.choose(find.byTooltip('Change the folder'));
      await tester.choose(find.text('New folder…'));
      final (:holding, :release) = test.holdStorage();
      await tester.type('Name', 'Garden');
      await tester.choose(find.text('Save'));
      await tester.command(LogicalKeyboardKey.keyL);
      expect(find.text('Garden'), findsNothing);
      release();
      await tester.finish(() => holding);
      await tester.see(find.byType(UnlockScreen));
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      await tester.see(find.text('New title'));
      expect(
        find.descendant(
          of: find.byType(EntryTile),
          matching: find.text('Garden'),
        ),
        findsOneWidget,
      );
    }, variant: _computers);

    testWidgets('and ask first if it cannot be saved', (tester) async {
      final test = await _openFew(tester);
      await tester.openEntry('First week');
      await tester.enterText(_words.first, 'New title');
      await fillDisk(tester, test);
      final closed = test.database.closed;

      // Also when they are pressed twice, and when it was being asked already,
      // for someone who went back.
      for (final isLeaving in [false, true]) {
        if (isLeaving) {
          await tester.tap(find.byTooltip('Back'));
          await tester.see(find.text('Leave without saving?'));
          await tester.pumpAndSettle();
        }
        await tester.command(LogicalKeyboardKey.keyL);
        await tester.command(LogicalKeyboardKey.keyL);
        await tester.see(find.text('Lock without saving?'));
        await tester.pumpAndSettle();
        expect(_page, findsNothing, reason: 'the question is all there is');
        expect(find.byType(AlertDialog), findsOneWidget);
        await (isLeaving
            ? tester.choose(find.text('Stay'))
            : tester.pressKey(LogicalKeyboardKey.escape));
        expect(find.text('Lock without saving?'), findsNothing);
        expect(find.text('New title'), findsOneWidget);
        expect(test.vault.status, VaultStatus.unlocked);
        if (isLeaving) {
          await tester.see(find.text('Leave without saving?'));
        } else {
          // To go on typing where it stopped.
          final title = tester.widget<EditableText>(find.text('New title'));
          expect(title.focusNode.hasPrimaryFocus, isTrue);
        }
      }

      await tester.command(LogicalKeyboardKey.keyL);
      await tester.see(find.text('Lock without saving?'));
      // Twice, as someone in a hurry does.
      await tester.tap(find.text('Lock'));
      await tester.tap(find.text('Lock'));
      await tester.see(find.byType(UnlockScreen));
      expect(test.vault.status, VaultStatus.locked);
      await tester.finish(() => closed);
    }, variant: _computers);

    testWidgets('and keep other keys from what they hide', (tester) async {
      final test = await _openFew(tester);
      await tester.openEntry('First week');
      await tester.enterText(_words.first, 'New title');
      await fillDisk(tester, test);
      Future<void> lock() async {
        await tester.command(LogicalKeyboardKey.keyL);
        await tester.see(find.text('Lock without saving?'));
        await tester.pumpAndSettle();
        expect(tester.testTextInput.hasAnyClients, isFalse);
      }

      // A dialog opens there, and wants the focus. This one comes along with
      // what hides it, and the next one after it.
      await tester.tap(find.text('Add a time'));
      await lock();
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(find.text('Lock without saving?'), findsNothing);
      expect(find.byType(TimePickerDialog), findsOneWidget);
      await tester.choose(find.text('Cancel'));
      await tester.choose(find.byTooltip('Change the folder'));
      await tester.tap(find.text('New folder…'));
      await lock();
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(find.text('Lock without saving?'), findsNothing);
      expect(tester.testTextInput.hasAnyClients, isTrue);
      await tester.type('Name', 'Garden');

      // It closes there, and gives the focus to its page.
      await tester.tap(find.text('Save'));
      await lock();
      // Back means to stay, as in every question.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      await tester.see(find.text('Garden'));
    }, variant: _computers);

    testWidgets('and let someone quit instead', (tester) async {
      final test = await _openFew(tester);
      await tester.openEntry('First week');
      await tester.enterText(_words.first, 'New title');
      await fillDisk(tester, test);
      for (final button in ['Stay', 'Quit']) {
        await tester.command(LogicalKeyboardKey.keyL);
        await tester.see(find.text('Lock without saving?'));
        await tester.askToQuit();
        await tester.see(find.text('Quit without saving?'));
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(test.ended, isFalse);
        await tester.choose(find.text(button));
        expect(find.byType(AlertDialog), findsNothing);
      }
      await tester.until(() => test.ended, reason: 'for the app to end');
    }, variant: _computers);

    testWidgets('and ask in time, however often they are pressed', (
      tester,
    ) async {
      final test = await _openFew(tester);
      await tester.openEntry('First week');
      await tester.enterText(_words.first, 'New title');
      final closed = test.database.closed;
      final (:holding, :release) = test.holdStorage();
      var presses = 0;
      while (find.byType(AlertDialog).evaluate().isEmpty) {
        expect(presses++, lessThan(8), reason: 'it should have asked by now');
        await tester.command(LogicalKeyboardKey.keyL);
        await tester.askToQuit();
        await tester.pump(const Duration(seconds: 3));
      }
      expect(presses, greaterThan(1));
      expect(find.text('Quit without saving?'), findsOneWidget);
      // It only changes what is asked, and doesn't start all over.
      await tester.command(LogicalKeyboardKey.keyL);
      await tester.pumpAndSettle();
      expect(find.text('Lock without saving?'), findsOneWidget);
      release();
      await tester.finish(() => holding);
      await tester.choose(find.text('Lock'));
      await tester.see(find.byType(UnlockScreen));
      expect(test.ended, isFalse);
      await tester.finish(() => closed);
    }, variant: _computers);

    testWidgets('and let someone quit while it is saved', (tester) async {
      final test = await _openFew(tester);
      await tester.openEntry('First week');
      await tester.enterText(_words.first, 'New title');
      final (:holding, :release) = test.holdStorage();
      await tester.command(LogicalKeyboardKey.keyL);
      await tester.askToQuit();
      expect(test.ended, isFalse);
      release();
      await tester.finish(() => holding);
      await tester.until(() => test.ended, reason: 'for the app to end');
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      await tester.see(find.text('New title', skipOffstage: false));
    }, variant: _computers);

    testWidgets('and still do after a question that nobody answered', (
      tester,
    ) async {
      final test = await _openFew(tester);
      await tester.openEntry('First week');
      await tester.enterText(_words.first, 'New title');
      await fillDisk(tester, test);
      await tester.command(LogicalKeyboardKey.keyL);
      await tester.see(find.text('Lock without saving?'));
      // As it does by itself after a while in the background.
      await tester.finish(test.vault.lock);
      await tester.see(find.byType(UnlockScreen));
      expect(find.text('Lock without saving?'), findsNothing);

      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      await tester.see(find.text('First week'));
      await tester.command(LogicalKeyboardKey.keyL);
      await tester.see(find.byType(UnlockScreen));
      expect(test.vault.status, VaultStatus.locked);
    }, variant: _computers);

    testWidgets('and do nothing before there is a journal', (tester) async {
      final test = await TestVault.empty(tester);
      await tester.pumpApp(test);
      await tester.type('New password', testPassword);
      await tester.type('Repeat new password', testPassword);
      await tester.scrollAndTap(find.text('Continue'));
      await tester.see(find.text('Write down your recovery code'));
      final words = tester.shownWords;
      await tester.command(LogicalKeyboardKey.keyL);
      expect(tester.shownWords, words);
      expect(test.vault.newJournal, isNotNull);
    }, variant: _computers);

    testWidgets('the buttons name their keys', (tester) async {
      await openJournal(tester);
      await tester.resize(1100, 760);
      final isMac = defaultTargetPlatform == TargetPlatform.macOS;
      for (final name
          in isMac
              ? [
                  'New entry (⌘N)',
                  'New quick note (⇧⌘N)',
                  'Lock (⌘L)',
                  'Settings (⌘,)',
                ]
              : [
                  'New entry (Ctrl+N)',
                  'New quick note (Ctrl+Shift+N)',
                  'Lock (Ctrl+L)',
                  'Settings (Ctrl+,)',
                ]) {
        expect(find.byTooltip(name), findsOneWidget);
      }
      expect(
        find.text(isMac ? 'Search (⌘F)' : 'Search (Ctrl+F)'),
        findsOneWidget,
      );
    }, variant: _computers);
  });
}
