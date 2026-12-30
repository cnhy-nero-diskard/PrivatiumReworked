import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/widgets/folder_colors.dart';
import 'package:privatium/widgets/journal_theme.dart';

import '../support/colors.dart';
import '../support/journal_app.dart';
import '../support/test_vault.dart';

/// Opens the page with the folders or the tags, which is behind the filters.
Future<void> _open(WidgetTester tester, String page) async {
  await tester.choose(find.byTooltip('Filter'));
  await tester.choose(find.byTooltip('Change ${page.toLowerCase()}'));
  expect(find.widgetWithText(AppBar, page), findsOneWidget);
}

/// Leaves it, and then the filters.
Future<void> _close(WidgetTester tester) async {
  await tester.choose(find.byTooltip('Back'));
  await tester.choose(find.textContaining('Show '));
  expect(newEntry, findsOneWidget);
}

void main() {
  /// Three entries, two of which are in Travel and have the tag sea.
  Future<TestVault> openPage(WidgetTester tester, String page) async {
    final test = await openJournal(tester, const {}, (journal) async {
      final folder = await journal.createFolder(
        name: 'Travel',
        color: 0x1e88e5,
      );
      final tag = await journal.tagNamed('sea');
      for (final (place, title) in ['One', 'Two', 'Three'].indexed) {
        await journal.saveEntry(
          title,
          EntryContent(
            kind: EntryKind.entry,
            day: Day(2026, 6, place + 1),
            title: title,
            folderId: place < 2 ? folder : null,
            tagIds: [if (place < 2) tag],
          ),
        );
      }
    }, 3);
    await _open(tester, page);
    return test;
  }

  Finder tile(String name, String count) => find.ancestor(
    of: find.text(count),
    matching: find.widgetWithText(ListTile, name),
  );

  testWidgets('folders can be made, changed and deleted', (tester) async {
    final test = await openPage(tester, 'Folders');
    await tester.see(tile('Travel', '2 entries'));

    // A name that is taken keeps the question open.
    await tester.choose(find.text('New folder'));
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
          .enabled,
      isFalse,
    );
    await tester.type('Name', ' travel');
    await tester.tap(find.text('Save'));
    await tester.see(find.text('There is already one by that name.'));
    await tester.type('Name', 'Family');
    await tester.tap(find.byTooltip('Purple'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.see(tile('Family', 'No entries'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      tester
          .widget<FolderIcon>(
            find.descendant(
              of: tile('Family', 'No entries'),
              matching: find.byType(FolderIcon),
            ),
          )
          .color,
      folderColors['Purple'],
    );

    await tester.choose(find.text('Travel'));
    await tester.type('Name', 'Trips');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.see(tile('Trips', '2 entries'));
    await tester.pumpAndSettle();

    await tester.choose(find.byTooltip('Delete Trips'));
    expect(find.text('Delete the folder “Trips”?'), findsOneWidget);
    expect(find.textContaining('Its 2 entries will stay'), findsOneWidget);
    await tester.choose(find.text('Cancel'));
    expect(tile('Trips', '2 entries'), findsOneWidget);
    await tester.choose(find.byTooltip('Delete Trips'));
    await tester.choose(find.text('Delete'));
    await tester.until(() => find.text('Trips').evaluate().isEmpty);

    await _close(tester);
    expect(find.text('Two'), findsOneWidget);
    expect(find.byType(FolderIcon), findsNothing);
    expect(await test.rows(tester), hasLength(3));
  });

  testWidgets('a folder keeps a color that is not in the list', (tester) async {
    await openJournal(tester, const {}, (journal) async {
      await journal.createFolder(name: 'Old', color: 0x123456);
    });
    await _open(tester, 'Folders');
    await tester.see(find.text('Old'));
    await tester.choose(find.text('Old'));
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Now'),
              matching: find.byType(IconButton),
            ),
          )
          .isSelected,
      isTrue,
    );
  });

  testWidgets('tags can be made, renamed and deleted', (tester) async {
    final test = await openPage(tester, 'Tags');
    await tester.see(tile('sea', '2 entries'));

    await tester.choose(find.text('New tag'));
    await tester.type('Name', 'Lake');
    await tester.tap(find.text('Save'));
    await tester.see(tile('Lake', 'No entries'));
    await tester.pumpAndSettle();

    await tester.choose(find.text('Lake'));
    await tester.type('Name', 'SEA');
    await tester.tap(find.text('Save'));
    await tester.see(find.text('There is already one by that name.'));
    await tester.choose(find.text('Cancel'));

    await tester.choose(find.text('sea'));
    await tester.type('Name', 'Sea');
    await tester.tap(find.text('Save'));
    await tester.see(tile('Sea', '2 entries'));
    await tester.pumpAndSettle();

    await tester.choose(find.byTooltip('Delete Sea'));
    expect(find.textContaining('taken off 2 entries'), findsOneWidget);
    await tester.choose(find.text('Delete'));
    await tester.until(() => find.text('Sea').evaluate().isEmpty);

    await _close(tester);
    expect(find.text('Two'), findsOneWidget);
    expect(find.textContaining('#'), findsNothing);
    expect(await test.rows(tester), hasLength(3));
  });

  testWidgets('Cancel right after Save closes only the question', (
    tester,
  ) async {
    await openPage(tester, 'Tags');
    await tester.choose(find.text('New tag'));
    await tester.type('Name', 'Lake');
    await tester.tap(find.text('Save'));
    await tester.tap(find.text('Cancel'));
    await tester.see(tile('Lake', 'No entries'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('New tag'), findsOneWidget);
  });

  testWidgets('without any, the pages say what they are for', (tester) async {
    await openJournal(tester);
    await _open(tester, 'Folders');
    await tester.see(find.textContaining('An entry can be in one of them'));
    await _close(tester);
    await _open(tester, 'Tags');
    await tester.see(find.textContaining('add them while you write'));
  });

  test('every color can be told apart, on light and on dark', () {
    for (final brightness in Brightness.values) {
      final colors = journalTheme(brightness).colorScheme;
      final shown = {
        for (final MapEntry(key: name, value: color) in folderColors.entries)
          name: folderColorOn(colors, color),
        // What another app had for a folder.
        'Black': folderColorOn(colors, 0x000000),
        'White': folderColorOn(colors, 0xffffff),
      };
      expect(shown.values.toSet(), hasLength(shown.length));
      for (final MapEntry(key: name, value: color) in shown.entries) {
        for (final paper in [
          colors.surface,
          colors.surfaceContainerLow,
          colors.surfaceContainerHigh,
        ]) {
          expect(
            contrast(color, paper),
            greaterThanOrEqualTo(3),
            reason: '$name on $paper',
          );
        }
      }
    }
  });

  testWidgets('a folder is still there after light turned into dark', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final test = await TestVault.withJournal(tester);
    await tester.finish(() async {
      for (final MapEntry(key: name, value: color) in folderColors.entries) {
        await test.journal.createFolder(name: name, color: color);
      }
    });
    await tester.pumpApp(test);
    await _open(tester, 'Folders');
    await tester.see(find.byType(FolderIcon));
    for (final brightness in [Brightness.dark, Brightness.light]) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      // Every moment on the way there has colors of its own.
      await tester.pumpAndSettle(const Duration(milliseconds: 5));
      final icon = find.byType(FolderIcon).first;
      expect(Theme.of(tester.element(icon)).brightness, brightness);
    }
  });
}
