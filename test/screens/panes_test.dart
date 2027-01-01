import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/screens/entry_screen.dart';
import 'package:privatium/screens/unlock_screen.dart';
import 'package:privatium/widgets/biometrics.dart';
import 'package:privatium/widgets/entry_list.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/filter_panel.dart';
import 'package:privatium/widgets/private_text_field.dart';

import '../support/journal_app.dart';
import '../support/test_vault.dart';

final _computers = TargetPlatformVariant({
  TargetPlatform.macOS,
  TargetPlatform.windows,
});

const _wide = Size(1280, 760);
const _medium = Size(900, 760);
const _narrow = Size(560, 760);

Finder get _entry => find.byType(EntryScreen);
Finder get _list => find.byType(EntryList);
Finder get _filters => find.byType(FilterPanel);
Finder get _lock => find.text('Lock');
Finder get _title =>
    find.descendant(of: _entry, matching: find.byType(PrivateTextField));

/// The first one, as an entry comes after the list.
Finder get _search => find.byType(PrivateTextField).first;

/// The rows of the list by their title.
Finder _row(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(EntryTile));

/// Entries on as many days, the newest first: "Entry 0" is on the last day.
Future<TestVault> _open(WidgetTester tester, Size size, {int count = 5}) async {
  final test = await TestVault.withJournal(tester);
  await tester.finish(() async {
    final folder = await test.journal.createFolder(name: 'Even', color: 1);
    for (var number = 0; number < count; number++) {
      await test.journal.saveEntry(
        '$number',
        EntryContent(
          kind: number == 3 ? EntryKind.quickNote : EntryKind.entry,
          day: const Day(2026, 9, 28).plus(-number),
          title: 'Entry $number',
          body: number == 3
              ? EntryBody.empty
              : plainText('What it says in $number.'),
          folderId: number.isEven ? folder : null,
        ),
      );
    }
  });
  await tester.pumpApp(test);
  await tester.resize(size.width, size.height);
  await tester.see(find.text('Entry 0'));
  if (find.text('Not now').evaluate().isNotEmpty) {
    await tester.choose(find.text('Not now'));
  }
  await tester.finish(() => test.journal.watchFolders().first);
  await tester.pumpAndSettle();
  return test;
}

extension on WidgetTester {
  Future<void> resizeTo(Size size) => resize(size.width, size.height);

  /// What is open, by the title at its top.
  String get openTitle =>
      widget<PrivateTextField>(_title.first).controller.text;

  Future<void> seeOpen(String title) async {
    await until(
      () =>
          _title.evaluate().isNotEmpty &&
          widget<PrivateTextField>(_title.first).controller.text == title,
      reason: 'to see $title open',
    );
    await pumpAndSettle();
  }

  Future<void> openRow(String title) async {
    await tap(_row(title));
    await seeOpen(title);
  }

  Future<void> seeNothingOpen() async {
    await until(() => _entry.evaluate().isEmpty, reason: 'to see it closed');
    await pumpAndSettle();
  }

  Future<void> seeRows(int count) async {
    await until(
      () => find.byType(EntryTile).evaluate().length == count,
      reason: 'to see $count rows',
    );
    await pumpAndSettle();
  }

  /// The rows that say that they are open.
  List<String> get openRows => [
    for (final tile in widgetList<EntryTile>(find.byType(EntryTile)))
      if (tile.isOpen) tile.entry.id,
  ];

  /// Whether the keys are for the entry. While nothing in there has the focus,
  /// all of it does.
  bool get isInEntry {
    final pane = FocusScope.of(element(_entry));
    return primaryFocus == pane || primaryFocus!.ancestors.contains(pane);
  }

  bool isIn(Finder part) {
    final context = primaryFocus!.context!;
    return part.evaluate().any((each) {
      var found = context == each;
      context.visitAncestorElements((element) {
        found = found || element == each;
        return !found;
      });
      return found;
    });
  }
}

