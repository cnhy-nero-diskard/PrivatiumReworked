import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/screens/update_screen.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/widgets/progress.dart';
import 'package:privatium/widgets/status_card.dart';
import 'package:privatium/widgets/update_status.dart';

import '../support/fake_account.dart';
import '../support/installed_app.dart';
import '../support/sync_device.dart' show shownIn;
import '../support/test_vault.dart';
import '../support/updates.dart';

const _mac = TargetPlatformVariant({TargetPlatform.macOS});
const _waitingForBrowser = 'Sign in to Google in your browser, then come back.';
final _connect = find.widgetWithText(FilledButton, 'Connect Google Drive');

extension on WidgetTester {
  /// Writes an entry behind the app's back.
  Future<void> write(TestVault test, String title) => finish(
    () => test.journal.saveEntry(
      title,
      EntryContent(
        kind: EntryKind.entry,
        day: Day.of(DateTime.now()),
        title: title,
      ),
    ),
  );

  Future<void> openSettings() async {
    await tap(find.byTooltip(RegExp('^Settings')));
    await see(find.text('Lock automatically'));
    await pump(const Duration(seconds: 1));
  }

  Future<void> openSync() async {
    await openSettings();
    final sync = find.widgetWithText(ListTile, 'Sync');
    await scrollUntilVisible(
      sync,
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await scrollAndTap(sync);
    await pump(const Duration(seconds: 1));
  }

  /// Turns sync on without the pages.
  Future<void> connect(TestVault test) async {
    await finish(test.sync.connect);
    await synced(test);
  }

  Future<void> synced(TestVault test) => until(
    () => !test.sync.isRunning && test.sync.lastDone != null,
    reason: 'for a sync',
  );

  /// What there is on another device, which syncs with the same account.
  Future<InstalledApp> otherDevice(
    TestVault test, {
    String text = 'From the phone',
  }) async => (await runAsync(() async {
    final other = await InstalledApp.withJournal(
      'The other one',
      test.account.folder,
    );
    await other.write(text);
    await other.syncNow();
    return other;
  }))!;
}

void main() {
  group('in Settings', () {
    testWidgets('sync is turned on, and off again', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.write(test, 'Something');
      await tester.openSettings();
      expect(find.widgetWithText(ListTile, 'Off'), findsOneWidget);
      await tester.scrollAndTap(find.text('Sync'));
      await tester.see(_connect);
      await tester.tap(_connect);
      await tester.see(find.widgetWithText(FilledButton, 'Sync now'));
      expect(find.textContaining(RegExp('^Synced at ')), findsOneWidget);
      expect(find.text('This device · Version 1.1.0 (4)'), findsOneWidget);
      expect(test.account.folder.ops, hasLength(1));

      await tester.scrollAndTap(find.text('Stop syncing this device'));
      await tester.see(find.text('Stop'));
      await tester.tap(find.text('Stop'));
      await tester.see(_connect);
      expect(test.sync.isOn, isFalse);
      expect(test.account.folder.ops, hasLength(1));
    });

    testWidgets('it shows which version each device has', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.connect(test);
      Finder version(String device, String text) => find.descendant(
        of: find.widgetWithText(ListTile, device),
        matching: find.text(text),
      );
      Future<void> sync() => tester.finish(test.sync.sync);

      final other = (await tester.runAsync(
        () => InstalledApp.joined('The other one', test.account.folder),
      ))!;
      await sync();
      await tester.openSync();
      expect(
        version('Phone', 'This device · Version 1.1.0 (4)'),
        findsOneWidget,
      );
      // Version 1.0.1 doesn't say.
      expect(version('The other one', 'Version unknown'), findsOneWidget);

      other.info = const DeviceInfo(
        name: 'The other one',
        platform: 'test',
        version: '1.1.1',
        build: 5,
      );
      await tester.runAsync(other.syncNow);
      await sync();
      await tester.see(version('The other one', 'Version 1.1.1 (5)'));
      expect(find.textContaining('unknown'), findsNothing);
    });

    testWidgets('it looks different while it syncs, and after that', (
      tester,
    ) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.connect(test);
      await tester.openSync();
      Status status() =>
          tester.widget<StatusCard>(find.byType(StatusCard)).status;
      final device = find.text('This device · Version 1.1.0 (4)');
      final again = find.widgetWithText(ListTile, 'Send everything again');
      expect(status(), Status.done);
      expect(find.byType(WorkingBar), findsNothing);

      final held = Completer<void>();
      test.account.wait = () => held.future;
      final requests = test.account.requests..clear();
      await tester.scrollAndTap(find.text('Sync now'));
      await tester.see(find.text('Syncing…'));
      expect(status(), Status.working);
      expect(find.byType(WorkingBar), findsOneWidget);
      expect(device, findsOneWidget);
      // There is no way to begin another one meanwhile.
      expect(find.text('Sync now'), findsNothing);
      expect(tester.widget<ListTile>(again).enabled, isFalse);
      await tester.tap(find.byType(WorkingIcon), warnIfMissed: false);
      await tester.tap(again);
      held.complete();
      test.account.wait = null;
      await tester.see(find.text('Sync now'));
      expect(requests, ['list']);
      expect(status(), Status.done);

      // Without a connection there is nothing to do about it.
      test.account.isOffline = true;
      await tester.scrollAndTap(find.text('Sync now'));
      await tester.see(find.text("Google Drive can't be reached"));
      expect(status(), Status.unavailable);
      expect(find.textContaining('stays on this device'), findsOneWidget);
      expect(find.textContaining(RegExp('^Synced at ')), findsOneWidget);
      expect(device, findsOneWidget);
      test.account.isOffline = false;

      // This one does need someone.
      test.account.before = (_) =>
          throw const StorageException(StorageProblem.full);
      await tester.scrollAndTap(find.text('Sync now'));
      await tester.see(find.text("Couldn't sync"));
      expect(status(), Status.failed);
      expect(find.textContaining('no room left'), findsOneWidget);
      expect(device, findsOneWidget);
      test.account.before = null;
      await tester.scrollAndTap(find.text('Sync now'));
      await tester.see(find.textContaining(RegExp('^Synced at ')));
      await tester.until(
        () => status() == Status.done,
        reason: 'for it to work again',
      );
      expect(find.textContaining('no room left'), findsNothing);
    });

