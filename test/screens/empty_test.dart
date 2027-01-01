import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/widgets/empty_message.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/progress.dart';

import '../support/installed_app.dart';
import '../support/journal_app.dart';
import '../support/test_vault.dart';

const _getting = 'Getting your journal from Google Drive…';
const _notHere = "Your journal isn't here yet";
final _connect = find.widgetWithText(FilledButton, 'Connect Google Drive');

/// What is said is something that a screen reader says by itself.
void _expectSaid(WidgetTester tester, String title) {
  expect(find.byType(EmptyMessage), findsOneWidget);
  expect(find.text(title), findsOneWidget);
  expect(
    tester.getSemantics(find.text(title)),
    isSemantics(isLiveRegion: true),
  );
}

EntryContent _entry(String title) => EntryContent(
  kind: EntryKind.entry,
  day: const Day(2026, 9, 20),
  title: title,
);

extension on WidgetTester {
  /// Gets the journal of another device here, up to where the sync starts.
  Future<void> joinOther(TestVault test) async {
    // The other one takes real time, which the test's clock knows nothing about.
    await runAsync(() async {
      final other = await InstalledApp.withJournal(
        'The other one',
        test.account.folder,
      );
      await other.write('From the phone');
      await other.syncNow();
    });
    await pumpApp(test);
    await scrollAndTap(find.text('I have a journal on another device'));
    await see(_connect);
    await pumpAndSettle();
    await tap(_connect);
    await see(find.text('Your journal is in your Google Drive'));
    await pumpAndSettle();
    await type('Password', testPassword);
    await tap(find.widgetWithText(FilledButton, 'Open'));
    await see(find.text('Privatium'));
  }
}

void main() {
  testWidgets('a new journal asks for the first entry', (tester) async {
    await openJournal(tester);
    _expectSaid(tester, emptyJournal);
    expect(find.text('Show everything'), findsNothing);
    expect(find.text('Try again'), findsNothing);
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    await tester.choose(find.text('Write the first entry'));
    await tester.see(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.writeTitle('The first one');
    await tester.goBack();
    await tester.see(find.text('The first one'));
    expect(find.byType(EmptyMessage), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('all of that fits on a phone on its side', (tester) async {
    await openJournal(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // Anything that is cut off is an error.
    await tester.resize(860, 360);
    final button = find.text('Write the first entry').hitTestable();
    await tester.dragUntilVisible(
      button,
      find.byType(CustomScrollView),
      const Offset(0, -40),
    );
    await tester.pumpAndSettle();
    await tester.choose(button);
    await tester.see(find.byTooltip('Delete'));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('one that is on its way is not called empty', (tester) async {
    final test = await TestVault.empty(tester);
    final arrives = Completer<void>();
    test.account.wait = () async {
      // It is only opened with this.
      if (test.account.requests.contains('read keyring.enc')) {
        await arrives.future;
      }
    };
    await tester.joinOther(test);
    await tester.see(find.text(_getting));
    await tester.pump(const Duration(seconds: 1));
    _expectSaid(tester, _getting);
    expect(find.byType(WorkingBar), findsOneWidget);
    expect(find.text(emptyJournal), findsNothing);
    expect(find.text('Write the first entry'), findsNothing);

    arrives.complete();
    await tester.see(find.text('From the phone'));
    expect(find.byType(EmptyMessage), findsNothing);
  });

  testWidgets('nor is one that did not get here', (tester) async {
    final test = await TestVault.empty(tester);
    test.account.before = (request) {
      if (request.startsWith('read ops.')) {
        throw const StorageException(StorageProblem.offline);
      }
    };
    await tester.joinOther(test);
    await tester.see(find.text(_notHere));
    await tester.pumpAndSettle();
    _expectSaid(tester, _notHere);
    expect(find.text(emptyJournal), findsNothing);
    expect(find.byType(WorkingBar), findsNothing);

    // Still not, and then it is.
    await tester.tap(find.text('Sync now'));
    await tester.until(() => !test.sync.isRunning);
    await tester.see(find.text(_notHere));
    test.account.before = null;
    await tester.tap(find.text('Sync now'));
    await tester.see(find.text('From the phone'));
    expect(find.byType(EmptyMessage), findsNothing);
  });

  testWidgets('a search without a result leads back to everything', (
    tester,
  ) async {
    final test = await openJournal(tester, {'an entry': _entry('Lighthouse')});
    await tester.choose(find.byTooltip('Search'));
    tester.testTextInput.enterText('harbour');
    await tester.see(find.text('Nothing found.'));
    _expectSaid(tester, 'Nothing found.');
    expect(find.text('Write the first entry'), findsNothing);
    await tester.choose(find.text('Show everything'));
    await tester.see(find.byType(EntryTile));
    expect(await test.rows(tester), hasLength(1));
  });

  testWidgets('what cannot be read is no empty journal, and quotes nothing', (
    tester,
  ) async {
    final test = await openJournal(tester, {'an entry': _entry('Lighthouse')});
    Future<void> setMood(int mood) => tester.finish(
      () => test.database.customStatement('UPDATE entries SET mood = $mood'),
    );
    // There is no such mood.
    await setMood(9);
    await tester.choose(find.byTooltip('Search'));
    tester.testTextInput.enterText('lighth');
    const title = "Your entries can't be read right now";
    await tester.see(find.text(title));
    _expectSaid(tester, title);
    expect(find.text('Nothing found.'), findsNothing);
    final message = [
      for (final text in tester.widgetList<Text>(
        find.descendant(
          of: find.byType(EmptyMessage),
          matching: find.byType(Text),
        ),
      ))
        text.data!.toLowerCase(),
    ];
    expect(message.join(' '), isNot(contains('lighth')));
    await expectLater(tester, meetsGuideline(textContrastGuideline));

    await setMood(3);
    await tester.choose(find.text('Try again'));
    await tester.see(find.text('Lighthouse'));
    expect(find.byType(EmptyMessage), findsNothing);
  });

  for (final (size, platform) in [
    (const Size(320, 568), TargetPlatform.android),
    (const Size(360, 400), TargetPlatform.macOS),
  ]) {
    testWidgets('large text fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openJournal(tester);
      // Anything that doesn't fit is an error.
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      final button = find.text('Write the first entry');
      await tester.dragUntilVisible(
        button.hitTestable(),
        find.byType(CustomScrollView),
        const Offset(0, -100),
      );
      await tester.choose(button);
      await tester.see(find.byTooltip('Delete'));
    }, variant: TargetPlatformVariant.only(platform));
  }
}