void main() {
  testWidgets('a wide window has the filters, the list and the entry', (
    tester,
  ) async {
    await _open(tester, _wide);
    final before = tester.getRect(_list);
    expect(before.right, _wide.width);

    await tester.openRow('Entry 1');
    final [filters, list, entry] = [
      tester.getRect(_filters),
      tester.getRect(_list),
      tester.getRect(_entry),
    ];
    expect(filters.right, lessThanOrEqualTo(list.left));
    expect(list.right, entry.left);
    expect(entry.right, _wide.width);
    expect(list.width, inInclusiveRange(320, 440));
    expect(entry.width, greaterThan(list.width));
    expect(_lock.hitTestable(), findsOneWidget);

    // It can be told which one it is, also without the colors.
    expect(tester.openRows, ['1']);
    expect(
      tester.getSemantics(_row('Entry 1')),
      isSemantics(isButton: true, isSelected: true),
    );

    // Another one takes its place, whatever kind it is.
    await tester.openRow('Entry 3');
    expect(tester.openRows, ['3']);
    expect(find.text('Quick note'), findsOneWidget);
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await tester.choose(find.byTooltip('Close'));
    await tester.seeNothingOpen();
    expect(tester.getRect(_list), before);
    expect(tester.openRows, isEmpty);
  }, variant: _computers);

  testWidgets('a smaller one has no room for the filters next to an entry', (
    tester,
  ) async {
    await _open(tester, _medium);
    expect(
      tester.getRect(_filters).right,
      lessThan(tester.getRect(_list).left),
    );
    await tester.openRow('Entry 0');
    expect(_filters, findsNothing);
    final list = tester.getRect(_list);
    expect((list.left, list.right), (0, tester.getRect(_entry).left));

    // They are behind a button, with all else that is next to the list.
    await tester.choose(find.byTooltip('Filter'));
    expect(_filters, findsOneWidget);
    for (final name in ['Lock', 'Settings']) {
      expect(find.text(name).hitTestable(), findsOneWidget);
    }
    await tester.choose(find.widgetWithText(ChoiceChip, 'Even'));
    await tester.seeRows(3);
    await tester.pressKey(LogicalKeyboardKey.escape);
    expect(_filters, findsNothing);
    expect(tester.openTitle, 'Entry 0');

    await tester.choose(find.byTooltip('Close'));
    await tester.seeNothingOpen();
    expect(_filters, findsOneWidget);
  }, variant: _computers);

  testWidgets('a narrow one has either the list or an entry', (tester) async {
    await _open(tester, _narrow);
    await tester.openRow('Entry 0');
    expect(tester.getRect(_entry).size, _narrow);
    expect(_list, findsNothing);
    expect(newEntry, findsNothing);
    await tester.choose(find.byTooltip('Back'));
    await tester.seeNothingOpen();
    expect(_list, findsOneWidget);
    expect(_filters, findsNothing);
  }, variant: _computers);

  testWidgets('everything has a name, however little room there is', (
    tester,
  ) async {
    await _open(tester, _wide);
    for (final size in [_wide, _medium, _narrow, const Size(360, 400)]) {
      await tester.resize(size.width, size.height);
      expect(newEntry.hitTestable(), findsOneWidget, reason: '$size');
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
    await tester.resize(_wide.width, _wide.height);
    await tester.openEntry('Entry 1');
    for (final size in [_wide, _medium, _narrow, const Size(360, 400)]) {
      await tester.resize(size.width, size.height);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
  }, variant: _computers);

  testWidgets('large text needs more room', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // Anything that doesn't fit is an error.
    await _open(tester, _wide);
    expect(_filters, findsOneWidget);
    await tester.openRow('Entry 0');
    expect(_filters, findsNothing);
    expect(_list, findsOneWidget);
    await tester.resizeTo(_medium);
    expect(_list, findsNothing);
    await tester.resize(1700, 760);
    expect(_filters, findsOneWidget);
    expect(_list, findsOneWidget);
    expect(_entry, findsOneWidget);
  }, variant: _computers);

  testWidgets('nothing changes while the window does', (tester) async {
    final test = await _open(tester, _wide, count: 80);
    await tester.choose(find.widgetWithText(ChoiceChip, 'Even'));
    await tester.enterText(_search, 'says');
    await tester.see(find.text('40 entries'));
    final scroll = Scrollable.of(tester.element(find.byType(EntryTile).first))
        .position;
    await tester.drag(_list, const Offset(0, -900));
    await tester.pumpAndSettle();
    final place = scroll.pixels;
    expect(place, greaterThan(500));
    final row = find.byType(EntryTile).hitTestable().at(1);
    final id = tester.widget<EntryTile>(row).entry.id;
    await tester.tap(row);
    await tester.seeOpen('Entry $id');
    final rows = scroll.pixels;

    // Something is typed, and hasn't been saved yet.
    await tester.enterText(_title.first, 'Something else');
    final field = tester.widget<PrivateTextField>(_title.first).controller;
    field.selection = const TextSelection(baseOffset: 3, extentOffset: 7);
    final page = tester.state(_entry);
    await tester.pump();
    expect(find.text('Saving…'), findsOneWidget);

    for (final size in [_medium, _narrow, const Size(360, 400), _medium]) {
      tester.view.physicalSize = size;
      await tester.pump();
      expect(tester.state(_entry), same(page), reason: '$size');
      expect(tester.takeException(), isNull);
      expect(field.selection.textInside(field.text), 'ethi', reason: '$size');
    }
    tester.view.physicalSize = _wide;
    await tester.pump();
    expect(tester.state(_entry), same(page));
    expect(
      tester.widget<PrivateTextField>(_title.first).controller,
      same(field),
    );
    expect(tester.isInEntry, isTrue);
    expect(scroll.pixels, rows);
    expect(find.text('40 entries'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Even'))
          .selected,
      isTrue,
    );

    // There was only ever one page that saves it.
    await tester.see(find.text('Saved'));
    final titles = [
      for (final row in await test.rows(tester))
        if (row.id == id) row.title,
    ];
    expect(titles, ['Something else']);
  }, variant: _computers);

  testWidgets('the filters can be open meanwhile', (tester) async {
    await _open(tester, _medium);
    await tester.openRow('Entry 0');
    await tester.enterText(_title.first, 'Something else');
    await tester.choose(find.byTooltip('Filter'));
    expect(_filters, findsOneWidget);
    for (final size in [_wide, _narrow, _medium]) {
      await tester.resizeTo(size);
      expect(_filters.evaluate().length, lessThanOrEqualTo(1));
      expect(tester.openTitle, 'Something else');
    }
  }, variant: _computers);

  testWidgets('the filters can make way for good', (tester) async {
    await _open(tester, _wide);
    final list = tester.getRect(_list);
    await tester.choose(find.widgetWithText(ChoiceChip, 'Even'));
    await tester.choose(find.byTooltip('Hide sidebar'));
    expect(_filters, findsNothing);
    expect(tester.getRect(_list).width, greaterThan(list.width));
    // They still count, and say so.
    expect(find.bySemanticsLabel('Show sidebar, 1 on'), findsOneWidget);
    await tester.openRow('Entry 0');
    expect(_filters, findsNothing);
    await tester.choose(find.byTooltip('Show sidebar'));
    expect(_filters, findsOneWidget);
    expect(_lock.hitTestable(), findsOneWidget);
    expect(tester.openTitle, 'Entry 0');
  }, variant: _computers);

  testWidgets('an entry is saved before another takes its place', (
    tester,
  ) async {
    final test = await _open(tester, _wide);
    await tester.openRow('Entry 0');
    await tester.enterText(_title.first, 'Changed');
    await tester.openRow('Entry 1');
    await tester.see(_row('Changed'));
    final rows = {for (final row in await test.rows(tester)) row.id: row.title};
    expect(rows['0'], 'Changed');
    expect(rows['1'], 'Entry 1');
    // The same one again doesn't start over.
    await tester.enterText(_title.first, 'Not saved yet');
    final page = tester.state(_entry);
    await tester.tap(_row('Entry 1'));
    await tester.pumpAndSettle();
    expect(tester.state(_entry), same(page));
    expect(tester.openTitle, 'Not saved yet');
    expect(tester.isInEntry, isTrue);
  }, variant: _computers);

  testWidgets('only the last of what is asked in a hurry is opened', (
    tester,
  ) async {
    final test = await _open(tester, _wide);
    await tester.openRow('Entry 0');
    await tester.enterText(_title.first, 'Changed');
    final (:holding, :release) = test.holdStorage();
    for (final title in ['Entry 1', 'Entry 2', 'Entry 4']) {
      await tester.tap(_row(title));
      await tester.pump();
      // It is there until it is saved.
      expect(tester.openTitle, 'Changed');
    }
    release();
    await tester.finish(() => holding);
    await tester.seeOpen('Entry 4');
    expect(_entry, findsOneWidget);
    expect(tester.openRows, ['4']);
    await tester.see(_row('Changed'));

    // Also if that is a new one, or nothing.
    await tester.enterText(_title.first, 'Changed too');
    await tester.tap(_row('Entry 1'));
    await tester.command(LogicalKeyboardKey.keyN);
    await tester.seeOpen('');
    await tester.enterText(_title.first, 'A new one');
    await tester.tap(_row('Entry 1'));
    await tester.tap(find.byTooltip('Close'));
    await tester.seeNothingOpen();
    await tester.see(_row('A new one'));
    expect(await test.rows(tester), hasLength(6));
  }, variant: _computers);

  testWidgets('what cannot be saved stays, unless someone gives up on it', (
    tester,
  ) async {
    final test = await _open(tester, _wide);
    await tester.openRow('Entry 0');
    await fillDisk(tester, test);
    await tester.enterText(_title.first, 'Changed');
    await tester.tap(_row('Entry 1'));
    await tester.see(find.text('Leave without saving?'));
    await tester.choose(find.text('Stay'));
    expect(tester.openTitle, 'Changed');
    expect(tester.openRows, ['0']);

    await tester.tap(_row('Entry 1'));
    await tester.see(find.text('Leave without saving?'));
    await tester.choose(find.text('Leave'));
    await tester.seeOpen('Entry 1');
    expect(
      (await test.rows(tester)).map((row) => row.title),
      contains('Entry 0'),
    );
  }, variant: _computers);

  testWidgets('an entry stays open when the list has no place for it', (
    tester,
  ) async {
    await _open(tester, _wide);
    await tester.openRow('Entry 0');
    await tester.choose(find.widgetWithText(ChoiceChip, 'Even'));
    await tester.enterText(_search, 'Entry');
    await tester.seeRows(3);
    await tester.enterText(_title.first, 'Nothing like that');
    await tester.seeRows(2);
    await tester.pumpAndSettle();
    expect(tester.openTitle, 'Nothing like that');
    expect(tester.openRows, isEmpty);
  }, variant: _computers);

  testWidgets('the journal still locks, with all of it saved', (tester) async {
    final test = await _open(tester, _wide);
    await tester.openRow('Entry 0');
    await tester.enterText(_title.first, 'Changed');
    await tester.command(LogicalKeyboardKey.keyL);
    await tester.see(find.byType(UnlockScreen));
    expect(_entry, findsNothing);
    await tester.finish(() => test.vault.unlockWithPassword(testPassword));
    await tester.see(find.text('Changed'));
    expect(_entry, findsNothing);
  }, variant: _computers);

  group('the keys', () {
    testWidgets('go from the search to an entry and back to its row', (
      tester,
    ) async {
      await _open(tester, _wide);
      for (final size in [_wide, _medium, _narrow]) {
        await tester.resizeTo(size);
        await tester.command(LogicalKeyboardKey.keyF);
        expect(tester.isIn(_search), isTrue);
        await tester.enterText(_search, 'says');
        await tester.seeRows(4);
        await tester.pressKey(LogicalKeyboardKey.arrowDown);
        await tester.pressKey(LogicalKeyboardKey.arrowDown);
        expect(tester.focused, 'Entry 1');
        for (final back in [
          () => tester.pressKey(LogicalKeyboardKey.escape),
          () => tester.command(LogicalKeyboardKey.bracketLeft),
        ]) {
          await tester.pressKey(LogicalKeyboardKey.enter);
          await tester.seeOpen('Entry 1');
          expect(tester.isInEntry, isTrue, reason: '$size');
          await back();
          await tester.seeNothingOpen();
          expect(tester.focused, 'Entry 1', reason: '$size');
          // The search is still there.
          expect(find.byType(EntryTile), findsNWidgets(4));
        }
      }
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeRows(5);
    }, variant: _computers);

    testWidgets('work next to an entry too', (tester) async {
      await _open(tester, _wide);
      await tester.openRow('Entry 0');
      // From the text, which has keys of its own.
      await tester.choose(find.byType(QuillEditor));
      await tester.command(LogicalKeyboardKey.keyF);
      expect(tester.isIn(_search), isTrue);
      expect(tester.openTitle, 'Entry 0');
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      expect(tester.focused, 'Entry 1');
      await tester.pressKey(LogicalKeyboardKey.enter);
      await tester.seeOpen('Entry 1');

      // Escape is for the search first, if that is where someone is.
      await tester.command(LogicalKeyboardKey.keyF);
      await tester.enterText(_search, 'says');
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(tester.widget<PrivateTextField>(_search).controller.text, isEmpty);
      expect(tester.openTitle, 'Entry 1');
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeNothingOpen();
    }, variant: _computers);

    testWidgets('leave a narrow entry for the search', (tester) async {
      final test = await _open(tester, _narrow);
      await tester.openRow('Entry 0');
      await tester.enterText(_title.first, 'Changed');
      await tester.command(LogicalKeyboardKey.keyF);
      await tester.seeNothingOpen();
      expect(tester.isIn(_search), isTrue);
      await tester.see(_row('Changed'));
      expect(await test.rows(tester), hasLength(5));
    }, variant: _computers);

    testWidgets('a new entry closes the filter drawer first', (tester) async {
      await _open(tester, _narrow);
      await tester.choose(find.byTooltip('Filter'));
      expect(_filters, findsOneWidget);
      await tester.command(LogicalKeyboardKey.keyN);
      await tester.seeOpen('');
      expect(_filters, findsNothing);
      expect(tester.isInEntry, isTrue);
      await tester.enterText(_title.first, 'Written now');

      // Also with an entry already open, in a middle window.
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeNothingOpen();
      await tester.resizeTo(_medium);
      await tester.openRow('Entry 0');
      await tester.choose(find.byTooltip('Filter'));
      expect(_filters, findsOneWidget);
      await tester.command(LogicalKeyboardKey.keyN);
      await tester.seeOpen('');
      expect(_filters, findsNothing);
      expect(tester.isInEntry, isTrue);
      await tester.enterText(_title.first, 'Written too');
    }, variant: _computers);

    testWidgets('⌘[ closes the filter drawer, not what is behind it', (
      tester,
    ) async {
      await _open(tester, _medium);
      await tester.openRow('Entry 0');
      await tester.choose(find.byTooltip('Filter'));
      expect(_filters, findsOneWidget);
      await tester.command(LogicalKeyboardKey.bracketLeft);
      expect(_filters, findsNothing);
      expect(tester.openTitle, 'Entry 0');
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeNothingOpen();

      // The same over a day, in a narrow window.
      await tester.resizeTo(_narrow);
      await tester.choose(
        find.byTooltip('Find a day in September 2026').hitTestable().first,
      );
      // The strip starts at the month's first week, so go on to Entry 0's.
      final monday = find.bySemanticsLabel(RegExp('September 28, 2026'));
      for (var week = 0; week < 5 && monday.evaluate().isEmpty; week++) {
        await tester.choose(find.byTooltip('Week after'));
      }
      await tester.choose(monday);
      expect(find.text('Back to all entries'), findsOneWidget);
      await tester.choose(find.byTooltip('Filter'));
      expect(_filters, findsOneWidget);
      await tester.command(LogicalKeyboardKey.bracketLeft);
      expect(_filters, findsNothing);
      expect(find.text('Back to all entries'), findsOneWidget);

      // And once the drawer is gone, ⌘[ is for the day again.
      await tester.command(LogicalKeyboardKey.bracketLeft);
      expect(find.text('Back to all entries'), findsNothing);
    }, variant: _computers);

    testWidgets('⌘[ closes the filter drawer over the plain list', (
      tester,
    ) async {
      await _open(tester, _narrow);
      await tester.choose(find.byTooltip('Filter'));
      expect(_filters, findsOneWidget);
      await tester.command(LogicalKeyboardKey.bracketLeft);
      expect(_filters, findsNothing);
      // Nothing behind the drawer was left either.
      await tester.openRow('Entry 0');
      await tester.seeOpen('Entry 0');
    }, variant: _computers);

    testWidgets('⌘[ closes the calendar if no day is chosen', (tester) async {
      await _open(tester, _narrow);
      final week = find.byTooltip('Week after');
      await tester.choose(
        find.byTooltip('Find a day in September 2026').hitTestable().first,
      );
      expect(week, findsOneWidget);

      // The drawer is in front of it, so that goes first.
      await tester.choose(find.byTooltip('Filter'));
      expect(_filters, findsOneWidget);
      await tester.command(LogicalKeyboardKey.bracketLeft);
      expect(_filters, findsNothing);
      expect(week, findsOneWidget);

      await tester.command(LogicalKeyboardKey.bracketLeft);
      expect(week, findsNothing);
    }, variant: _computers);

    testWidgets('the drawer is not back when the window narrows again', (
      tester,
    ) async {
      await _open(tester, _medium);
      await tester.openRow('Entry 0');
      await tester.choose(find.byTooltip('Filter'));
      expect(_filters, findsOneWidget);

      // As wide as the sidebar takes the drawer's place.
      await tester.resizeTo(_wide);
      expect(_filters, findsOneWidget);
      await tester.command(LogicalKeyboardKey.keyN);
      await tester.seeOpen('');

      // Narrow again: the drawer stayed shut where it made way.
      await tester.resizeTo(_medium);
      expect(_filters, findsNothing);
      expect(tester.openTitle, '');
      await tester.enterText(_title.first, 'Written now');
      expect(tester.openTitle, 'Written now');
    }, variant: _computers);

    testWidgets('go to the nearest row when one is gone', (tester) async {
      final test = await _open(tester, _wide);
      await tester.openRow('Entry 1');
      await tester.choose(find.byTooltip('Delete'));
      await tester.choose(find.text('Delete'));
      await tester.seeNothingOpen();
      await tester.until(() => _row('Entry 1').evaluate().isEmpty);
      await tester.pumpAndSettle();
      expect(tester.focused, 'Entry 2');

      // Also when that happens on another device.
      await test.getFromElsewhere(tester, '2', deleted: true);
      await tester.until(() => _row('Entry 2').evaluate().isEmpty);
      await tester.pumpAndSettle();
      expect(tester.focused, 'Entry 3');
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      expect(tester.focused, 'Entry 4');
      await test.getFromElsewhere(tester, '4', deleted: true);
      await tester.until(() => _row('Entry 4').evaluate().isEmpty);
      await tester.pumpAndSettle();
      expect(tester.focused, 'Entry 3', reason: 'the last one now');
    }, variant: _computers);

    testWidgets('go to the row of what was just written', (tester) async {
      await _open(tester, _wide);
      await tester.command(LogicalKeyboardKey.keyN);
      await tester.seeOpen('');
      expect(tester.isInEntry, isTrue);
      await tester.enterText(_title.first, 'Written now');
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.seeNothingOpen();
      await tester.until(() => tester.focused == 'Written now');
    }, variant: _computers);

    testWidgets('go from row to row, and each can be seen', (tester) async {
      await _open(tester, _wide, count: 70);
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      expect(tester.focused, 'Entry 0');
      void expectInView() {
        final row = primaryFocus!.rect;
        final list = tester.getRect(find.byType(CustomScrollView));
        expect(row.top, greaterThan(list.top));
        expect(row.bottom, lessThan(list.bottom));
        // Not behind the month either, which stays at the top.
        expect(row.top, greaterThanOrEqualTo(list.top + 48));
      }

      for (var number = 1; number < 40; number++) {
        await tester.pressKey(LogicalKeyboardKey.arrowDown);
        expect(tester.focused, 'Entry $number');
        expectInView();
      }
      for (var number = 38; number >= 0; number--) {
        await tester.pressKey(LogicalKeyboardKey.arrowUp);
        expect(tester.focused, 'Entry $number');
        expectInView();
      }
    }, variant: _computers);

    testWidgets('never get to what is hidden', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.finish(
        () => test.journal.saveEntry(
          'an entry',
          EntryContent(
            kind: EntryKind.entry,
            day: const Day(2026, 9, 20),
            title: 'An entry',
          ),
        ),
      );
      await tester.pumpApp(test);
      await tester.resizeTo(_narrow);
      await tester.see(find.byType(BiometricOffer));
      await tester.see(_row('An entry'));
      await tester.openRow('An entry');
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel(RegExp('Search')), findsNothing);
      semantics.dispose();
      // Backwards, as Tab writes something in the text.
      final stops = <FocusNode?>{};
      for (var times = 0; times < 24; times++) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        expect(tester.isInEntry, isTrue, reason: '$primaryFocus');
        if (tester.isIn(find.byType(QuillEditor))) {
          await tester.choose(_title.first);
        }
        stops.add(primaryFocus);
      }
      expect(stops.length, greaterThan(2));
    }, variant: _computers);

    testWidgets('go through the sidebar with Tab, and then the list', (
      tester,
    ) async {
      await _open(tester, const Size(1280, 1000));
      await tester.openRow('Entry 0');
      // From the sidebar's first button until it comes back there.
      final first = find.byTooltip('Hide sidebar');
      final sidebar = tester.getRect(first).right;
      final stops = <Rect>[];
      for (var times = 0; ; times++) {
        expect(times, lessThan(80));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        // Tab writes something in the text.
        if (tester.isInBody) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.pressKey(LogicalKeyboardKey.tab);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        }
        if (tester.isIn(first)) {
          if (stops.isNotEmpty) break;
        } else if (stops.isEmpty) {
          continue;
        }
        stops.add(primaryFocus!.rect);
      }
      final window = Offset.zero & const Size(1280, 1000);
      for (final stop in stops) {
        expect(window.contains(stop.center), isTrue, reason: '$stop');
      }
      final list = tester.getRect(_entry).left;
      int paneOf(Rect stop) => stop.left < sidebar
          ? 0
          : stop.left < list
          ? 1
          : 2;
      expect({for (final stop in stops) paneOf(stop)}, {0, 1, 2});
      for (var next = 1; next < stops.length; next++) {
        final (one, other) = (stops[next - 1], stops[next]);
        final reason = '$one, then $other';
        // From one pane to the next, and in the first from top to bottom.
        expect(
          paneOf(other),
          greaterThanOrEqualTo(paneOf(one)),
          reason: reason,
        );
        if (paneOf(other) == 0) {
          expect(other.bottom, greaterThan(one.top), reason: reason);
        }
      }
    }, variant: _computers);

    testWidgets('get from an entry to the list with Tab', (tester) async {
      await _open(tester, _wide);
      await tester.openRow('Entry 0');
      await tester.choose(_title.first);
      expect(tester.isInEntry, isTrue);
      for (var times = 0; tester.isInEntry; times++) {
        expect(times, lessThan(10));
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
      }
      expect(
        primaryFocus!.rect.right,
        lessThanOrEqualTo(tester.getRect(_entry).left),
      );
    }, variant: _computers);
  });
}
