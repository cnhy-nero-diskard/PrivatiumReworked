import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/private_text_field.dart';
import 'package:privatium/widgets/update_status.dart';

import '../support/journal_app.dart';
import '../support/test_vault.dart';
import '../support/updates.dart';

const _mac = TargetPlatformVariant({TargetPlatform.macOS});

final _card = find.widgetWithText(Card, 'Later');
final _offer = find.text('Version 1.2.0 is available');

extension on WidgetTester {
  /// The app with an entry in the journal, as a release build that syncs.
  Future<TestVault> openApp({bool isRelease = true}) async {
    final test = await TestVault.withJournal(this);
    test.isRelease = isRelease;
    await finish(
      () => test.journal.saveEntry(
        'one',
        const EntryContent(
          kind: EntryKind.entry,
          day: Day(2026, 12, 28),
          title: 'An entry',
        ),
      ),
    );
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpApp(test);
    await see(find.byType(EntryTile));
    await finish(test.sync.connect);
    await synced(test);
    return test;
  }

  Future<void> synced(TestVault test) => until(
    () => !test.sync.isRunning && test.sync.lastDone != null,
    reason: 'for a sync',
  );

  /// Sends a version of the app, and syncs.
  Future<void> send(
    TestVault test, {
    String version = '1.2.0',
    int build = 5,
    String news = '• Entries can have a photo.\n• It is quicker.',
  }) async {
    test.account.folder.putUpdate(
      test.vault.sealer,
      version: version,
      build: build,
      news: news,
    );
    await finish(test.sync.sync);
    await pumpAndSettle();
  }

  Future<void> lockAndUnlock(TestVault test) async {
    await finish(test.vault.lock);
    await finish(() => test.vault.unlockWithPassword(testPassword));
    await see(find.byType(EntryTile));
    await until(() => test.updater.update != null, reason: 'for the update');
    await synced(test);
    // By then, the updater has also read what it wants to know.
    await finish(() => test.database.readMeta(''));
    await pumpAndSettle();
  }
}

