import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/appearance/appearance.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/screens/appearance_screen.dart';
import 'package:privatium/screens/settings_screen.dart';
import 'package:privatium/widgets/journal_theme.dart';
import 'package:privatium/widgets/private_text_field.dart';

import '../support/journal_app.dart';
import '../support/test_vault.dart';

final _delta = jsonEncode([
  {'insert': 'We '},
  {
    'insert': 'swam',
    'attributes': {'bold': true},
  },
  {'insert': ' at '},
  {
    'insert': '06:42',
    'attributes': {'code': true},
  },
  {'insert': '\nTides'},
  {
    'insert': '\n',
    'attributes': {'header': 1},
  },
]);

final _entries = {
  'a': EntryContent(
    kind: EntryKind.entry,
    day: Day(2026, 9, 20),
    title: 'By the sea',
    body: EntryBody(delta: _delta, text: 'We swam at 06:42\nTides'),
  ),
  'b': EntryContent(
    kind: EntryKind.quickNote,
    day: Day(2026, 9, 19),
    title: 'Buy stamps',
    body: EntryBody.empty,
  ),
};

/// Opens the page from the list, the way that someone would.
Future<TestVault> _open(WidgetTester tester) async {
  final test = await openJournal(tester, _entries);
  await _openFromList(tester);
  return test;
}

Future<void> _openFromList(WidgetTester tester) async {
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
  } else {
    await tester.choose(find.byTooltip('Settings'));
  }
  await tester.scrollTo(find.text('Appearance'), on: SettingsScreen);
  await tester.choose(find.text('Appearance'));
  expect(find.byType(AppearanceScreen), findsOneWidget);
}

extension on WidgetTester {
  /// A list only has what is in sight, so [finder] may not be there yet.
  Future<void> scrollTo(Finder finder, {required Type on}) async {
    await scrollUntilVisible(
      finder,
      100,
      scrollable: find
          .descendant(of: find.byType(on), matching: find.byType(Scrollable))
          .first,
    );
    await pumpAndSettle();
  }

  /// Presses [finder], and waits until what was chosen is written.
  Future<void> pick(TestVault test, Finder finder) async {
    await scrollTo(finder, on: AppearanceScreen);
    await tap(finder);
    await settle(test);
  }

  /// Another choice is written after all others, so this waits for them too.
  Future<void> settle(TestVault test) async {
    await finish(() => test.appearance.change(test.appearance.value));
    await pumpAndSettle();
  }

  /// How [words] are drawn, wherever on the page they are.
  TextStyle look(String words) {
    TextStyle? found;
    for (final text in widgetList<RichText>(find.byType(RichText))) {
      void visit(InlineSpan span, TextStyle around) {
        if (span is! TextSpan) return;
        final style = around.merge(span.style);
        if (span.text == words) found ??= style;
        for (final each in span.children ?? const <InlineSpan>[]) {
          visit(each, style);
        }
      }

      visit(text.text, const TextStyle());
    }
    return found ?? fail('"$words" is not on the page');
  }
}

