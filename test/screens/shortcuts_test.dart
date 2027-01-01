import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show ChangeSource, QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/screens/entry_screen.dart';
import 'package:privatium/screens/note_in_front.dart';
import 'package:privatium/screens/settings_screen.dart';
import 'package:privatium/screens/shortcuts_screen.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/widgets/entry_details.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/page_keys.dart';
import 'package:privatium/widgets/private_text_field.dart';
import 'package:privatium/widgets/shortcuts.dart';

import '../support/journal_app.dart';
import '../support/test_vault.dart';

const _computers = TargetPlatformVariant({
  TargetPlatform.macOS,
  TargetPlatform.windows,
});

final _sea = EntryContent(
  kind: EntryKind.entry,
  day: const Day(2026, 6, 8),
  title: 'By the sea',
  body: plainText('We swam.'),
);

extension on WidgetTester {
  /// Presses exactly the keys that the page names.
  Future<void> pressAll(SingleActivator keys, {bool settles = true}) async {
    final held = [
      if (keys.meta) LogicalKeyboardKey.metaLeft,
      if (keys.control) LogicalKeyboardKey.controlLeft,
      if (keys.shift) LogicalKeyboardKey.shiftLeft,
    ];
    for (final key in held) {
      await sendKeyDownEvent(key);
    }
    await sendKeyEvent(keys.trigger);
    for (final key in held.reversed) {
      await sendKeyUpEvent(key);
    }
    settles ? await pumpAndSettle() : await pump();
  }
}

/// Where the page has the keys that are the editor's.
const _format = 'Format the text of an entry';

/// The keys for [name], which are all on the page.
List<SingleActivator> _keysFor(String name) => [
  for (final all in shortcuts.values)
    for (final shortcut in all)
      if (shortcut.name == name) ...shortcut.keys,
];

/// A menu item of the Mac that does something, by its keys.
Map<String, String> _menuKeys() {
  final menu = File('macos/Runner/Base.lproj/MainMenu.xib').readAsStringSync();
  final items = RegExp(
    '<menuItem title="([^"]*)"[^>]*keyEquivalent="([^"]+)"[^>]*[^/]>(.*?)'
    '</menuItem>',
    dotAll: true,
  );
  return {
    for (final item in items.allMatches(menu))
      if (item[3]!.contains('<action '))
        [
          if (item[3]!.contains('control="YES"')) '⌃',
          if (item[3]!.contains('option="YES"')) '⌥',
          if (item[2]! != item[2]!.toLowerCase()) '⇧',
          '⌘${item[2]!.toUpperCase()}',
        ].join(): item[1]!,
  };
}

