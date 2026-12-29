import 'dart:async';
import 'dart:io' show FileSystemException;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/screens/entry_screen.dart';
import 'package:privatium/screens/update_screen.dart';
import 'package:privatium/widgets/action_state.dart';
import 'package:privatium/widgets/entry_tile.dart';
import 'package:privatium/widgets/page_keys.dart';
import 'package:privatium/widgets/private_text_field.dart';
import 'package:privatium/widgets/update_status.dart';

import '../support/import_app.dart';
import '../support/import_files.dart';
import '../support/journal_app.dart';
import '../support/test_vault.dart';
import '../support/updates.dart';

const _mac = TargetPlatformVariant({TargetPlatform.macOS});

final _card = find.widgetWithText(Card, 'Later');
final _offer = find.text('Version 1.2.0 is available');

/// The button, and not the title of the page.
final _update = find.widgetWithText(FilledButton, 'Update');

/// What was asked of the screen of the phone.
late List<bool> _screen;

extension on WidgetTester {
  /// The app with an entry in the journal, as a release build that syncs.
  Future<TestVault> openApp({bool isRelease = true}) async {
    final test = await TestVault.withJournal(this);
    test.isRelease = isRelease;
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

  group('downloading it', () {
    /// Starts it on the home page, where it stops after 4,000 bytes until what
    /// this returns is completed.
    Future<Completer<void>> begin(WidgetTester tester, TestVault test) async {
      final held = Completer<void>();
      test.account.beforePart = (_, at) => at == 4000 ? held.future : null;
      await tester.tap(_update);
      await tester.until(() => test.updater.arrived == 4000, reason: 'for it');
      await tester.pumpAndSettle();
      return held;
    }

    testWidgets('it says how far it is, and nobody has to wait', (
      tester,
    ) async {
      final test = await tester.openApp();
      await tester.send(test);
      expect(test.updater.isWanted, isFalse);
      final held = await begin(tester, test);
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
      await tester.see(find.text('Version 1.2.0 is ready to install'));
      await tester.pumpAndSettle();
      expect(_card, findsOneWidget);
      await tester.choose(find.text('Show'));
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.text('Version 1.2.0 is ready to install'), findsOneWidget);
      expect(_screen, [true, false]);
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
      await tester.see(find.text('Version 1.2.0 is ready to install'));
      expect(test.installer.calls, ['ask', 'ask']);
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
      await begin(tester, test);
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
      await tester.see(find.text('Version 1.2.0 is ready to install'));
      expect(find.byType(ProblemText), findsNothing);
      expect(test.account.requests.where((it) => it.startsWith('download')), [
        endsWith(' from 0'),
        endsWith(' from 4000'),
      ]);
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
        await tester.drag(find.byType(ListView), const Offset(0, -1000));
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
      final held = Completer<void>();
      test.account.beforePart = (_, at) => at == 4000 ? held.future : null;
      await tester.scrollAndTap(_update);
      await tester.until(() => test.updater.arrived == 4000, reason: 'for it');
      await tester.pumpAndSettle();
      await check();
      await tester.scrollAndTap(find.text('Cancel'));
      await tester.see(_update);
      await tester.pumpAndSettle();
      await check();
      await tester.ensureVisible(find.text(updateByHand));
      await tester.pumpAndSettle();
      await check();
    });
  });
}