    testWidgets('it says what is wrong with the account', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.openSync();
      for (final (problem, reason, text) in [
        (StorageProblem.offline, null, "Google Drive can't be reached"),
        (StorageProblem.signedOut, null, 'needs your permission'),
        (StorageProblem.full, null, 'no room left'),
        (StorageProblem.refused, '403 accessNotConfigured', "isn't turned on"),
        (StorageProblem.refused, 'DEVELOPER_ERROR 10: ', 'SHA-1'),
        (StorageProblem.refused, 'invalid_client', '(invalid_client)'),
      ]) {
        test.account.answer = () async =>
            throw StorageException(problem, reason);
        await tester.tap(_connect);
        await tester.see(find.textContaining(text));
        expect(test.sync.isOn, isFalse);
      }
    });

    testWidgets('a computer waits for the browser', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      tester.view.physicalSize = const Size(1100, 800);
      await tester.pumpAndSettle();
      await tester.openSync();
      const waiting = 'Sign in to Google in your browser, then come back.';
      final answers = <Completer<String?>>[];
      test.account.answer = () {
        answers.add(Completer());
        return answers.last.future;
      };
      expect(find.text(waiting), findsNothing);
      await tester.tap(_connect);
      await tester.see(find.text(waiting));
      expect(test.account.wasCancelled, isFalse);
      await tester.tap(find.text('Cancel'));
      expect(test.account.wasCancelled, isTrue);
      answers.last.complete(null);
      await tester.see(_connect);
      expect(find.text(waiting), findsNothing);

      // Leaving the page is the same.
      test.account.wasCancelled = false;
      await tester.tap(_connect);
      await tester.see(find.text(waiting));
      await tester.tap(find.byType(BackButton).last);
      await tester.pumpAndSettle();
      expect(test.account.wasCancelled, isTrue);
    }, variant: _mac);

    testWidgets('a computer opens another journal without the browser', (
      tester,
    ) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.connect(test);
      // Someone has removed Privatium from their Drive, and started again.
      test.account.folder.empty();
      await tester.otherDevice(test);
      await tester.finish(test.sync.sync);
      tester.view.physicalSize = const Size(1100, 800);
      await tester.pumpAndSettle();
      await tester.openSync();
      final answer = Completer<void>();
      test.account.wait = () => answer.future;
      final asked = test.account.asked;
      await tester.tap(find.widgetWithText(FilledButton, 'Open it'));
      await tester.see(find.textContaining('Opening the journal'));
      expect(find.textContaining('in your browser'), findsNothing);
      expect(test.account.asked, asked);
      await tester.tap(find.text('Cancel'));
      expect(test.account.wasCancelled, isTrue);
      answer.complete();
      await tester.until(
        () => find.text('Cancel').evaluate().isEmpty,
        reason: 'for it to be cancelled',
      );
      expect(find.textContaining('Opening the journal'), findsNothing);
      expect(find.text('Your journal is in your Google Drive'), findsNothing);
    }, variant: _mac);

    testWidgets('a computer waits for the browser to sign in again', (
      tester,
    ) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.connect(test);
      test.account.before = (_) =>
          throw const StorageException(StorageProblem.signedOut);
      await tester.finish(test.sync.sync);
      test.account.before = null;
      tester.view.physicalSize = const Size(1100, 800);
      await tester.pumpAndSettle();
      await tester.openSync();
      final answer = Completer<String?>();
      test.account.answer = () => answer.future;
      final asked = test.account.asked;
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.see(find.text(_waitingForBrowser));
      expect(find.textContaining('Opening the journal'), findsNothing);
      expect(test.account.asked, asked + 1);
      await tester.tap(find.text('Cancel'));
      expect(test.account.wasCancelled, isTrue);
      answer.complete(null);
      await tester.until(
        () => find.text('Cancel').evaluate().isEmpty,
        reason: 'for it to be cancelled',
      );
      expect(find.text(_waitingForBrowser), findsNothing);
    }, variant: _mac);

    testWidgets('a copy that cannot sign in says so', (tester) async {
      final test = await TestVault.withJournal(tester);
      test.account.isAvailable = false;
      await tester.pumpApp(test);
      await tester.openSync();
      expect(find.textContaining('was built without'), findsOneWidget);
      expect(_connect, findsNothing);
    });
  });

  group('another device', () {
    testWidgets('gets the journal by its password', (tester) async {
      final test = await TestVault.empty(tester);
      await tester.pumpApp(test);
      await tester.scrollAndTap(
        find.text('I have a journal on another device'),
      );
      await tester.see(_connect);
      await tester.pumpAndSettle();
      await tester.tap(_connect);
      await tester.see(find.textContaining('There is no journal in that'));

      await tester.otherDevice(test);
      await tester.tap(_connect);
      await tester.see(find.text('Your journal is in your Google Drive'));
      await tester.pumpAndSettle();
      await tester.type('Password', 'a guess');
      await tester.tap(find.widgetWithText(FilledButton, 'Open'));
      await tester.see(find.text("That isn't the password."));
      await tester.type('Password', testPassword);
      await tester.tap(find.widgetWithText(FilledButton, 'Open'));
      await tester.see(find.text('Privatium'));
      await tester.see(find.text('From the phone'));
      await tester.synced(test);
      expect(find.textContaining(RegExp('^Synced at ')), findsOneWidget);
    });

    testWidgets('gets it by its recovery code', (tester) async {
      final test = await TestVault.empty(tester);
      final other = await tester.otherDevice(test);
      await tester.pumpApp(test);
      await tester.scrollAndTap(
        find.text('I have a journal on another device'),
      );
      await tester.see(_connect);
      await tester.pumpAndSettle();
      await tester.tap(_connect);
      await tester.see(find.text('Your journal is in your Google Drive'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forgot your password?'));
      await tester.pump();
      await tester.type('Recovery code', other.recoveryCode.words.join(' '));
      await tester.tap(find.widgetWithText(FilledButton, 'Open'));
      await tester.see(find.text('From the phone'));
      // It is the same as when it was unlocked that way.
      expect(find.text('Forgot your password?'), findsOneWidget);
    });

    testWidgets('puts its own journal together with it', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.otherDevice(test);
      await tester.pumpApp(test);
      await tester.write(test, 'From here');
      await tester.openSync();
      await tester.tap(_connect);
      await tester.see(
        find.text('There is another journal in your Google Drive'),
      );
      await tester.pumpAndSettle();
      final button = find.widgetWithText(FilledButton, 'Put them together');
      const other = 'Password of the other journal';
      const own = 'Password of this journal';
      await tester.type(other, 'a guess');
      await tester.type(own, testPassword);
      await tester.tap(button);
      await tester.see(
        find.text("That isn't the password of the other journal."),
      );
      await tester.type(other, testPassword);
      await tester.type(own, 'a guess');
      await tester.tap(button);
      await tester.see(
        find.text("That isn't the password of the journal on this device."),
      );
      await tester.type(own, testPassword);
      await tester.tap(button);
      await tester.see(find.text('From the phone'));
      expect(find.text('From here'), findsOneWidget);
      await tester.synced(test);
      expect(test.account.folder.ops, hasLength(2));
    });

    testWidgets('or by the recovery code of the other one', (tester) async {
      final test = await TestVault.withJournal(tester);
      final other = await tester.otherDevice(test);
      await tester.pumpApp(test);
      await tester.write(test, 'From here');
      await tester.openSync();
      await tester.tap(_connect);
      await tester.see(
        find.text('There is another journal in your Google Drive'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forgot the other password?'));
      await tester.pump();
      expect(find.text('Use the other password'), findsOneWidget);
      expect(find.textContaining('If that code was replaced'), findsOneWidget);
      await tester.type('Recovery code', other.recoveryCode.words.join(' '));
      await tester.type('Password of this journal', testPassword);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.see(find.text('From the phone'));
      expect(find.text('From here'), findsOneWidget);
    });

    testWidgets('says why that did not work', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.otherDevice(test);
      await tester.pumpApp(test);
      await tester.write(test, 'From here');
      final found = await tester.finish(test.sync.connect);
      final obstacle = test.file('joining')..createSync();
      await tester.failure(
        () => test.sync.joinWithPassword(
          found!,
          testPassword,
          ownPassword: testPassword,
        ),
      );
      obstacle.deleteSync();
      await tester.see(find.text("Couldn't put your journals together"));
      await tester.see(find.text('From here'));
      expect(test.vault.status, VaultStatus.unlocked);
    });
  });

  group('on the home page', () {
    testWidgets('there is a button for it once it is on', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      expect(find.byTooltip('Sync'), findsNothing);
      await tester.connect(test);
      await tester.pump();
      final requests = test.account.requests..clear();
      await tester.tap(find.byTooltip('Sync'));
      await tester.pump();
      expect(find.text('Syncing…'), findsOneWidget);
      await tester.synced(test);
      expect(requests, ['list']);

      test.account.isOffline = true;
      await tester.tap(find.byTooltip('Sync'));
      await tester.see(
        find.textContaining(
          RegExp(r"^Google Drive can't be reached\. Synced at "),
        ),
      );
      expect(find.byIcon(Icons.sync_problem), findsOneWidget);
      // That passes by itself.
      expect(find.text("Couldn't sync"), findsNothing);
    });

    testWidgets('pulling the list down does the same', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.write(test, 'One');
      await tester.see(find.text('One'));
      Future<void> pull() async {
        await tester.fling(find.text('One'), const Offset(0, 400), 1000);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }

      await pull();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      await tester.connect(test);
      await tester.write(test, 'Two');
      final requests = test.account.requests..clear();
      await pull();
      await tester.until(() => test.account.folder.ops.length == 2);
      expect(requests, ['list', startsWith('write ops.')]);
      await tester.synced(test);
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    });

    testWidgets('a computer has keys for it', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      tester.view.physicalSize = const Size(1100, 800);
      await tester.pumpAndSettle();
      expect(find.text('Sync'), findsNothing);
      await tester.connect(test);
      await tester.pump();
      expect(find.widgetWithText(ListTile, 'Sync'), findsOneWidget);
      expect(find.byTooltip('Sync (⌘R)'), findsOneWidget);
      final requests = test.account.requests..clear();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(find.text('Syncing…'), findsOneWidget);
      await tester.synced(test);
      expect(requests, ['list']);
      await tester.tap(find.widgetWithText(ListTile, 'Sync'));
      await tester.pump();
      await tester.synced(test);
      expect(requests, ['list', 'list']);
    }, variant: _mac);

    testWidgets('someone hears of a wrong clock, once', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.connect(test);
      await tester.runAsync(() async {
        final other = await InstalledApp.joined('The Mac', test.account.folder);
        other.ahead = const Duration(hours: 2);
        await other.write('Later');
        await other.syncNow();
      });
      await tester.finish(test.sync.sync);
      await tester.see(find.text('Check your clocks'));
      expect(
        find.textContaining('The one of The Mac was 2 hours ahead'),
        findsOneWidget,
      );
      expect(find.text('Later'), findsOneWidget);
      await tester.tap(find.text('Check your clocks'));
      await tester.see(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Check your clocks'), findsNothing);
    });

    testWidgets('someone who has to sign in again can do so', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.connect(test);
      test.account.before = (_) =>
          throw const StorageException(StorageProblem.signedOut);
      await tester.finish(test.sync.sync);
      await tester.see(find.text("Couldn't sync"));
      await tester.tap(find.text("Couldn't sync"));
      await tester.see(find.text('Sign in'));
      await tester.pumpAndSettle();
      test.account.before = null;
      await tester.tap(find.text('Sign in'));
      await tester.until(() => test.sync.failure == null);
      await tester.synced(test);
      await tester.pump();
      expect(find.text('Sign in'), findsNothing);
      expect(test.account.asked, 2);
    });

    testWidgets('a damaged file is no secret', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.connect(test);
      final other = (await tester.runAsync(() async {
        final other = await InstalledApp.joined('Mac', test.account.folder);
        await other.write('Something');
        await other.syncNow();
        return other;
      }))!;
      final shared = test.account.folder;
      shared[shared.ops.single].bytes[100] ^= 1;
      await tester.finish(test.sync.sync);
      await tester.see(find.text('Some changes are damaged'));
      expect(find.text('Something'), findsNothing);
      await tester.runAsync(other.sync.sendEverything);
      await tester.finish(test.sync.sync);
      await tester.see(find.text('Something'));
      await tester.pump();
      expect(find.text('Some changes are damaged'), findsNothing);
    });

    testWidgets('nor is a damaged snapshot, and it stays', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      final shared = test.account.folder;
      await tester.runAsync(() async {
        final other = await InstalledApp.withJournal('Mac', shared);
        await other.write('Something');
        await other.syncNow();
        await other.sync.sendEverything();
      });
      shared[shared.snapshots.single].bytes[100] ^= 1;
      final found = await tester.finish(test.sync.connect);
      await tester.finish(
        () => test.sync.joinWithPassword(
          found!,
          testPassword,
          ownPassword: testPassword,
        ),
      );
      await tester.synced(test);
      await tester.finish(test.sync.sync);
      const notice = 'Some changes may be missing';
      await tester.see(find.text(notice));
      expect(find.textContaining('A file from Mac'), findsOneWidget);
      await tester.see(find.text('Something'));
      // The Mac is gone, so what is here has to do.
      await tester.finish(test.sync.sendEverything);
      await tester.pump();
      expect(find.text(notice), findsNothing);
    });
  });

  group('something that only a newer version can read', () {
    /// The app after a sync that has come across that, on another device.
    Future<TestVault> openApp(
      WidgetTester tester, {
      required bool isKeyring,
      bool hasUpdate = false,
      bool isRelease = true,
    }) async {
      final test = await TestVault.withJournal(tester);
      test.isRelease = isRelease;
      await tester.pumpApp(test);
      await tester.connect(test);
      final shared = test.account.folder;
      await tester.runAsync(() async {
        final other = await InstalledApp.joined('The Mac', shared);
        await other.write('Something');
        await other.syncNow();
      });
      if (hasUpdate) shared.putUpdate(test.vault.sealer);
      if (isKeyring) {
        shared['keyring.enc'].bytes = utf8.encode(
          '{"format": "privatium-keyring-v2"}',
        );
      } else {
        shared[shared.ops.last].bytes[4] = 2;
      }
      await tester.finish(test.sync.sync);
      await tester.pumpAndSettle();
      return test;
    }

    for (final (isKeyring, notice) in [
      (true, "Couldn't sync"),
      (false, 'Update Privatium on this device'),
    ]) {
      testWidgets('leads to the update: $notice', (tester) async {
        await openApp(tester, isKeyring: isKeyring, hasUpdate: true);
        await tester.scrollAndTap(find.text(notice));
        await tester.pumpAndSettle();
        expect(find.byType(UpdateScreen), findsOneWidget);
        expect(find.text('Version 1.2.0 is available'), findsOneWidget);
        expect(find.text("What's new"), findsOneWidget);
      });

      testWidgets('or says how to send one: $notice', (tester) async {
        await openApp(tester, isKeyring: isKeyring);
        await tester.scrollAndTap(find.text(notice));
        await tester.pumpAndSettle();
        expect(find.text('Another device has a newer version'), findsOneWidget);
        expect(
          find.textContaining('Settings > Send update on the Mac'),
          findsOneWidget,
        );
        expect(find.text(updateByHand), findsOneWidget);
      });

      testWidgets('so does the page about sync: $notice', (tester) async {
        await openApp(tester, isKeyring: isKeyring);
        await tester.openSync();
        expect(find.text(notice), findsOneWidget);
        await tester.scrollAndTap(find.text('How to update'));
        await tester.pumpAndSettle();
        expect(find.byType(UpdateScreen), findsOneWidget);
      });

      testWidgets('but not in a debug build: $notice', (tester) async {
        await openApp(
          tester,
          isKeyring: isKeyring,
          hasUpdate: true,
          isRelease: false,
        );
        await tester.scrollAndTap(find.text(notice));
        await tester.pumpAndSettle();
        expect(find.byType(UpdateScreen), findsNothing);
        expect(find.text('Sync now'), findsOneWidget);
        expect(find.text(notice), findsOneWidget);
        expect(find.text('How to update'), findsNothing);
      });
    }

    testWidgets('is nothing like what else can be wrong', (tester) async {
      final test = await TestVault.withJournal(tester);
      test.isRelease = true;
      await tester.pumpApp(test);
      await tester.connect(test);
      test.account.folder.putUpdate(test.vault.sealer);
      test.account.before = (_) =>
          throw const StorageException(StorageProblem.full);
      await tester.finish(test.sync.sync);
      await tester.see(find.text("Couldn't sync"));
      await tester.scrollAndTap(find.text("Couldn't sync"));
      await tester.pumpAndSettle();
      expect(find.text('Sync now'), findsOneWidget);
      expect(find.text('How to update'), findsNothing);
    });
  });

  group('what was written last still gets out', () {
    testWidgets('when someone presses Lock', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.connect(test);
      await tester.write(test, 'Something');
      await tester.tap(find.byTooltip('Lock'));
      await tester.until(
        () => test.account.folder.ops.length == 1,
        reason: 'for it to be sent',
        step: Duration.zero,
      );
      await tester.see(find.text('Your journal is locked'));
    });

    testWidgets('when someone quits', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.connect(test);
      await tester.write(test, 'Something');
      await tester.quit(test, step: Duration.zero);
      expect(test.account.folder.ops, hasLength(1));
    });

    testWidgets('but quitting does not wait for long', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.connect(test);
      await tester.write(test, 'Something');
      final never = Completer<void>();
      test.account.wait = () => never.future;
      final vault = await tester.quit(test);
      expect(test.account.folder.ops, isEmpty);
      test.account.wait = null;
      never.complete();
      // It is still there for the next time.
      await tester.runAsync(() async {
        await vault.unlockWithPassword(testPassword);
        expect(await shownIn(vault.database), ['Something: ']);
        await vault.lock();
      });
    });
  });

  testWidgets('large text fits on a small screen', (tester) async {
    final test = await TestVault.withJournal(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpApp(test);
    tester.view.physicalSize = const Size(320, 568);
    await tester.openSync();
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await tester.connect(test);
    final shared = test.account.folder;
    await tester.runAsync(() async {
      final other = await InstalledApp.joined('The other one', shared);
      other.ahead = const Duration(days: 3);
      await other.write('Later');
      await other.syncNow();
      shared[shared.ops.last].bytes[100] ^= 1;
      await other.write('Even later');
      await other.syncNow();
    });
    await tester.finish(test.sync.sync);
    await tester.see(find.text('Some changes are damaged'));
    for (final guideline in [
      androidTapTargetGuideline,
      labeledTapTargetGuideline,
      textContrastGuideline,
    ]) {
      await expectLater(tester, meetsGuideline(guideline));
    }
    // Down to the end of the page.
    await tester.scrollUntilVisible(
      find.text('Stop syncing this device'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Sync'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  testWidgets('nothing of the account is on any page', (tester) async {
    final test = await TestVault.withJournal(tester);
    await tester.pumpApp(test);
    await tester.connect(test);
    await tester.openSync();
    expect(find.textContaining(FakeAccount.secret), findsNothing);
  });
}
