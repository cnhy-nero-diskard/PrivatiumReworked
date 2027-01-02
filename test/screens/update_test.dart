import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/screens/entry_screen.dart';
import 'package:privatium/screens/update_screen.dart';
import 'package:privatium/updates/app_installer.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/updates/changelog.dart';
import 'package:privatium/updates/update_download.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/widgets/action_state.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/page_keys.dart';
import 'package:privatium/widgets/private_text_field.dart';
import 'package:privatium/widgets/status_card.dart';
import 'package:privatium/widgets/update_status.dart';

import '../support/fake_github.dart';
import '../support/import_app.dart';
import '../support/import_files.dart';
import '../support/journal_app.dart';
import '../support/test_vault.dart';
import '../support/updates.dart';

const _mac = TargetPlatformVariant({TargetPlatform.macOS});
const _phoneAndMac = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.macOS,
});

// These are new ones each time, as a finder remembers what it has found.
Finder get _card => find.widgetWithText(Card, 'Later');
Finder get _offer => find.text('Version 1.2.0 is available');
Finder get _ready => find.text('Version 1.2.0 is ready to install');
Finder get _asks =>
    find.textContaining('Android asks whether to install version 1.2');

/// The button, and not the title of the page.
Finder get _update => find.widgetWithText(FilledButton, 'Update');

const _changelog = '''
## 1.1.0

- The app can update itself.

## 1.0.1

- It locks in time.

## 1.0.0

- The first version.
''';

/// What was asked of the screen of the phone.
late List<bool> _screen;

extension on WidgetTester {
  /// The app with an entry in the journal, as a release build that syncs. The
  /// journal was last open in the version called [seen].
  /// It looks for releases on [gitHub], if there is one.
  Future<TestVault> openApp({
    bool isRelease = true,
    String? seen,
    FakeGitHub? gitHub,
    bool syncs = true,
  }) async {
    final test = await TestVault.withJournal(this);
    test
      ..isRelease = isRelease
      ..gitHub = gitHub
      ..changelog = Changelog.parse(_changelog);
    if (seen != null) {
      await finish(() => test.database.writeMeta('update.seen', seen));
    }
    _screen = watchScreen(this);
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
    if (syncs) {
      await finish(test.sync.connect);
      await synced(test);
    }
    if (gitHub != null && test.updater.canLookOnGitHub) {
      await until(
        () => gitHub.opened > 0 && !test.updater.isLooking,
        reason: 'for GitHub',
      );
      await pumpAndSettle();
    }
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

  /// Taps "Update". The download stops after 4,000 bytes, until what this returns
  /// is completed.
  Future<Completer<void>> begin(TestVault test) async {
    final held = Completer<void>();
    test.account.beforePart = (_, at) => at == 4000 ? held.future : null;
    await scrollAndTap(_update);
    await until(() => test.updater.arrived == 4000, reason: 'for half of it');
    await pumpAndSettle();
    return held;
  }

  Future<void> openSettings() async {
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      // Wide enough for the sidebar, which they are in.
      view.physicalSize = const Size(1000, 900);
      await pumpAndSettle();
    }
    // On a Mac, it also names the keys for it.
    await choose(find.byTooltip(RegExp('^Settings')));
  }

  Future<void> openSetting(Finder setting) async {
    await openSettings();
    await scrollUntilVisible(
      setting,
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await choose(setting);
  }

  Future<void> lockAndUnlock(TestVault test) async {
    await finish(test.vault.lock);
    await unlock(test);
  }

  /// Unlocks the journal, and waits until the updater knows of the update.
  Future<void> unlock(TestVault test) async {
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
      expect(find.text('0.0 MB'), findsOneWidget);
      expect(find.byType(EntryTile), findsOneWidget);

      await tester.openSetting(_offer);
      expect(
        find.text(
          'This phone still has version 1.1.0. The new one has 0.0 MB.',
        ),
        findsOneWidget,
      );
      expect(_update, findsOneWidget);
      expect(find.text("What's new"), findsOneWidget);
      expect(find.textContaining('It is quicker.'), findsOneWidget);
      expect(find.textContaining('adb install -r'), findsOneWidget);
      expect(find.textContaining('Never uninstall'), findsOneWidget);
      await tester.choose(find.byType(BackButton));
      await tester.choose(find.byType(BackButton));
      expect(_card, findsOneWidget);
      expect(test.updater.isWanted, isFalse);
    });

