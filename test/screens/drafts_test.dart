import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/screens/entry_screen.dart';
import 'package:privatium/screens/unlock_screen.dart';
import 'package:privatium/vault/auto_lock.dart';
import 'package:privatium/vault/drafts.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/vault/vault_crypto.dart';
import 'package:privatium/widgets/progress.dart';

import '../support/fake_biometric_seal.dart';
import '../support/journal_app.dart';
import '../support/rich_text.dart';
import '../support/test_vault.dart';

extension on WidgetTester {
  /// Waits for the journal, and for what it may have to say.
  Future<void> seeList() async {
    await until(
      () => newEntry.evaluate().isNotEmpty,
      reason: 'to see the journal',
    );
    await runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await pumpAndSettle();
  }

  /// Changes the locked journal of [test] while the app doesn't look.
  Future<void> behindTheApp(
    TestVault test,
    Future<void> Function(JournalDatabase database) change,
  ) async => await runAsync(() async {
    final vault = await Vault.open(
      folder: test.folder,
      crypto: await VaultCrypto.load(),
      biometrics: FakeBiometricSeal(),
    );
    await vault.unlockWithPassword(testPassword);
    await change(vault.database);
    await vault.lock();
  });
}

/// What happens to what couldn't be saved when the journal locks by itself.
void main() {
  final sea = EntryContent(
    kind: EntryKind.entry,
    day: const Day(2026, 6, 8),
    time: const ClockTime(21, 0),
    title: 'By the sea',
    body: plainText('We swam.'),
    mood: Mood.happy,
  );
  const saved = 'Your last changes are saved now';
  const notSaved = "Your last changes still aren't saved";

  /// On the page of an entry, with a change that can't be saved.
  Future<TestVault> writing(WidgetTester tester) async {
    final test = await openJournal(tester, {'sea': sea});
    await tester.openEntry('By the sea');
    await fillDisk(tester, test);
    await tester.write(' It was cold.');
    await tester.see(find.text('Not saved'));
    return test;
  }

  List<File> draftsOf(TestVault test) => [
    for (final file in test.folder.listSync().whereType<File>())
      if (file.uri.pathSegments.last.startsWith('draft.')) file,
  ];

  Future<void> unlock(WidgetTester tester, TestVault test) async {
    await tester.finish(() => test.vault.unlockWithPassword(testPassword));
    await tester.pump();
  }

  testWidgets('it locks on time, and says after that what is not saved', (
    tester,
  ) async {
    final log = <String?>[];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => log.add(message);
    addTearDown(() => debugPrint = original);

    final test = await openJournal(tester, {'sea': sea});
    var now = DateTime.utc(2026);
    final lock = AutoLock(test.vault, clock: () => now)..start();
    addTearDown(lock.stop);
    await tester.openEntry('By the sea');
    await fillDisk(tester, test);
    await tester.write(' It was cold.');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.see(find.text('Not saved'));
    now = now.add(const Duration(minutes: 6));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    // Right away, whatever is still being tried.
    expect(test.vault.status, VaultStatus.locked);
    expect(() => test.vault.sealer, throwsStateError);
    await tester.see(find.text('Unlock'));
    for (final secret in ['cold', 'swam', 'By the sea', 'saved', 'changes']) {
      expect(find.textContaining(secret), findsNothing, reason: secret);
    }

    await unlock(tester, test);
    await tester.see(find.text(notSaved));
    final file = draftsOf(test).single;
    // It is sealed, and nothing of it is in the log.
    final written = String.fromCharCodes(file.readAsBytesSync());
    for (final secret in ['cold', 'swam', 'sea']) {
      expect(written, isNot(contains(secret)));
      expect('$log', isNot(contains(secret)));
    }

    // Still no room for it.
    await tester.tap(find.text(notSaved));
    await tester.pump();
    await tester.see(find.text(notSaved));
    expect((await test.row(tester)).bodyText, 'We swam.');

    await emptyDisk(tester, test);
    await tester.tap(find.text(notSaved));
    await tester.see(find.text(saved));
    expect(find.text(notSaved), findsNothing);
    final row = await test.row(tester);
    expect((row.title, row.bodyText), ('By the sea', 'We swam. It was cold.'));
    expect((row.mood, row.entryTime), (Mood.happy, const ClockTime(21, 0)));
    expect(draftsOf(test), isEmpty);
    await tester.tap(find.text(saved));
    await tester.pump();
    expect(find.text(saved), findsNothing);
    debugPrint = original;
  });

  testWidgets('it is saved as soon as that works again', (tester) async {
    final test = await writing(tester);
    final database = test.database;
    await tester.finish(test.vault.lock);
    expect(draftsOf(test), hasLength(1));
    expect(database.closed, completes);

    // By the time that someone comes back, there is room again.
    await tester.behindTheApp(test, (database) async {
      await database.customStatement('DROP TRIGGER full');
    });
    await unlock(tester, test);
    await tester.see(find.text(saved));
    expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    expect(draftsOf(test), isEmpty);

    // And said once.
    await tester.finish(test.vault.lock);
    await unlock(tester, test);
    await tester.seeList();
    expect(find.text(saved), findsNothing);
  });

  testWidgets('nothing is kept or said if the last try works', (tester) async {
    final test = await writing(tester);
    await emptyDisk(tester, test);
    await tester.finish(test.vault.lock);
    expect(draftsOf(test), isEmpty);
    await unlock(tester, test);
    await tester.seeList();
    expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    expect(find.text(saved), findsNothing);
    expect(find.text(notSaved), findsNothing);
  });

  testWidgets('nor if someone locks it without saving', (tester) async {
    final test = await writing(tester);
    await tester.finish(() => test.vault.lock(byHand: true));
    expect(draftsOf(test), isEmpty);
    await unlock(tester, test);
    await tester.seeList();
    expect(find.text(notSaved), findsNothing);
  });

  testWidgets('a new entry with a new tag comes back too', (tester) async {
    final test = await openJournal(tester);
    await tester.finish(
      () => test.database.customStatement(
        'CREATE TRIGGER full BEFORE INSERT ON entries '
        "BEGIN SELECT RAISE(ABORT, 'full'); END",
      ),
    );
    await tester.create();
    await tester.writeTitle('In the hills');
    await tester.openDetails();
    await tester.type('Add a tag', 'Lake');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.see(find.text('Not saved'));
    await tester.finish(test.vault.lock);
    await unlock(tester, test);
    await tester.see(find.text(notSaved));
    expect(await test.rows(tester), isEmpty);
    await emptyDisk(tester, test);
    await tester.tap(find.text(notSaved));
    await tester.see(find.text(saved));
    await tester.see(find.text('#Lake'));
    final row = await test.row(tester);
    expect(row.title, 'In the hills');
    expect(row.tagIds, hasLength(1));
  });

  testWidgets(
    'a tag that is only typed, when it locks by itself with a full disk',
    (tester) async {
      final test = await openJournal(tester, {'sea': sea});
      await tester.openEntry('By the sea');
      await tester.openDetails();
      await fillDisk(tester, test);
      await tester.enterText(field('Add a tag'), 'travel');
      await tester.pump();

      await tester.finish(test.vault.lock);
      expect(draftsOf(test), hasLength(1));
      await unlock(tester, test);
      await tester.see(find.text(notSaved));
      expect((await test.row(tester)).tagIds, isEmpty);

      await emptyDisk(tester, test);
      await tester.tap(find.text(notSaved));
      await tester.see(find.text(saved));
      expect((await test.row(tester)).tagIds, hasLength(1));
      final tags = await tester.finish(
        () => test.database.select(test.database.tags).get(),
      );
      expect(tags.single.name, 'travel');
      expect(draftsOf(test), isEmpty);
    },
  );

  testWidgets('what the entry says by then is kept as a copy', (tester) async {
    final test = await writing(tester);
    await tester.finish(test.vault.lock);
    await tester.behindTheApp(test, (database) async {
      await database.customStatement('DROP TRIGGER full');
      final journal = Journal(database);
      final (:content, :stamp) = (await journal.readEntry('sea'))!;
      await journal.saveEntry(
        'sea',
        content.copyWith(body: plainText('We rowed.')),
        madeFrom: stamp,
      );
    });
    await unlock(tester, test);
    await tester.see(find.text(saved));
    expect([
      for (final row in await test.rows(tester)) row.bodyText,
    ], unorderedEquals(['We swam. It was cold.', 'We rowed.']));
  });

  testWidgets('one that is damaged is said to be lost', (tester) async {
    final test = await writing(tester);
    await tester.finish(test.vault.lock);
    final file = draftsOf(test).single;
    file.writeAsBytesSync(file.readAsBytesSync()..[100] ^= 1);
    await unlock(tester, test);
    await tester.see(find.text('Some of your last changes are lost'));
    expect((await test.row(tester)).bodyText, 'We swam.');
    expect(draftsOf(test), isEmpty);
  });

  testWidgets('what is lost and what is not saved are told apart', (
    tester,
  ) async {
    final test = await writing(tester);
    await tester.finish(test.vault.lock);
    final good = draftsOf(test).single;
    File('${test.folder.path}/${DraftFiles.newName()}')
        .writeAsBytesSync(good.readAsBytesSync()..[100] ^= 1);
    const lost = 'Some of your last changes are lost';
    await unlock(tester, test);
    await tester.see(find.text(notSaved));
    // What can still be saved comes first.
    expect(
      tester.getTopLeft(find.text(notSaved)).dy,
      lessThan(tester.getTopLeft(find.text(lost)).dy),
    );

    // Another try doesn't make anyone miss that something is lost.
    await tester.tap(find.text(notSaved));
    await tester.see(find.byType(WorkingIcon));
    await tester.until(
      () => find.byType(WorkingIcon).evaluate().isEmpty,
      reason: 'for that try to end',
    );
    expect(find.text(notSaved), findsOneWidget);
    expect(find.text(lost), findsOneWidget);

    // And closing that leaves the way to try again.
    await tester.tap(find.text(lost));
    await tester.pump();
    expect(find.text(lost), findsNothing);
    expect(find.text(notSaved), findsOneWidget);
    await emptyDisk(tester, test);
    await tester.tap(find.text(notSaved));
    await tester.see(find.text(saved));
    expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
  });

  testWidgets('what is not saved stays in view, whatever someone looks for', (
    tester,
  ) async {
    final test = await writing(tester);
    await tester.finish(test.vault.lock);
    await unlock(tester, test);
    await tester.see(find.text(notSaved));
    await tester.see(find.text('Not now'));
    await tester.pumpAndSettle();
    await tester.pressIcon('Search');
    tester.testTextInput.enterText('nothing like this');
    await tester.see(find.text('Show everything'));
    await tester.pumpAndSettle();
    expect(find.text(notSaved).hitTestable(), findsOneWidget);
    // What can wait is out of the way.
    expect(find.text('Not now').hitTestable(), findsNothing);
    await tester.pressIcon('Close search');
    await tester.pumpAndSettle();

    // On the page of one day too.
    final findDay = find.byTooltip('Find a day in June 2026');
    await tester.see(findDay);
    await tester.pumpAndSettle();
    await tester.choose(findDay);
    final day = find.bySemanticsLabel('Monday, June 8, 2026, 1 entry');
    await tester.see(day);
    await tester.choose(day);
    await tester.see(find.text('Back to all entries'));
    await tester.pumpAndSettle();
    expect(find.text(notSaved).hitTestable(), findsOneWidget);
    expect(find.text('Not now').hitTestable(), findsNothing);

    await emptyDisk(tester, test);
    await tester.tap(find.text(notSaved).hitTestable());
    await tester.until(
      () => find.text(notSaved).evaluate().isEmpty,
      reason: 'for it to be saved',
    );
    expect((await test.row(tester)).bodyText, 'We swam. It was cold.');
    await tester.choose(find.text('Back to all entries'));
    await tester.see(find.text(saved));
  });

  group('with a quick note in front of an entry, and neither saved,', () {
    const variant = TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    });

    Future<TestVault> writingBoth(WidgetTester tester) async {
      final test = await openJournal(tester, {'sea': sea});
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        await tester.resize(1280, 760);
      }
      await tester.openEntry('By the sea');
      await tester.write(' It was cold.');
      await tester.choose(newNote);
      await tester.writeTitle('Buy stamps');
      await fillDisk(tester, test, alsoForNew: true);
      await tester.until(
        () => find.text('Not saved').evaluate().length == 2,
        reason: 'for both to fail',
      );
      return test;
    }

    void expectNothingToSee() {
      expect(find.byType(EntryScreen), findsNothing);
      for (final secret in ['cold', 'swam', 'By the sea', 'stamps']) {
        expect(
          find.textContaining(secret, findRichText: true),
          findsNothing,
          reason: secret,
        );
      }
    }

    Future<void> expectBoth(WidgetTester tester, TestVault test) async =>
        expect(
          [
            for (final row in await test.rows(tester))
              (row.kind, row.title, row.bodyText),
          ],
          unorderedEquals([
            (EntryKind.entry, 'By the sea', 'We swam. It was cold.'),
            (EntryKind.quickNote, 'Buy stamps', ''),
          ]),
        );

    testWidgets('both are hidden at once and come back', (tester) async {
      final test = await writingBoth(tester);
      final locking = test.vault.lock();
      expect(test.vault.status, VaultStatus.locked);
      await tester.pump();
      expectNothingToSee();
      expect(find.byType(UnlockScreen), findsOneWidget);
      await tester.finish(() => locking);
      expect(draftsOf(test), hasLength(2));
      for (final file in draftsOf(test)) {
        final written = String.fromCharCodes(file.readAsBytesSync());
        expect(written, isNot(contains('stamps')));
        expect(written, isNot(contains('cold')));
      }

      await unlock(tester, test);
      await tester.see(find.text(notSaved));
      expect(draftsOf(test), hasLength(2));
      await emptyDisk(tester, test);
      await tester.tap(find.text(notSaved));
      await tester.see(find.text(saved));
      expect(draftsOf(test), isEmpty);
      await expectBoth(tester, test);
    }, variant: variant);

    testWidgets('one comes back even if the other still cannot', (
      tester,
    ) async {
      final test = await writingBoth(tester);
      await tester.finish(test.vault.lock);
      await tester.behindTheApp(
        test,
        (database) => database.customStatement('DROP TRIGGER full_for_new'),
      );
      await unlock(tester, test);
      await tester.see(find.text(notSaved));
      expect(draftsOf(test), hasLength(1));
      final rows = await test.rows(tester);
      expect(rows, hasLength(2));
      expect(rows.firstWhere((row) => row.id == 'sea').bodyText, 'We swam.');
      await emptyDisk(tester, test);
      await tester.tap(find.text(notSaved));
      await tester.see(find.text(saved));
      await expectBoth(tester, test);
    }, variant: variant);

    testWidgets('the keys to lock hide both, and ask', (tester) async {
      final test = await writingBoth(tester);
      await tester.command(LogicalKeyboardKey.keyL);
      expectNothingToSee();
      await tester.see(find.text('Lock without saving?'));
      await tester.pumpAndSettle();
      expectNothingToSee();
      await tester.choose(find.text('Stay'));
      expect(find.text('Buy stamps'), findsOneWidget);
      expect(find.byType(EntryScreen), findsNWidgets(2));
      expect(tester.isInTitle, isTrue);

      await tester.command(LogicalKeyboardKey.keyL);
      await tester.see(find.text('Lock without saving?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lock'));
      await tester.see(find.byType(UnlockScreen));
      await tester.until(
        () => draftsOf(test).isEmpty,
        reason: 'as someone gave up on them',
      );
      await unlock(tester, test);
      await tester.seeList();
      expect(find.text(notSaved), findsNothing);
      expect((await test.row(tester)).bodyText, 'We swam.');
    }, variant: variant);

    testWidgets('quitting asks once, and saves both if it can', (tester) async {
      final test = await writingBoth(tester);
      await tester.askToQuit();
      await tester.see(find.text('Quit without saving?'));
      expect(find.byType(AlertDialog), findsOneWidget);
      expectNothingToSee();
      await tester.pumpAndSettle();
      await tester.choose(find.text('Stay'));
      expect(test.ended, isFalse);
      await emptyDisk(tester, test);
      final left = await tester.quit(test);
      final rows = (await tester.runAsync(() async {
        await left.unlockWithPassword(testPassword);
        final rows = await left.database.select(left.database.entries).get();
        await left.lock();
        return rows;
      }))!;
      expect(
        [for (final row in rows) '${row.title}: ${row.bodyText}'],
        unorderedEquals(['By the sea: We swam. It was cold.', 'Buy stamps: ']),
      );
    }, variant: variant);
  });
}