void main() {
  testWidgets('a theme shows at once, and stays', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final test = await _open(tester);
    Brightness now() =>
        Theme.of(tester.element(find.byType(AppearanceScreen))).brightness;
    expect(now(), Brightness.light);

    await tester.pick(test, find.text('Dark'));
    expect(now(), Brightness.dark);
    expect(jsonDecode(test.appearanceFile.readAsStringSync()), {
      'theme': 'dark',
      'font': 'serif',
      'size': 'standard',
    });
    await tester.pick(test, find.text('Light'));
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(now(), Brightness.light);
    await tester.pick(test, find.text('System'));
    expect(now(), Brightness.dark);
  });

  testWidgets('the sample goes with the font and the size', (tester) async {
    final test = await _open(tester);
    const prose = 'The water was ';
    expect(tester.look(prose).fontFamily, 'serif');
    expect(tester.look(prose).fontSize, 16);
    final note = tester.look('Return the library books');
    final control = tester.look('Sans serif');

    await tester.pick(test, find.text('Sans serif'));
    expect(tester.look(prose).fontFamily, isNot('serif'));
    expect(tester.look(prose).fontSize, 16);

    final slider = find.byType(Slider);
    await tester.ensureVisible(slider);
    await tester.drag(slider, const Offset(1000, 0));
    await tester.settle(test);
    expect(test.appearance.value.size, ReadingSize.largest);
    expect(find.text('Largest'), findsOneWidget);
    expect(tester.look(prose).fontSize, 24);

    // Each still has a look of its own.
    expect(tester.look('A walk along the river').fontSize, 36);
    expect(tester.look('For next time').fontWeight, FontWeight.w600);
    expect(tester.look('much higher').fontWeight, FontWeight.bold);
    expect(tester.look('almost').fontStyle, FontStyle.italic);
    expect(tester.look('2580').fontFamily, 'monospace');
    // Quick notes and buttons aren't entries.
    expect(tester.look('Return the library books'), note);
    expect(tester.look('Sans serif').fontSize, control.fontSize);
    expect(tester.look('Sans serif').fontFamily, control.fontFamily);
  });

  testWidgets('nothing of the journal is on the page', (tester) async {
    await _open(tester);
    for (final own in ['By the sea', 'swam', 'Buy stamps']) {
      expect(find.textContaining(own, findRichText: true), findsNothing);
    }
  });

  testWidgets('entries look like the sample, and stay as they are', (
    tester,
  ) async {
    final test = await _open(tester);
    final before = await test.everything(tester);
    await tester.pick(test, find.text('Sans serif'));
    await tester.ensureVisible(find.byType(Slider));
    await tester.drag(find.byType(Slider), const Offset(1000, 0));
    await tester.settle(test);
    await tester.choose(find.byTooltip('Back'));
    await tester.choose(find.byTooltip('Back'));

    await tester.openEntry('By the sea');
    final style = JournalStyle.of(tester.element(find.byType(QuillEditor)));
    expect(tester.look('We ').fontFamily, style.prose.fontFamily);
    expect(tester.look('We ').fontFamily, isNot('serif'));
    expect(tester.look('We ').fontSize, 24);
    expect(tester.look('swam').fontWeight, FontWeight.bold);
    expect(tester.look('06:42').fontFamily, 'monospace');
    expect(tester.look('Tides').fontWeight, FontWeight.w600);
    expect(tester.look('Tides').fontSize, greaterThan(24));
    await tester.goBack();

    expect(await test.everything(tester), before);
    final entry = (await test.rows(tester)).firstWhere((row) => row.id == 'a');
    expect(entry.bodyDelta, _delta);
  });

  testWidgets('quick notes stay as they are, also with a text', (tester) async {
    final test = await openJournal(tester, {
      'c': EntryContent(
        kind: EntryKind.quickNote,
        day: Day(2026, 9, 18),
        title: 'Tides',
        body: plainText('High at noon.'),
      ),
    });
    Future<(TextStyle, TextStyle)> looks() async {
      await tester.openEntry('Tides');
      final field = tester.widget<EditableText>(
        find.descendant(
          of: find.widgetWithText(PrivateTextField, 'Tides'),
          matching: find.byType(EditableText),
        ),
      );
      final text = tester.look('High at noon.');
      await tester.goBack();
      return (field.style, text);
    }

    final (title, text) = await looks();
    expect(text.fontSize, 16);
    expect(text.fontFamily, isNot('serif'));
    expect(title.fontFamily, isNot('serif'));
    await tester.finish(
      () => test.appearance.change(const Appearance(size: ReadingSize.largest)),
    );
    await tester.pumpAndSettle();
    expect(await looks(), (title, text));
  });

  testWidgets('it comes on top of the text size of the device', (tester) async {
    final test = await openJournal(tester, _entries);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.finish(
      () => test.appearance.change(const Appearance(size: ReadingSize.larger)),
    );
    await tester.pumpAndSettle();
    await _openFromList(tester);
    final sample = find.textContaining('The water was', findRichText: true);
    await tester.scrollTo(sample, on: AppearanceScreen);
    final text = tester.widget<RichText>(sample);
    expect(tester.look('The water was ').fontSize, 20);
    expect(text.textScaler.scale(20), 40);
  });

  testWidgets('says so if a choice cannot be kept', (tester) async {
    final test = await _open(tester);
    await tester.pick(test, find.text('Dark'));
    final page = tester.element(find.byType(AppearanceScreen));

    // Where the next one would be written.
    final wall = Directory('${test.appearanceFile.path}.new')..createSync();
    addTearDown(() {
      if (wall.existsSync()) wall.deleteSync();
    });
    await tester.tap(find.text('Light'));
    await tester.see(find.textContaining("That wasn't saved"));
    await tester.pumpAndSettle();
    expect(Theme.of(page).brightness, Brightness.dark);
    expect(
      tester
          .widget<SegmentedButton<ThemeMode>>(
            find.byType(SegmentedButton<ThemeMode>),
          )
          .selected,
      {ThemeMode.dark},
    );
    expect(test.appearanceFile.readAsStringSync(), contains('"dark"'));

    wall.deleteSync();
    await tester.pick(test, find.text('Light'));
    expect(Theme.of(page).brightness, Brightness.light);
    expect(find.textContaining("That wasn't saved"), findsNothing);
  });

  testWidgets('a keyboard and a screen reader get everywhere', (tester) async {
    final test = await _open(tester);
    expect(
      tester.getSemantics(find.byType(Slider)),
      isSemantics(
        label: 'Text size of entries',
        value: 'Standard',
        increasedValue: 'Large',
        decreasedValue: 'Small',
        isSlider: true,
        hasIncreaseAction: true,
        hasDecreaseAction: true,
      ),
    );
    for (final title in ['Theme', 'Font of entries', 'Sample']) {
      expect(
        tester.getSemantics(find.text(title)),
        isSemantics(label: title, isHeader: true),
      );
    }
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    // Until the slider has it, whatever else there is.
    for (var times = 0; times < 12; times++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final place = FocusManager.instance.primaryFocus?.context;
      if (place?.findAncestorWidgetOfExactType<Slider>() != null) break;
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.settle(test);
    expect(test.appearance.value.size, ReadingSize.large);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  for (final (platform, width, height) in [
    (TargetPlatform.android, 320.0, 568.0),
    (TargetPlatform.macOS, 360.0, 400.0),
  ]) {
    testWidgets('large text fits on a small screen', (tester) async {
      final test = await openJournal(tester, _entries);
      await tester.finish(
        () => test.appearance.change(
          const Appearance(size: ReadingSize.largest, theme: ThemeMode.dark),
        ),
      );
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // Anything that doesn't fit is an error.
      tester.view.physicalSize =
          Size(width, height) * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      await _openFromList(tester);
      for (final choice in ['Light', 'Sans serif']) {
        await tester.pick(test, find.text(choice));
      }
      expect(test.appearance.value.theme, ThemeMode.light);
      expect(test.appearance.value.font, ReadingFont.sansSerif);
      await tester.scrollTo(
        find.text('Return the library books'),
        on: AppearanceScreen,
      );
      if (platform == TargetPlatform.android) {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      }
    }, variant: TargetPlatformVariant.only(platform));
  }
}