void main() {
  testWidgets('the page names the real keys, and is easy to find', (
    tester,
  ) async {
    await openJournal(tester, {'sea': _sea});
    await tester.resize(1280, 2000);
    await tester.pressAll(shortcutsKeys);
    expect(find.byType(ShortcutsScreen), findsOneWidget);
    for (final all in shortcuts.values) {
      for (final (:name, :keys) in all) {
        final line = find.ancestor(
          of: find.text(name),
          matching: find.byType(MergeSemantics),
        );
        for (final each in keys) {
          expect(
            find.descendant(
              of: line.first,
              matching: find.text(keysText(each)),
            ),
            findsOneWidget,
            reason: name,
          );
        }
      }
    }
    await tester.pressKey(LogicalKeyboardKey.escape);
    expect(find.byType(ShortcutsScreen), findsNothing);

    await tester.choose(find.byTooltip(RegExp('^Keyboard shortcuts')));
    expect(find.byType(ShortcutsScreen), findsOneWidget);
    await tester.pressKey(LogicalKeyboardKey.escape);
    await tester.pressAll(settingsKeys);
    await tester.scrollUntilVisible(find.text('Keyboard shortcuts'), 100);
    await tester.choose(find.text('Keyboard shortcuts'));
    expect(find.byType(ShortcutsScreen), findsOneWidget);
  }, variant: _computers);

  testWidgets('it fits in a small window with large text', (tester) async {
    await openJournal(tester);
    await tester.pressAll(shortcutsKeys);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.resize(320, 480);
    expect(tester.takeException(), isNull);
  }, variant: _computers);

  testWidgets('a phone has no use for it', (tester) async {
    await openJournal(tester);
    await tester.pressAll(shortcutsKeys);
    expect(find.byType(ShortcutsScreen), findsNothing);
    await tester.choose(find.byTooltip('Settings'));
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Keyboard shortcuts', skipOffstage: false), findsNothing);
  });

  testWidgets('every key on it does what it says', (tester) async {
    final test = await openJournal(tester, {'sea': _sea});
    await tester.resize(1280, 900);
    final tried = <String>{};
    Future<void> press(String name, [int which = 0]) async {
      tried.add(name);
      // What shows that it syncs moves for as long as that takes.
      await tester.pressAll(_keysFor(name)[which], settles: name != 'Sync');
    }

    // Around, and back in both ways.
    for (final (name, page) in [
      ('Settings', SettingsScreen),
      ('Keyboard shortcuts', ShortcutsScreen),
    ]) {
      for (final way in [0, 1]) {
        await press(name);
        expect(find.byType(page), findsOneWidget);
        await press('Close what is in front, or go back', way);
        expect(find.byType(page), findsNothing);
      }
    }
    await tester.finish(test.sync.connect);
    await tester.until(() => !test.sync.isRunning, reason: 'for a sync');
    final last = test.sync.lastDone;
    await press('Sync');
    await tester.until(
      () => test.sync.lastDone != last && !test.sync.isRunning,
      reason: 'for another sync',
    );
    await tester.pumpAndSettle();

    // Finding.
    await press('Search');
    final search = tester.widget<PrivateTextField>(
      find.byType(PrivateTextField).first,
    );
    expect(search.focusNode!.hasFocus, isTrue);
    await press('New quick note');
    expect(find.byType(NotePopover), findsOneWidget);
    await tester.writeTitle('Buy stamps');
    await press('Finish a quick note');
    await tester.until(
      () => find.byType(EntryTile).evaluate().length == 2,
      reason: 'to see the note',
    );
    await tester.seeHome();
    await tester.pumpAndSettle();
    // Enter in a text field reaches the app as this.
    await press('New quick note');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.seeHome();
    await tester.pumpAndSettle();

    await press('Search');
    await press('From the search to the list, and down in it');
    expect(tester.focused, 'Buy stamps');
    await press('From the search to the list, and down in it');
    expect(tester.focused, 'By the sea');
    await press('Up in the list');
    expect(tester.focused, 'Buy stamps');
    await press('Open what is chosen in the list');
    await tester.see(find.byType(EntryScreen));
    await tester.pumpAndSettle();
    await press('Close what is in front, or go back');
    await tester.seeHome();

    // Writing.
    await press('New entry');
    await tester.see(find.byType(EntryScreen));
    await tester.pumpAndSettle();
    expect(tester.isInBody, isTrue);
    await press('From the text to its details');
    expect(tester.isInBody, isFalse);
    final below = tester.getRect(find.byType(QuillEditor)).bottom;
    expect(primaryFocus!.rect.top, greaterThanOrEqualTo(below));
    expect(
      primaryFocus!.context!.findAncestorWidgetOfExactType<EntryDetails>(),
      isNotNull,
    );
    // Backwards there is Tab for it, also out of the text.
    const back = SingleActivator(LogicalKeyboardKey.tab, shift: true);
    for (var times = 0; !tester.isInBody; times++) {
      expect(times, lessThan(10));
      await tester.pressAll(back);
    }
    await tester.pressAll(back);
    expect(tester.isInTitle, isTrue);
    for (final isOn in [true, false]) {
      await press('Focus mode, on and off');
      expect(find.byType(EntryTile), isOn ? findsNothing : findsNWidgets(2));
    }

    await press('Lock');
    await tester.until(
      () => test.vault.status == VaultStatus.locked,
      reason: 'for it to lock',
    );
    expect(tried, {
      for (final MapEntry(key: title, value: all) in shortcuts.entries)
        if (title != _format)
          for (final shortcut in all) shortcut.name,
    });
  }, variant: _computers);

  // Quill looks only once at what it runs on, so this can't have two of them.
  testWidgets('and so do those for the format of a text', (tester) async {
    final test = await openJournal(tester, {'sea': _sea});
    await tester.openEntry('By the sea');
    await tester.choose(find.byType(QuillEditor));
    final formatting = {
      'Bold': {'bold': true},
      'Italic': {'italic': true},
      'Underline': {'underline': true},
      'Strikethrough': {'strike': true},
      'Heading': {'header': 2},
      'Smaller heading': {'header': 3},
      'Bulleted list': {'list': 'bullet'},
      'Numbered list': {'list': 'ordered'},
      'Checklist': {'list': 'unchecked'},
      'Quote': {'blockquote': true},
    };
    expect(
      {...formatting.keys, 'Undo', 'Redo'},
      {for (final shortcut in shortcuts[_format]!) shortcut.name},
    );
    List<Object?> formats() => [
      for (final part in jsonDecode(tester.body.body.delta) as List<Object?>)
        ?(part! as Map)['attributes'],
    ];
    Future<void> press(String name) => tester.pressAll(_keysFor(name).single);

    for (final MapEntry(key: name, value: format) in formatting.entries) {
      // Undo takes back all that was done in a short time.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 450)),
      );
      tester.body.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 8),
        ChangeSource.local,
      );
      await tester.pump();
      expect(formats(), isEmpty, reason: 'before $name');
      await press(name);
      expect(formats(), [format], reason: name);
      await press('Undo');
      expect(formats(), isEmpty, reason: 'undo $name');
      await press('Redo');
      expect(formats(), [format], reason: 'redo $name');
      await press('Undo');
    }
    // It has been saving all along. This waits for that.
    await tester.finish(test.vault.lock, step: Duration.zero);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('the menu of a Mac has other keys, or means the same', (
    tester,
  ) async {
    final menu = _menuKeys();
    expect(menu, containsPair('⌘Q', 'Quit APP_NAME'));
    expect(menu, containsPair('⌃⌘F', 'Enter Full Screen'));
    expect(menu, isNot(contains('⌘,')), reason: 'the item does nothing');
    final ours = {
      for (final all in shortcuts.values)
        for (final (:name, :keys) in all)
          for (final each in keys) keysText(each): name,
    };
    expect(ours.length, greaterThan(20), reason: 'no two are the same');
    expect(
      {
        for (final MapEntry(:key, value: name) in ours.entries)
          name: ?menu[key],
      },
      // A view gets its keys before the menu does, so these are the app's.
      {'Search': 'Find…', 'Undo': 'Undo', 'Redo': 'Redo'},
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