void main() {
  group('on the home page', () {
    testWidgets('a newer version is offered, and the entries stay', (
      tester,
    ) async {
      final test = await tester.openApp();
      expect(_card, findsNothing);
      await tester.send(test);
      expect(find.descendant(of: _card, matching: _offer), findsOneWidget);
      expect(
        find.descendant(
          of: _card,
          matching: find.text('• Entries can have a photo.\n• It is quicker.'),
        ),
        findsOneWidget,
      );
      expect(find.byType(EntryTile), findsOneWidget);

      await tester.choose(find.text('Update'));
      expect(find.byType(EntryTile), findsNothing);
      expect(_offer, findsOneWidget);
      expect(find.text('This phone still has version 1.1.0.'), findsOneWidget);
      expect(find.text("What's new"), findsOneWidget);
      expect(find.textContaining('It is quicker.'), findsOneWidget);
      expect(find.textContaining('adb install -r'), findsOneWidget);
      expect(find.textContaining('Never uninstall'), findsOneWidget);
      await tester.choose(find.byType(BackButton));
      expect(_card, findsOneWidget);
    });

    testWidgets('it can wait for a week', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      await tester.choose(find.text('Later'));
      expect(_card, findsNothing);
      await tester.lockAndUnlock(test);
      expect(_card, findsNothing);

      // The settings still have it.
      await tester.pressIcon('Settings');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        _offer,
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.choose(_offer);
      expect(find.text('This phone still has version 1.1.0.'), findsOneWidget);
      await tester.choose(find.byType(BackButton));
      await tester.choose(find.byType(BackButton));

      test.ahead = const Duration(days: 6, hours: 23);
      await tester.lockAndUnlock(test);
      expect(_card, findsNothing);
      test.ahead = const Duration(days: 7, hours: 1);
      await tester.lockAndUnlock(test);
      expect(_card, findsOneWidget);
    });

    testWidgets('but an even newer one does not wait with it', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      await tester.choose(find.text('Later'));
      expect(_card, findsNothing);
      test.ahead = const Duration(days: 1);
      await tester.send(test, version: '1.3.0', build: 6);
      expect(find.text('Version 1.3.0 is available'), findsOneWidget);
      expect(_card, findsOneWidget);
    });

    testWidgets('a wrong clock does not hide it for good', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      test.ahead = const Duration(days: 9000);
      await tester.choose(find.text('Later'));
      expect(_card, findsNothing);
      test.ahead = Duration.zero;
      await tester.lockAndUnlock(test);
      expect(_card, findsOneWidget);
    });

    testWidgets('it is not in the way of a search', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      expect(_card, findsOneWidget);
      await tester.pressIcon('Search');
      await tester.enterText(find.byType(PrivateTextField), 'entry');
      await tester.until(
        () => _card.evaluate().isEmpty,
        reason: 'the card to be gone',
      );
      await tester.pumpAndSettle();
      expect(find.byType(EntryTile), findsOneWidget);
      await tester.pressIcon('Close search');
      await tester.see(_card);
    });

    testWidgets('a long story is cut short, but not on its page', (
      tester,
    ) async {
      final test = await tester.openApp();
      final news = [
        for (var at = 1; at <= 40; at++) '• Something new, number $at.',
      ].join('\n');
      await tester.send(test, news: news);
      expect(find.byType(EntryTile), findsOneWidget);
      expect(tester.getSize(_card).height, lessThan(300));
      await tester.choose(find.text('Update'));
      expect(tester.getSize(find.text(news)).height, greaterThan(600));
    });

    testWidgets('a debug build says nothing', (tester) async {
      final test = await tester.openApp(isRelease: false);
      await tester.send(test);
      expect(test.sync.update, isNotNull);
      expect(_card, findsNothing);
      expect(find.textContaining('1.2.0'), findsNothing);
    });
  });

  testWidgets('a Mac says that it is behind, and how it is replaced', (
    tester,
  ) async {
    final test = await tester.openApp();
    await tester.send(test);
    expect(_offer, findsOneWidget);
    expect(find.text('Update'), findsNothing);
    await tester.choose(find.text('How to update'));
    expect(find.text('This Mac still has version 1.1.0.'), findsOneWidget);
    expect(find.textContaining('Applications folder'), findsOneWidget);
    expect(find.textContaining('adb'), findsNothing);
  }, variant: _mac);

  group('its page', () {
    Future<void> open(WidgetTester tester) async {
      await tester.pressIcon('Settings');
      await tester.pumpAndSettle();
      final version = find.text('Version 1.1.0 (4)');
      await tester.scrollUntilVisible(
        version,
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.choose(version);
    }

    testWidgets('also says what to do if there is none', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      await open(tester);
      expect(_offer, findsOneWidget);

      // It is taken away while someone looks at it.
      test.account.folder.removeUpdates();
      await tester.finish(test.sync.sync);
      await tester.pumpAndSettle();
      expect(_offer, findsNothing);
      expect(find.text('Up to date'), findsOneWidget);
      expect(
        find.textContaining('Settings > Send update on the Mac'),
        findsOneWidget,
      );
      expect(find.text("What's new"), findsNothing);
      expect(find.text(updateByHand), findsOneWidget);

      await tester.finish(test.sync.turnOff);
      await tester.pumpAndSettle();
      expect(find.textContaining('through sync, which is off'), findsOneWidget);
      expect(find.textContaining('Settings > Sync'), findsOneWidget);
      expect(find.text(updateByHand), findsOneWidget);
    });

    testWidgets('large text fits on a small screen', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final test = await tester.openApp();
      tester.view.physicalSize = const Size(320, 568);
      await tester.send(test);
      Future<void> check() async {
        for (final guideline in [
          androidTapTargetGuideline,
          labeledTapTargetGuideline,
          textContrastGuideline,
        ]) {
          await expectLater(tester, meetsGuideline(guideline));
        }
      }

      await tester.ensureVisible(find.text('Later'));
      await tester.pumpAndSettle();
      await check();
      await tester.scrollAndTap(find.text('Update'));
      await tester.pumpAndSettle();
      await check();
      await tester.ensureVisible(find.text(updateByHand));
      await tester.pumpAndSettle();
      await check();
    });
  });
}