    testWidgets('it can wait for a week', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      await tester.choose(find.text('Later'));
      expect(_card, findsNothing);
      await tester.lockAndUnlock(test);
      expect(_card, findsNothing);

      // The settings still have it.
      await tester.openSetting(_offer);
      expect(_update, findsOneWidget);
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
      expect(tester.getSize(_card).height, lessThan(320));
      await tester.openSetting(_offer);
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
    expect(_update, findsNothing);
    expect(test.updater.isWanted, isFalse);
  }, variant: _mac);

  testWidgets('what is not saved comes first, then sync, then the rest', (
    tester,
  ) async {
    final test = await tester.openApp(seen: '1.0.1');
    await tester.send(test);
    await tester.openEntry('An entry');
    await fillDisk(tester, test);
    await tester.enterText(find.byType(EditableText).first, 'Another title');
    await tester.see(find.text('Not saved'));
    await tester.finish(test.vault.lock);
    // The next version again, as an update that was put off is not offered.
    await tester.finish(() async {
      await test.vault.unlockWithRecoveryCode(test.recoveryCode);
      await test.database.writeMeta('update.seen', '1.0.1');
      await test.vault.lock();
    });
    test.account.before = (_) =>
        throw const StorageException(StorageProblem.full);
    await tester.finish(
      () => test.vault.unlockWithRecoveryCode(test.recoveryCode),
    );
    const titles = [
      "Your last changes still aren't saved",
      "Couldn't sync",
      'Privatium is now version 1.1.0',
      'Version 1.2.0 is available',
      'Forgot your password?',
      'Unlock with fingerprint or face?',
    ];
    for (final title in titles) {
      await tester.see(find.text(title, skipOffstage: false));
    }
    await tester.pumpAndSettle();
    final places = [
      for (final title in titles)
        tester.getTopLeft(find.text(title, skipOffstage: false)).dy,
    ];
    expect(places, [...places]..sort());
    // None of them is in front of the page.
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(newEntry, findsOneWidget);

    // Each can be dealt with, and the others stay.
    await tester.scrollAndTap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text(titles[3], skipOffstage: false), findsNothing);
    await tester.scrollAndTap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text(titles[2], skipOffstage: false), findsNothing);
    expect(find.text(titles[0], skipOffstage: false), findsOneWidget);
    await emptyDisk(tester, test);
    await tester.scrollAndTap(find.text(titles[0]));
    await tester.see(find.text('Your last changes are saved now'));
    expect(find.text("Couldn't sync"), findsOneWidget);
  });

  group('after an update', () {
    testWidgets('the home page says once what is new', (tester) async {
      final test = await tester.openApp(seen: '1.0.1');
      final title = find.text('Privatium is now version 1.1.0');
      expect(title, findsOneWidget);
      expect(find.text('• The app can update itself.'), findsOneWidget);
      // It is only one, so there is no need to say which.
      expect(find.text('New in 1.1.0'), findsNothing);
      expect(find.textContaining('It locks in time.'), findsNothing);
      expect(find.byType(EntryTile), findsOneWidget);
      await tester.choose(find.text('OK'));
      expect(title, findsNothing);

      await tester.finish(test.vault.lock);
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      await tester.see(find.byType(EntryTile));
      await tester.synced(test);
      await tester.pumpAndSettle();
      expect(title, findsNothing);
    }, variant: _phoneAndMac);

    testWidgets('it says that for each version that was skipped', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.openApp(seen: '1.0.0');
      for (final text in [
        'New in 1.1.0',
        '• The app can update itself.',
        'New in 1.0.1',
        '• It locks in time.',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantics.dispose();
    });

    testWidgets('a journal that is new to this says nothing', (tester) async {
      await tester.openApp();
      expect(find.textContaining('Privatium is now'), findsNothing);
    });
  });

  group('downloading it', () {
    testWidgets('it says how far it is, and nobody has to wait', (
      tester,
    ) async {
      final test = await tester.openApp();
      await tester.send(test);
      expect(test.updater.isWanted, isFalse);
      final held = await tester.begin(test);
      expect(find.byType(EntryTile), findsNothing);
      expect(find.text('Downloading version 1.2.0'), findsOneWidget);
      expect(find.text('0.0 MB of 0.0 MB'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        4000 / test.updater.update!.size,
      );
      expect(_screen, [true]);

      await tester.choose(find.byType(BackButton));
      expect(_screen, [true, false]);
      expect(find.byType(EntryTile), findsOneWidget);
      expect(find.text('Downloading version 1.2.0'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Later'), findsNothing);
      held.complete();
      await tester.see(_ready);
      await tester.pumpAndSettle();
      expect(_card, findsOneWidget);
      await tester.choose(find.text('Show'));
      expect(find.byType(BackButton), findsOneWidget);
      expect(_ready, findsOneWidget);
      expect(_screen, [true, false]);
      expect(test.installer.calls, isEmpty);
    });

    testWidgets('Android has to allow it first', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      test.installer.allows = false;
      await tester.choose(_update);
      expect(_offer, findsOneWidget);
      expect(find.textContaining('still asks before each one'), findsOneWidget);
      expect(_update, findsNothing);
      expect(test.installer.calls, isEmpty);

      // They come back without having done that.
      final setting = find.text('Open the setting');
      await tester.choose(setting);
      await tester.see(_update);
      expect(setting, findsNothing);
      expect(test.installer.calls, ['ask']);

      test.installer.inSetting = () => test.installer.allows = true;
      await tester.choose(_update);
      await tester.tap(setting);
      await tester.until(() => test.ended, reason: 'for the install');
      expect(test.installer.calls, ['ask', 'ask', 'prepare 5', 'commit 1']);
    });

    testWidgets('what is open is saved before the app may end', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      test.installer.allows = false;
      await tester.openEntry('An entry');
      await tester.enterText(find.byType(EditableText).first, 'Another title');
      final page = tester.element(find.byType(EntryScreen));
      openPage(page, UpdateScreen(updater: test.updater));
      await tester.pumpAndSettle();
      await tester.choose(_update);
      final title = Completer<String?>();
      test.installer.inSetting = () async {
        title.complete((await test.journal.readEntry('one'))?.content.title);
      };
      await tester.tap(find.text('Open the setting'));
      expect(await tester.finish(() => title.future), 'Another title');
    });

    testWidgets('it can be cancelled', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      await tester.begin(test);
      await tester.tap(find.text('Cancel'));
      await tester.see(_update);
      await tester.pumpAndSettle();
      expect(_offer, findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      expect(find.byType(ProblemText), findsNothing);
      expect(_screen, [true, false]);
    });

    testWidgets('without a connection, it can be tried again', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      test.account.beforePart = (_, at) => test.account.isOffline = at == 4000;
      await tester.tap(_update);
      await tester.see(find.textContaining("Google Drive can't be reached"));
      await tester.pumpAndSettle();
      expect(find.text("Version 1.2.0 isn't all here yet"), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(_screen, [true, false]);

      test.account
        ..beforePart = null
        ..isOffline = false;
      await tester.tap(find.text('Try again'));
      await tester.until(() => test.ended, reason: 'for the install');
      expect(test.account.requests.where((it) => it.startsWith('download')), [
        endsWith(' from 0'),
        endsWith(' from 4000'),
      ]);
    });

    testWidgets('what is left of it can go on later, or not', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      // The journal locks, and then there is no connection for a while.
      await tester.begin(test);
      test.account.isOffline = true;
      await tester.lockAndUnlock(test);
      test.account.beforePart = null;
      const incomplete = "Version 1.2.0 isn't all here yet";
      expect(
        find.descendant(of: _card, matching: find.text(incomplete)),
        findsOneWidget,
      );
      await tester.choose(find.text('Show'));
      Status status() =>
          tester.widget<StatusCard>(find.byType(StatusCard)).status;
      expect(find.text(incomplete), findsOneWidget);
      expect(find.textContaining('What has arrived is kept'), findsOneWidget);
      expect(status(), Status.idle);
      expect(find.text('Cancel'), findsOneWidget);
      expect(_update, findsNothing);

      await tester.tap(find.text('Resume'));
      await tester.see(find.textContaining("Google Drive can't be reached"));
      await tester.pumpAndSettle();
      expect(status(), Status.failed);
      expect(find.text(incomplete), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.see(_update);
      await tester.pumpAndSettle();
      expect(status(), Status.idle);
      expect(_offer, findsOneWidget);
      expect(find.text('Resume'), findsNothing);
      expect(test.updater.isWanted, isFalse);
      expect(test.installer.calls, isEmpty);
    });

    testWidgets('it does not begin if this Android is too old', (tester) async {
      final test = await tester.openApp();
      test.account.folder.putUpdate(test.vault.sealer, android: 37);
      await tester.finish(test.sync.sync);
      await tester.pumpAndSettle();
      await tester.scrollAndTap(_update);
      await tester.see(find.textContaining('needs a newer Android'));
      await tester.pumpAndSettle();
      expect(_offer, findsOneWidget);
      expect(find.text('Open the setting'), findsNothing);
      expect(
        test.account.requests.where((it) => it.startsWith('download')),
        isEmpty,
      );
    });

    testWidgets('something else than what was sent is no update', (
      tester,
    ) async {
      final test = await tester.openApp();
      await tester.send(test);
      test.account.folder['update.000000000005.apk'].bytes[100] ^= 1;
      await tester.tap(_update);
      await tester.see(find.textContaining("isn't the update that was sent"));
      await tester.pumpAndSettle();
      expect(_offer, findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
    });

    test('a full storage is what it says', () {
      expect(
        updateProblem(const FileSystemException('No space left on device')),
        contains('storage may be full'),
      );
    });
  });

  group('installing it', () {
    /// On the home page, with all of the update on this phone.
    Future<TestVault> openReady(WidgetTester tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      await tester.finish(test.updater.download);
      await tester.pumpAndSettle();
      expect(find.descendant(of: _card, matching: _ready), findsOneWidget);
      return test;
    }

    /// Changes the title of the entry, and stays on its page.
    Future<void> write(WidgetTester tester) async {
      await tester.openEntry('An entry');
      await tester.enterText(find.byType(EditableText).first, 'Another title');
    }

    testWidgets('it goes on by itself while someone is watching', (
      tester,
    ) async {
      final test = await tester.openApp();
      await tester.send(test);
      var isClosed = false;
      unawaited(test.database.closed.then((_) => isClosed = true));
      bool? wasClosed;
      test.installer.onCommit = () {
        wasClosed = isClosed;
      };
      await tester.tap(_update);
      await tester.until(() => wasClosed != null, reason: 'for the install');
      expect(wasClosed, isTrue);
      expect(test.installer.calls, ['prepare 5', 'commit 1']);
      expect(test.vault.status, VaultStatus.locked);
      await tester.see(find.text('Your journal is locked'));
    });

    testWidgets('it waits for a tap if they have left the page', (
      tester,
    ) async {
      final test = await tester.openApp();
      await tester.send(test);
      final held = await tester.begin(test);
      await tester.choose(find.byType(BackButton));
      held.complete();
      await tester.see(_ready);
      await tester.wait(const Duration(seconds: 1));
      expect(test.installer.calls, isEmpty);
      expect(test.vault.status, VaultStatus.unlocked);

      await tester.choose(find.text('Show'));
      await tester.tap(find.text('Install'));
      await tester.until(() => test.ended, reason: 'for the install');
      expect(test.installer.calls, ['prepare 5', 'commit 1']);
    });

    testWidgets('it waits for a tap if they have left the app', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      final held = await tester.begin(test);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      held.complete();
      // It is ready a moment before the download has ended.
      await tester.until(
        () => test.updater.isReady && !test.updater.isDownloading,
        reason: 'for all of it',
      );
      await tester.wait(const Duration(seconds: 1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.wait(const Duration(seconds: 1));
      expect(test.installer.calls, isEmpty);
      expect(find.text('Install'), findsOneWidget);
    });

    testWidgets('an open entry is saved and sent first', (tester) async {
      final test = await openReady(tester);
      final sent = test.account.folder.ops.length;
      await write(tester);
      final (:holding, :release) = test.holdStorage();
      unawaited(test.updater.install());
      await tester.see(find.text('Saving and locking your journal…'));
      expect(find.byType(EntryScreen), findsNothing);
      // Whoever wants to lock it now gets that anyway.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(test.installer.calls, ['prepare 5']);
      release();
      await tester.finish(() => holding, step: Duration.zero);

      final left = await tester.left(test, step: Duration.zero);
      expect(test.installer.calls, ['prepare 5', 'commit 1']);
      expect(test.account.folder.ops.length, greaterThan(sent));
      await tester.runAsync(() async {
        await left.unlockWithPassword(testPassword);
        final entry = await Journal(left.database).readEntry('one');
        expect(entry!.content.title, 'Another title');
        await left.lock();
      });
    });

    testWidgets('it does not wait long for what is being sent', (tester) async {
      final test = await openReady(tester);
      await write(tester);
      test.account.wait = () => Completer<void>().future;
      unawaited(test.updater.install());
      await tester.until(() => test.ended, reason: 'for the install');
    });

    testWidgets('nothing is, if an entry cannot be saved', (tester) async {
      final test = await openReady(tester);
      await write(tester);
      await fillDisk(tester, test);
      await tester.finish(test.updater.install);
      await tester.pumpAndSettle();
      expect(test.installer.calls, ['prepare 5', 'give up']);
      expect(test.vault.status, VaultStatus.unlocked);
      expect(find.text('Another title'), findsOneWidget);
      expect(find.text('Not saved'), findsOneWidget);

      openPage(
        tester.element(find.byType(EntryScreen)),
        UpdateScreen(updater: test.updater),
      );
      await tester.pumpAndSettle();
      expect(_ready, findsOneWidget);
      expect(
        find.textContaining("that is open can't be saved"),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('nothing is, until an entry and a note in front of it are '
        'saved', (tester) async {
      final test = await openReady(tester);
      await write(tester);
      await tester.choose(newNote);
      await tester.writeTitle('Buy stamps');
      await fillDisk(tester, test, alsoForNew: true);
      await tester.finish(test.updater.install);
      await tester.pumpAndSettle();
      expect(test.installer.calls, ['prepare 5', 'give up']);
      expect(test.vault.status, VaultStatus.unlocked);
      expect(find.byType(EntryScreen), findsNWidgets(2));
      expect(find.text('Buy stamps'), findsOneWidget);
      expect(find.text('Not saved'), findsNWidgets(2));

      await emptyDisk(tester, test);
      unawaited(test.updater.install());
      final left = await tester.left(test);
      expect(test.installer.calls.last, startsWith('commit'));
      final titles = await tester.runAsync(() async {
        await left.unlockWithPassword(testPassword);
        final rows = await left.database.select(left.database.entries).get();
        await left.lock();
        return [for (final row in rows) row.title];
      });
      expect(titles, unorderedEquals(['Another title', 'Buy stamps']));
    });

    testWidgets('it stays locked for who has pressed the keys', (tester) async {
      final test = await openReady(tester);
      await write(tester);
      await fillDisk(tester, test);
      unawaited(test.updater.install());
      await tester.see(find.text('Saving and locking your journal…'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      var wasSeen = false;
      await tester.until(() {
        wasSeen |= find.byType(EntryScreen).evaluate().isNotEmpty;
        return test.installer.calls.contains('give up');
      }, reason: 'for the install to fail');
      // As without an install, which asks whether to lock without saving.
      await tester.see(find.text('Lock without saving?'));
      await tester.pumpAndSettle();
      expect(find.byType(EntryScreen), findsNothing);
      expect(wasSeen, isFalse);
      await tester.tap(find.text('Lock'));
      await tester.see(find.text('Your journal is locked'));
      expect(test.installer.calls, ['prepare 5', 'give up']);
    });

    testWidgets('nothing is, if changes are only in memory', (tester) async {
      final test = await openReady(tester);
      await write(tester);
      await fillDisk(tester, test);
      await tester.finish(test.vault.lock);
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      final notice = find.text("Your last changes still aren't saved");
      await tester.see(notice);
      // Now they can't even be kept in a file.
      Future<void> allow(String mode) =>
          Process.run('chmod', [mode, test.folder.path]);
      await tester.finish(() => allow('555'));
      addTearDown(() => allow('755'));
      await tester.tap(notice);
      await tester.see(find.textContaining('Leave the app open'));
      await tester.until(() => test.updater.isReady, reason: 'for the update');
      await tester.synced(test);
      await tester.finish(test.updater.install);
      expect(test.installer.calls, ['prepare 5', 'give up']);
      expect(test.vault.status, VaultStatus.unlocked);
      await tester.pumpAndSettle();
      await tester.choose(find.text('Show'));
      expect(find.textContaining('and would be lost'), findsOneWidget);
      await tester.choose(find.byType(BackButton));

      await tester.finish(() => allow('755'));
      await tester.finish(
        () => test.database.customStatement('DROP TRIGGER full'),
      );
      await tester.tap(notice);
      await tester.see(find.text('Your last changes are saved now'));
      unawaited(test.updater.install());
      await tester.until(() => test.ended, reason: 'for the install');
    });

    testWidgets('nothing is, if the journal does not close', (tester) async {
      final test = await openReady(tester);
      final (:holding, :release) = test.holdStorage();
      await tester.finish(test.updater.install);
      expect(test.installer.calls, ['prepare 5', 'give up']);
      expect(test.vault.status, VaultStatus.locked);
      expect(
        test.updater.problem,
        isA<NotInstalled>().having(
          (it) => it.problem,
          'problem',
          InstallProblem.notClosed,
        ),
      );
      await tester.see(find.text('Your journal is locked'));
      release();
      await tester.finish(() => holding);
    });

    testWidgets('nothing is, if it locks by itself meanwhile', (tester) async {
      final test = await openReady(tester);
      await write(tester);
      final (:holding, :release) = test.holdStorage();
      unawaited(test.updater.install());
      await tester.see(find.text('Saving and locking your journal…'));
      final locking = test.vault.lock();
      release();
      await tester.finish(() => Future.wait([holding, locking]));
      await tester.until(
        () => test.updater.installing == null,
        reason: 'for the update to be given up',
      );
      expect(test.installer.calls, ['prepare 5', 'give up']);
      await tester.see(find.text('Your journal is locked'));
      // What was being written is still there.
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      await tester.see(find.text('Another title'));
    });

    /// Locks the journal for the install, after which it is up to Android.
    Future<TestVault> openAsking(WidgetTester tester) async {
      final test = await openReady(tester);
      await tester.finish(test.updater.install);
      expect(test.installer.calls, ['prepare 5', 'commit 1']);
      await tester.see(_asks);
      test.installer.calls.clear();
      test.account.requests.clear();
      return test;
    }

    for (final (problem, words, byHand) in const [
      (InstallProblem.unverified, 'registered with Google', true),
      (InstallProblem.cancelled, 'You can try again at any time.', false),
      (InstallProblem.blocked, 'Play Protect', true),
      (InstallProblem.noSpace, 'too little space on this phone', false),
      (InstallProblem.systemTooOld, 'needs a newer Android', false),
      (InstallProblem.other, 'It says: INSTALL_FAILED_X', true),
    ]) {
      testWidgets('it says so if Android answers ${problem.name}', (
        tester,
      ) async {
        final test = await openAsking(tester);
        test.installer.refuse(problem, message: 'INSTALL_FAILED_X');
        final why = find.textContaining(words);
        await tester.see(why);
        expect(_asks, findsNothing);
        final hand = find.textContaining('adb install -r');
        expect(hand, byHand ? findsOneWidget : findsNothing);

        // Nothing starts by itself after that.
        await tester.unlock(test);
        expect(find.descendant(of: _card, matching: _ready), findsOneWidget);
        expect(test.installer.calls, isEmpty);
        expect(test.vault.status, VaultStatus.unlocked);

        // It is still there for who looks for it, and the way by hand always is.
        await tester.choose(find.text('Show'));
        expect(why, findsOneWidget);
        expect(hand, findsOneWidget);
        await tester.tap(find.text('Try again'));
        await tester.see(_asks);
        expect(test.installer.calls, ['prepare 5', 'commit 2']);
        expect(
          test.account.requests.where((it) => it.startsWith('download')),
          isEmpty,
        );
      });
    }

    testWidgets('what went wrong is only said once', (tester) async {
      final test = await openAsking(tester);
      test.installer.refuse(InstallProblem.cancelled);
      await tester.see(find.byType(ProblemText));
      await tester.unlock(test);
      await tester.finish(test.vault.lock);
      await tester.see(find.text('Your journal is locked'));
      expect(find.byType(ProblemText), findsNothing);
      expect(_asks, findsNothing);
    });

    // The Mac doesn't send another file with the same number.
    for (final (problem, words, isOtherFile) in const [
      (InstallProblem.otherApp, "isn't Privatium", true),
      (InstallProblem.otherBuild, "isn't a newer version", true),
      (
        InstallProblem.otherKey,
        'Never uninstall Privatium to install it',
        true,
      ),
      (InstallProblem.unreadable, "can't read this update", true),
      (InstallProblem.gone, "isn't on this phone any more", false),
      (InstallProblem.noSpace, 'too little space on this phone', false),
    ]) {
      testWidgets('the journal stays open if the APK is ${problem.name}', (
        tester,
      ) async {
        final test = await openReady(tester);
        test.installer.onPrepare = (_) => throw NotInstalled(problem);
        test.account.requests.clear();
        await tester.choose(find.text('Show'));
        await tester.tap(find.text('Install'));
        await tester.see(find.textContaining(words));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('a higher build number'),
          isOtherFile ? findsOneWidget : findsNothing,
        );
        expect(test.vault.status, VaultStatus.unlocked);
        expect(test.installer.calls, ['prepare 5']);

        // Another try only makes sense with another APK, if it is about that.
        final isKept = problem == InstallProblem.noSpace;
        expect(isKept ? _ready : _offer, findsOneWidget);
        test.installer.onPrepare = null;
        await tester.tap(find.text('Try again'));
        await tester.until(() => test.ended, reason: 'for the install');
        expect(
          test.account.requests.where((it) => it.startsWith('download')),
          hasLength(isKept ? 0 : 1),
        );
      });
    }

    testWidgets('unlocking takes it back, whatever Android says later', (
      tester,
    ) async {
      final test = await openAsking(tester);
      await tester.unlock(test);
      expect(test.installer.calls, ['give up']);
      expect(find.descendant(of: _card, matching: _ready), findsOneWidget);
      test.installer.refuse(InstallProblem.cancelled);
      await tester.choose(find.text('Show'));
      expect(find.byType(ProblemText), findsNothing);

      // Also when Android has the next one by then.
      await tester.tap(find.text('Install'));
      await tester.see(_asks);
      test.installer.refuse(InstallProblem.cancelled, id: 1);
      await tester.pump();
      expect(_asks, findsOneWidget);
      test.installer.refuse(InstallProblem.cancelled);
      await tester.see(find.byType(ProblemText));
    });

    testWidgets('Android has to allow it still', (tester) async {
      final test = await openReady(tester);
      test.installer.allows = false;
      await tester.choose(find.text('Show'));
      await tester.choose(find.text('Install'));
      expect(test.installer.calls, isEmpty);
      expect(test.vault.status, VaultStatus.unlocked);
      test.installer.inSetting = () => test.installer.allows = true;
      await tester.tap(find.text('Open the setting'));
      await tester.until(() => test.ended, reason: 'for the install');
      expect(test.installer.calls, ['ask', 'prepare 5', 'commit 1']);
    });
  });

  group('sending one', () {
    late FakeFilePicker picker;
    // New ones each time, as they keep what they have found.
    Finder send() => find.text('Send to my other devices');
    Finder sent() =>
        find.text('Version 1.2.0 (5) is there for your other devices');

    /// The page for it, in the settings of a Mac.
    Future<TestVault> open(WidgetTester tester) async {
      final test = await tester.openApp();
      picker = FakeFilePicker(tester);
      await tester.openSetting(find.text('Send update'));
      return test;
    }

    Future<void> choose(WidgetTester tester, Uint8List? file) async {
      picker.chosen = file == null ? null : FakeFile(file);
      await tester.choose(find.text('Choose an APK'));
    }

    Iterable<String> updates(TestVault test) =>
        test.account.folder.names.where((name) => name.startsWith('update.'));

    testWidgets('it is shown first, and there in the end', (tester) async {
      final test = await open(tester);
      final folder = test.account.folder;
      await choose(tester, null);
      expect(find.textContaining('before you have seen'), findsOneWidget);
      final apk = apkOf(news: '- Entries can have a photo.');
      await choose(tester, apk);
      expect(find.text('Version 1.2.0 (5)'), findsOneWidget);
      expect(find.text(sizeText(apk.length)), findsOneWidget);
      expect(find.text('• Entries can have a photo.'), findsOneWidget);
      expect(updates(test), isEmpty);

      await tester.tap(send());
      await tester.see(sent());
      expect(updates(test), ['update.000000000005.apk', 'update.enc']);
      expect(folder['update.000000000005.apk'].bytes, apk);
      expect(
        find.textContaining('This Mac still has version 1.1.0. Quit Privatium'),
        findsOneWidget,
      );
      expect(send(), findsNothing);

      // It has heard of it itself by now.
      await tester.until(() => test.updater.update != null, reason: 'for it');
      await tester.synced(test);
      await tester.choose(find.byType(BackButton));
      expect(_offer, findsOneWidget);
      expect(picker.isOpen, isFalse);
    }, variant: _mac);

    testWidgets('someone can change their mind', (tester) async {
      final test = await open(tester);
      await choose(tester, apkOf());
      final held = Completer<void>();
      test.account.beforePart = (_, at) {
        if (at == 5000) test.account.wait = () => held.future;
      };
      await tester.tap(send());
      await tester.see(find.text('Sent 0.0 MB of 0.0 MB'));
      expect(
        tester.widget<StatusCard>(find.byType(StatusCard)).status,
        Status.working,
      );
      // Nobody leaves by mistake.
      await tester.tap(find.byType(BackButton));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Cancel'));
      await tester.see(send());
      expect(find.byType(ProblemText), findsNothing);
      expect(updates(test), isEmpty);

      test.account
        ..beforePart = null
        ..wait = null;
      await tester.tap(send());
      await tester.see(sent());
      expect(updates(test), hasLength(2));
    }, variant: _mac);

    testWidgets('a lost connection takes another try', (tester) async {
      final test = await open(tester);
      await choose(tester, apkOf());
      test.account.beforePart = (_, at) => test.account.isOffline = at == 5000;
      await tester.tap(send());
      await tester.see(find.textContaining("Google Drive can't be reached"));
      expect(
        tester.widget<StatusCard>(find.byType(StatusCard)).status,
        Status.failed,
      );
      expect(updates(test), isEmpty);
      test.account
        ..beforePart = null
        ..isOffline = false;
      await tester.tap(send());
      await tester.see(sent());
    }, variant: _mac);

    testWidgets('the journal can lock in the middle of it', (tester) async {
      final test = await open(tester);
      await choose(tester, apkOf());
      final held = Completer<void>();
      test.account.beforePart = (_, at) {
        if (at == 5000) test.account.wait = () => held.future;
      };
      await tester.tap(send());
      await tester.see(find.textContaining('Sent '));
      await tester.finish(test.vault.lock);
      await tester.pumpAndSettle();
      expect(find.textContaining('Sent '), findsNothing);
      expect(updates(test), isEmpty);
      expect(picker.isOpen, isFalse);
    }, variant: _mac);

    testWidgets('only a newer version of this app will do', (tester) async {
      final test = await tester.openApp();
      await tester.send(test);
      final before = [...updates(test)];
      picker = FakeFilePicker(tester);
      await tester.openSetting(find.text('Send update'));

      await choose(tester, zipOf({'A picture.png': Uint8List(10)}));
      expect(find.text("This file isn't an app for Android."), findsOneWidget);
      await choose(tester, apkOf(isDebug: true));
      expect(
        find.textContaining("isn't the app that has your real journal"),
        findsOneWidget,
      );
      expect(send(), findsNothing);

      await choose(tester, apkOf(version: '1.1.0', build: 4));
      await tester.tap(send());
      await tester.see(
        find.textContaining('Version 1.2.0 (5) was the last one'),
      );
      expect(send(), findsNothing);
      expect(updates(test), before);
      await choose(tester, apkOf(version: '1.3.0', build: 6));
      expect(find.byType(ProblemText), findsNothing);
      await tester.tap(send());
      await tester.see(find.textContaining('Version 1.3.0 (6) is there'));
    }, variant: _mac);

    testWidgets('the same file goes again if it has to', (tester) async {
      final test = await open(tester);
      final folder = test.account.folder;
      final apk = apkOf();
      folder.putUpdate(test.vault.sealer, apk: apk);
      await choose(tester, apk);
      await tester.tap(send());
      await tester.see(
        find.textContaining('Version 1.2.0 (5) is there for your other '),
      );
      expect(find.textContaining('the same as this file'), findsOneWidget);
      expect(send(), findsNothing);

      folder['update.000000000005.apk'].bytes = Uint8List(10);
      await choose(tester, apk);
      await tester.tap(send());
      await tester.see(sent());
      expect(folder['update.000000000005.apk'].bytes, apk);
    }, variant: _mac);

    testWidgets('another journal in the folder gets none', (tester) async {
      final test = await open(tester);
      final keyring = test.account.folder['keyring.enc'];
      keyring.bytes = utf8.encode(
        jsonEncode({
          ...jsonDecode(utf8.decode(keyring.bytes)) as Map<String, Object?>,
          'key_id': base64Encode(Uint8List(16)),
        }),
      );
      await choose(tester, apkOf());
      await tester.tap(send());
      await tester.see(find.textContaining('so nothing was sent'));
      expect(find.textContaining('go to Settings > Sync'), findsOneWidget);
      expect(updates(test), isEmpty);
    }, variant: _mac);

    testWidgets('it has to stay the file that was shown', (tester) async {
      final test = await open(tester);
      final apk = apkOf();
      await choose(tester, apk);
      test.account.beforePart = (_, at) {
        if (at == 5000) apk.last ^= 1;
      };
      await tester.tap(send());
      await tester.see(find.textContaining("isn't the file that you had"));
      expect(updates(test), isNot(contains('update.enc')));
      expect(find.text('Choose an APK'), findsOneWidget);
    }, variant: _mac);

    testWidgets('there is no way without sync', (tester) async {
      final test = await open(tester);
      await tester.finish(test.sync.turnOff);
      await tester.pumpAndSettle();
      expect(find.textContaining('through sync, which is off'), findsOneWidget);
      expect(find.text('Choose an APK'), findsNothing);
    }, variant: _mac);

    for (final (which, isRelease, variant)
        in <(String, bool, TestVariant<Object?>)>[
          ('a phone', true, const DefaultTestVariant()),
          ('a debug build', false, _mac),
        ]) {
      testWidgets('is not for $which', (tester) async {
        await tester.openApp(isRelease: isRelease);
        await tester.openSettings();
        await tester.scrollUntilVisible(
          find.text('Version 1.1.0 (4)'),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -1000));
        await tester.pumpAndSettle();
        expect(find.text('Import'), findsOneWidget);
        expect(find.text('Send update'), findsNothing);
      }, variant: variant);
    }
  });

  group('its page', () {
    Future<void> open(WidgetTester tester) =>
        tester.openSetting(find.text('Version 1.1.0 (4)'));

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
      expect(find.textContaining('updates, as sync is off'), findsOneWidget);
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
      await tester.begin(test);
      await check();
      await tester.scrollAndTap(find.text('Cancel'));
      await tester.see(_update);
      await tester.pumpAndSettle();
      await check();
      await tester.ensureVisible(find.text(updateByHand));
      await tester.pumpAndSettle();
      await check();

      test.account.beforePart = null;
      test.installer.allows = false;
      await tester.scrollAndTap(_update);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Open the setting'));
      await tester.pumpAndSettle();
      await check();
      test.installer
        ..allows = true
        ..onPrepare = (_) => throw const NotInstalled(InstallProblem.noSpace);
      await tester.finish(test.updater.download);
      await tester.see(find.text('Try again'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Try again'));
      await tester.pumpAndSettle();
      await check();
      test.installer.onPrepare = null;
      await tester.tap(find.text('Try again'));
      await tester.see(_asks);
      await tester.pumpAndSettle();
      await check();
      test.installer.refuse(InstallProblem.unverified);
      await tester.see(find.byType(ProblemText));
      await tester.pumpAndSettle();
      await check();
    });
  });

  group('with GitHub, its page', () {
    late FakeGitHub gitHub;

    setUp(() => gitHub = FakeGitHub());

    Future<void> open(WidgetTester tester) =>
        tester.openSetting(find.text('Version 1.1.0 (4)'));
    final theSwitch = find.widgetWithText(
      SwitchListTile,
      'Look for updates on GitHub',
    );
    final checkNow = find.widgetWithText(FilledButton, 'Check now');

    /// Presses "Check now", and waits for what comes of it.
    Future<void> check(WidgetTester tester, TestVault test) async {
      await tester.scrollAndTap(checkNow);
      await tester.until(() => !test.updater.isLooking, reason: 'for GitHub');
      await tester.pumpAndSettle();
    }

    testWidgets('leads to a release that nobody has sent', (tester) async {
      gitHub.release(news: '- Entries can have a photo.');
      final test = await tester.openApp(gitHub: gitHub, syncs: false);
      expect(find.descendant(of: _card, matching: _offer), findsOneWidget);
      expect(find.text('• Entries can have a photo.'), findsOneWidget);
      await tester.openSetting(_offer);
      expect(_offer, findsOneWidget);
      expect(gitHub.asksForApk, isEmpty);

      test.installer.onPrepare = (_) =>
          throw const NotInstalled(InstallProblem.otherKey);
      await tester.scrollAndTap(_update);
      await tester.see(find.textContaining('Never uninstall Privatium to'));
      await tester.pumpAndSettle();
      expect(find.textContaining('from the Mac.'), findsNothing);
      expect(test.installer.calls, ['prepare 5']);
      expect(test.vault.status, VaultStatus.unlocked);

      test.installer.onPrepare = null;
      await tester.scrollAndTap(find.text('Try again'));
      await tester.until(() => test.ended, reason: 'for the install');
      expect(test.installer.calls.last, startsWith('commit'));
    });

    testWidgets('looks at once, and says what came of it', (tester) async {
      gitHub.release(version: '1.1.0', build: 4);
      final test = await tester.openApp(gitHub: gitHub, syncs: false);
      await open(tester);
      expect(find.text('Up to date'), findsOneWidget);
      expect(find.textContaining('Last looked at '), findsOneWidget);

      // While it looks, it says so, and can't be asked twice.
      final held = Completer<void>();
      gitHub.beforePart = (_) => held.future;
      await tester.scrollAndTap(checkNow);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Looking for updates'), findsOneWidget);
      expect(find.text('Looking on GitHub'), findsOneWidget);
      expect(find.text('Up to date'), findsNothing);
      expect(checkNow, findsNothing);
      held.complete();
      gitHub.beforePart = null;
      await tester.until(() => !test.updater.isLooking, reason: 'for GitHub');
      await tester.pumpAndSettle();
      expect(find.text('Up to date'), findsOneWidget);

      gitHub.release();
      await check(tester, test);
      expect(_offer, findsOneWidget);
      expect(checkNow, findsOneWidget);

      // Also if there is one already.
      gitHub.release(version: '1.3.0', build: 6);
      await check(tester, test);
      expect(find.text('Version 1.3.0 is available'), findsOneWidget);
    });

    testWidgets('is never up to date without an answer', (tester) async {
      gitHub.isOffline = true;
      final test = await tester.openApp(gitHub: gitHub, syncs: false);
      await tester.openSettings();
      await tester.see(
        find.text('No answer from GitHub yet', skipOffstage: false),
      );
      await tester.choose(find.byType(BackButton));
      await open(tester);
      expect(find.text('No answer from GitHub yet'), findsOneWidget);
      expect(find.byType(ProblemText), findsNothing);
      for (final (change, says) in [
        (() {}, "GitHub can't be reached right now"),
        (() => gitHub.isOffline = false, "didn't say which version"),
        (() => gitHub.say('nonsense'), "didn't say which version"),
      ]) {
        change();
        await check(tester, test);
        expect(find.textContaining(says), findsOneWidget);
        expect(find.text('Up to date'), findsNothing);
      }

      gitHub.release(version: '1.1.0', build: 4);
      await check(tester, test);
      expect(find.text('Up to date'), findsOneWidget);
      expect(find.byType(ProblemText), findsNothing);
    });

    testWidgets('can turn it off, and then says so', (tester) async {
      gitHub.release();
      final test = await tester.openApp(gitHub: gitHub, syncs: false);
      await open(tester);
      expect(tester.widget<SwitchListTile>(theSwitch).value, isTrue);
      expect(find.textContaining('IP address'), findsOneWidget);
      await tester.scrollAndTap(theSwitch);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(theSwitch).value, isFalse);
      expect(_offer, findsNothing);
      expect(_update, findsNothing);
      expect(checkNow, findsNothing);
      expect(find.text('Not looking for updates'), findsOneWidget);
      expect(find.text('Up to date'), findsNothing);

      final asked = gitHub.requests.length;
      await tester.finish(test.vault.lock);
      test.ahead = const Duration(days: 2);
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      await tester.see(find.byType(EntryTile));
      await tester.wait(const Duration(seconds: 1));
      expect(_card, findsNothing);
      expect(gitHub.requests, hasLength(asked));

      await open(tester);
      await tester.until(() => test.updater.isRead, reason: 'for the journal');
      await tester.pump();
      await tester.scrollAndTap(theSwitch);
      await tester.see(_offer);
      await tester.until(
        () => gitHub.requests.length > asked && !test.updater.isLooking,
        reason: 'for GitHub',
      );
    });

    testWidgets('can not change that before the journal says what it is', (
      tester,
    ) async {
      gitHub.release(version: '1.1.0', build: 4);
      final test = await tester.openApp(gitHub: gitHub, syncs: false);
      await open(tester);
      await tester.finish(test.vault.lock);
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      // Everything else that wants to read has to wait for this.
      final held = Completer<void>();
      final holding = test.database.transaction(() => held.future);
      await tester.pumpAndSettle();
      await open(tester);
      expect(test.updater.isRead, isFalse);
      expect(tester.widget<SwitchListTile>(theSwitch).onChanged, isNull);

      held.complete();
      await tester.finish(() => holding);
      await tester.until(() => test.updater.isRead, reason: 'for the journal');
      await tester.pump();
      expect(tester.widget<SwitchListTile>(theSwitch).value, isTrue);
      expect(tester.widget<SwitchListTile>(theSwitch).onChanged, isNotNull);
    });

    testWidgets('says if the journal can not keep that', (tester) async {
      final test = await tester.openApp(gitHub: gitHub, syncs: false);
      await open(tester);
      await tester.finish(
        () => test.database.customStatement(
          'CREATE TRIGGER full BEFORE INSERT ON meta '
          "BEGIN SELECT RAISE(FAIL, 'full'); END",
        ),
      );
      await tester.scrollAndTap(theSwitch);
      await tester.see(find.textContaining("isn't kept for the next time"));
      expect(test.updater.looksOnGitHub, isFalse);
    });

    testWidgets('only exists on a phone', (tester) async {
      gitHub.release();
      await tester.openApp(gitHub: gitHub);
      await open(tester);
      expect(find.text('Up to date'), findsOneWidget);
      expect(find.textContaining('GitHub'), findsNothing);
      expect(theSwitch, findsNothing);
      expect(checkNow, findsNothing);
      expect(gitHub.requests, isEmpty);
    }, variant: _mac);

    testWidgets('and not in a debug build', (tester) async {
      gitHub.release();
      final test = await tester.openApp(gitHub: gitHub, isRelease: false);
      await tester.wait(const Duration(seconds: 1));
      expect(test.updater.canLookOnGitHub, isFalse);
      expect(gitHub.requests, isEmpty);
    });

    testWidgets('fits on a small screen with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      gitHub.release(version: '1.1.0', build: 4);
      final test = await tester.openApp(gitHub: gitHub, syncs: false);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      await open(tester);

      Future<void> meetsGuidelines(Finder part) async {
        await tester.ensureVisible(part);
        await tester.pumpAndSettle();
        for (final guideline in [
          androidTapTargetGuideline,
          labeledTapTargetGuideline,
          textContrastGuideline,
        ]) {
          await expectLater(tester, meetsGuideline(guideline));
        }
      }

      await meetsGuidelines(find.text('Up to date'));
      await meetsGuidelines(checkNow);
      await meetsGuidelines(find.text(updateByHand));
      gitHub.isOffline = true;
      await check(tester, test);
      await meetsGuidelines(find.byType(ProblemText));
      gitHub
        ..isOffline = false
        ..release();
      await check(tester, test);
      await meetsGuidelines(_update);
      await meetsGuidelines(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await meetsGuidelines(find.text('Not looking for updates'));
    });

    testWidgets('a problem is told apart on the unlock screen', (tester) async {
      gitHub.release();
      final test = await tester.openApp(gitHub: gitHub, syncs: false);
      await tester.finish(test.updater.download);
      await tester.finish(test.updater.install);
      test.installer.refuse(InstallProblem.unreadable);
      await tester.see(find.textContaining('wait for the next version'));
      expect(find.text('Your journal is locked'), findsOneWidget);
      expect(find.textContaining('from the Mac.'), findsNothing);
    });
  });

  group('what is said about an update from GitHub', () {
    final problems = <Object>[
      const UpdateDamaged(),
      const FileSystemException('No space left on device'),
      for (final problem in StorageProblem.values) StorageException(problem),
      for (final problem in InstallProblem.values) NotInstalled(problem),
    ];

    test('never needs anything from the Mac or Google Drive', () {
      for (final problem in problems) {
        final text = updateProblem(problem, isFromGitHub: true);
        expect(text, isNotEmpty);
        expect(
          text,
          isNot(
            contains(
              RegExp(r'\bMac\b|[Ss]end (it|the|that)|[Bb]uild it|Drive|sync'),
            ),
          ),
          reason: '$problem',
        );
      }
    });

    test('is what it was for one from the Mac', () {
      for (final (problem, says) in [
        (const UpdateDamaged(), 'send it again from the Mac'),
        (
          const StorageException(StorageProblem.missing),
          'send it again from the Mac',
        ),
        (const NotInstalled(InstallProblem.otherKey), 'send that one'),
      ]) {
        expect(updateProblem(problem), contains(says));
      }
    });

    test('never leads to uninstalling the app', () {
      expect(
        updateProblem(
          const NotInstalled(InstallProblem.otherKey),
          isFromGitHub: true,
        ),
        contains('Never uninstall Privatium'),
      );
    });

    test('by hand, a phone has a browser and a cable', () {
      expect(
        updateByHand,
        allOf(
          contains(
            'github.com/cnhy-nero-diskard/PrivatiumReworked/releases/latest',
          ),
          contains("this phone's browser"),
          contains('adb install -r'),
          contains('Never uninstall'),
        ),
      );
    });
  });
}
