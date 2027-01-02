import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/sync/this_device.dart';
import 'package:privatium/vault/biometric_seal.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/recovery_code.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/widgets/group.dart';
import 'package:privatium/widgets/list_page.dart';

import '../support/journal_app.dart';
import '../support/memory_storage.dart';
import '../support/test_vault.dart';
import '../support/updates.dart';

const _phoneAndMac = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.macOS,
});

void main() {
  Future<TestVault> openSettings(
    WidgetTester tester, {
    void Function(TestVault test)? before,
  }) async {
    final test = await TestVault.withJournal(tester);
    before?.call(test);
    await tester.pumpApp(test);
    if (defaultTargetPlatform == TargetPlatform.android) {
      await tester.scrollAndTap(find.byTooltip('Settings'));
    } else {
      await tester.command(LogicalKeyboardKey.comma);
    }
    await tester.see(find.text('Lock automatically'));
    await tester.pump(const Duration(seconds: 1));
    return test;
  }

  /// Every group on the page with the names of its rows, from top to bottom.
  Map<String, List<String>> groups(WidgetTester tester) => {
    for (final group in tester.widgetList<Group>(
      find.byType(Group, skipOffstage: false),
    ))
      group.title: [
        for (final tile in tester.widgetList<ListTile>(
          find.descendant(
            of: find.byWidget(group, skipOffstage: false),
            matching: find.byType(ListTile, skipOffstage: false),
            skipOffstage: false,
          ),
        ))
          (tile.title! as Text).data!,
      ],
  };

  testWidgets('are in groups, with what this kind of device has', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final isPhone = defaultTargetPlatform == TargetPlatform.android;
    for (final isRelease in [true, false]) {
      await openSettings(tester, before: (test) => test.isRelease = isRelease);
      await tester.see(find.text('Version 1.1.0 (4)'));
      expect(groups(tester), {
        'Security': [
          'Lock automatically',
          isPhone ? 'Unlock with fingerprint or face' : 'Unlock with Touch ID',
          'Change password',
          'New recovery code',
        ],
        'Journal': ['Sync', 'Import'],
        'Preferences': ['Appearance', if (!isPhone) 'Keyboard shortcuts'],
        // Only a release can be updated, and only a Mac can send one.
        'About': [
          'Version 1.1.0 (4)',
          if (isRelease && !isPhone) 'Send update',
        ],
      });
      await tester.pumpWidget(const SizedBox.shrink());
    }
  }, variant: _phoneAndMac);

  testWidgets('every row leads to its page, and back', (tester) async {
    await openSettings(tester, before: (test) => test.isRelease = true);
    await tester.pumpAndSettle();
    for (final (row, page) in [
      ('Change password', 'Change password'),
      ('New recovery code', 'New recovery code'),
      ('Sync', 'Sync'),
      ('Import', 'Import'),
      ('Appearance', 'Appearance'),
      ('Keyboard shortcuts', 'Keyboard shortcuts'),
      ('Version 1.1.0 (4)', 'Update'),
      ('Send update', 'Send update'),
    ]) {
      final list = find.descendant(
        of: find.byType(ListPage),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(find.text(row), 100, scrollable: list);
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, page), findsOneWidget, reason: row);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  group('the version of the app', () {
    /// Stands in for the native half of this_device.dart.
    void answer(WidgetTester tester, Object? Function() version) {
      const channel = MethodChannel('privatium/device');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => switch (call.method) {
          'version' => version(),
          'name' => 'Phone',
          _ => throw MissingPluginException(),
        },
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    testWidgets('is shown with its build number', (tester) async {
      answer(tester, () => {'version': '1.2.3', 'build': 45});
      await openSettings(
        tester,
        before: (test) => test.installed = installedVersion,
      );
      await tester.see(find.text('Version 1.2.3 (45)'));
    });

    testWidgets('is not in the way if the system does not say', (tester) async {
      for (final version in <Object? Function()>[
        () => null,
        () => {'version': '1.1.0', 'build': null},
        () => throw PlatformException(code: 'error'),
        () => throw MissingPluginException(),
      ]) {
        answer(tester, version);
        await openSettings(
          tester,
          before: (test) => test
            ..installed = installedVersion
            ..isRelease = true,
        );
        expect(find.textContaining('Version'), findsNothing);
        expect(find.textContaining('Update'), findsNothing);
        expect(find.text('Import'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });

  group('whether there is an update', () {
    Finder says(String text) => find.widgetWithText(ListTile, text);

    Future<void> sync(WidgetTester tester, TestVault test) =>
        tester.finish(test.sync.sync);

    testWidgets('is always there', (tester) async {
      final test = await openSettings(
        tester,
        before: (test) => test.isRelease = true,
      );
      final version = find.text('Version 1.1.0 (4)');
      await tester.see(version);
      await tester.ensureVisible(version);
      expect(says('Not looking for updates, as sync is off'), findsOneWidget);

      await tester.finish(test.sync.connect);
      await tester.see(says('Up to date'));

      final MemoryFolder folder = test.account.folder;
      folder.putUpdate(test.vault.sealer, version: '1.2.0', build: 5);
      await sync(tester, test);
      await tester.see(says('Version 1.2.0 is available'));

      folder['update.enc'].bytes[100] ^= 1;
      await sync(tester, test);
      await tester.see(
        says("The last update can't be read, and has to be sent again"),
      );

      folder.removeUpdates();
      await sync(tester, test);
      await tester.see(says('Up to date'));

      await tester.finish(test.sync.turnOff);
      await tester.see(says('Not looking for updates, as sync is off'));
      expect(version, findsOneWidget);
    });

    testWidgets('is no question for a debug build', (tester) async {
      final test = await openSettings(tester);
      await tester.finish(test.sync.connect);
      test.account.folder.putUpdate(test.vault.sealer);
      await sync(tester, test);
      final tile = find.widgetWithText(ListTile, 'Version 1.1.0 (4)');
      await tester.see(tile);
      expect(tester.widget<ListTile>(tile).subtitle, isNull);
      expect(find.textContaining('1.2.0'), findsNothing);
      expect(find.textContaining(RegExp('[Uu]pdate')), findsNothing);
    });
  });

  testWidgets('changes the auto-lock time', (tester) async {
    final test = await openSettings(tester);
    SegmentedButton<Duration> choices() =>
        tester.widget(find.byType(SegmentedButton<Duration>));
    expect(choices().selected, {const Duration(minutes: 5)});
    expect(find.text('After 5 minutes in the background'), findsOneWidget);

    for (final (choice, words) in [
      ('15 min', 'After 15 minutes in the background'),
      ('5 min', 'After 5 minutes in the background'),
      ('1 min', 'After 1 minute in the background'),
    ]) {
      await tester.scrollAndTap(find.text(choice));
      await tester.see(find.text(words));
      expect('${choices().selected.single.inMinutes} min', choice);
    }

    await tester.finish(() async {
      await test.vault.lock();
      await test.vault.unlockWithPassword(testPassword);
    });
    expect(test.vault.autoLockAfter, const Duration(minutes: 1));
  });

  testWidgets('says so if the auto-lock time cannot be changed', (
    tester,
  ) async {
    final test = await openSettings(tester);
    Duration chosen() => tester
        .widget<SegmentedButton<Duration>>(
          find.byType(SegmentedButton<Duration>),
        )
        .selected
        .single;
    await tester.finish(
      () => test.database.customStatement(
        'CREATE TRIGGER full BEFORE INSERT ON meta '
        "BEGIN SELECT RAISE(ABORT, 'full'); END",
      ),
    );
    await tester.scrollAndTap(find.text('1 min'));
    await tester.see(find.textContaining("That wasn't changed."));
    expect(chosen(), const Duration(minutes: 5));
    expect(test.vault.autoLockAfter, const Duration(minutes: 5));

    await tester.finish(
      () => test.database.customStatement('DROP TRIGGER full'),
    );
    // Fast enough that one is still being written when the next is pressed.
    for (final choice in ['15 min', '5 min', '1 min']) {
      await tester.tap(find.text(choice));
    }
    await tester.until(
      () => chosen() == const Duration(minutes: 1),
      reason: 'the last choice to count',
    );
    await tester.pump(const Duration(seconds: 1));
    expect(chosen(), const Duration(minutes: 1));
    expect(find.textContaining("That wasn't changed."), findsNothing);
    await tester.finish(() async {
      await test.vault.lock();
      await test.vault.unlockWithPassword(testPassword);
    });
    expect(test.vault.autoLockAfter, const Duration(minutes: 1));
  });

  testWidgets('changes the password', (tester) async {
    final test = await openSettings(tester);
    await tester.scrollAndTap(find.text('Change password'));
    await tester.see(field('Current password'));
    final button = find.widgetWithText(FilledButton, 'Change password');

    await tester.type('Current password', 'a wrong password');
    await tester.type('New password', 'the next password');
    await tester.type('Repeat new password', 'the next password');
    await tester.scrollAndTap(button);
    await tester.see(find.text("That isn't the password."));

    await tester.type('Current password', testPassword);
    await tester.scrollAndTap(button);
    await tester.see(find.text('Your new password works from now on.'));

    await tester.finish(test.vault.lock);
    expect(
      await tester.failure(() => test.vault.unlockWithPassword(testPassword)),
      isA<WrongPassword>(),
    );
    await tester.finish(
      () => test.vault.unlockWithPassword('the next password'),
    );
    expect(test.vault.status, VaultStatus.unlocked);
  });

  testWidgets('stays on the page until the password is changed', (
    tester,
  ) async {
    await openSettings(tester);
    await tester.scrollAndTap(find.text('Change password'));
    await tester.see(field('Current password'));
    await tester.type('Current password', testPassword);
    await tester.type('New password', 'the next password');
    await tester.type('Repeat new password', 'the next password');
    await tester.pump(const Duration(seconds: 1));
    await tester.scrollAndTap(
      find.widgetWithText(FilledButton, 'Change password'),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 100));
    expect(field('Current password'), findsOneWidget);

    await tester.see(find.text('Your new password works from now on.'));
    await tester.pump(const Duration(seconds: 1));
    expect(field('Current password'), findsNothing);
    expect(find.text('Lock automatically'), findsOneWidget);
  });

  testWidgets('makes a new recovery code', (tester) async {
    final test = await openSettings(tester);
    await tester.scrollAndTap(find.text('New recovery code'));
    await tester.see(field('Password'));

    await tester.type('Password', 'a wrong password');
    await tester.scrollAndTap(find.text('Continue'));
    await tester.see(find.text("That isn't the password."));

    await tester.type('Password', testPassword);
    await tester.scrollAndTap(find.text('Continue'));
    await tester.see(find.text('Write down your recovery code'));
    // It is the same as in setup, but nothing is being set up.
    expect(find.textContaining('Step '), findsNothing);
    final words = tester.shownWords;
    expect(words, isNot(test.recoveryCode.words));

    await tester.scrollAndTap(find.text("I've written them down"));
    await tester.see(find.text('Check your recovery code'));
    await tester.typeAskedWords(words);
    await tester.scrollAndTap(find.text('Finish'));
    await tester.see(find.text('Your new recovery code works from now on.'));

    await tester.finish(test.vault.lock);
    expect(
      await tester.failure(
        () => test.vault.unlockWithRecoveryCode(test.recoveryCode),
      ),
      isA<WrongRecoveryCode>(),
    );
    await tester.finish(
      () => test.vault.unlockWithRecoveryCode(
        RecoveryCode.parse(words.join(' ')),
      ),
    );
    expect(test.vault.status, VaultStatus.unlocked);
  });

  testWidgets('keeps the old code when a new one is not finished', (
    tester,
  ) async {
    final test = await openSettings(tester);
    await tester.scrollAndTap(find.text('New recovery code'));
    await tester.see(field('Password'));
    await tester.type('Password', testPassword);
    await tester.scrollAndTap(find.text('Continue'));
    await tester.see(find.text('Write down your recovery code'));
    await tester.scrollAndTap(find.text('Back'));
    await tester.see(find.text('Lock automatically'));

    await tester.finish(() async {
      await test.vault.lock();
      await test.vault.unlockWithRecoveryCode(test.recoveryCode);
    });
    expect(test.vault.status, VaultStatus.unlocked);
  });

  testWidgets('turns biometric unlock on and off', (tester) async {
    final test = await openSettings(tester);
    final toggle = find.byType(SwitchListTile);

    await tester.scrollAndTap(toggle);
    await tester.see(field('Password'));
    await tester.pump(const Duration(seconds: 1));
    await tester.type('Password', 'a wrong password');
    await tester.scrollAndTap(find.text('Turn on'));
    await tester.see(find.text("That isn't the password."));
    expect(test.vault.biometricsOn, isFalse);

    test.biometrics.problem = BiometricProblem.unavailable;
    await tester.type('Password', testPassword);
    await tester.scrollAndTap(find.text('Turn on'));
    await tester.see(find.textContaining("can't be used right now"));
    expect(test.vault.biometricsOn, isFalse);

    test.biometrics.problem = null;
    await tester.scrollAndTap(find.text('Turn on'));
    await tester.until(() => test.vault.biometricsOn);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);

    await tester.scrollAndTap(toggle);
    await tester.until(() => !test.vault.biometricsOn);
  });

  testWidgets('has no biometric unlock on a device without it', (tester) async {
    final test = await TestVault.withJournal(tester);
    test.biometrics.available = false;
    await tester.pumpApp(test);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Turn on'), findsNothing);

    await tester.scrollAndTap(find.byTooltip('Settings'));
    await tester.see(find.text("This device doesn't have it set up."));
    final toggle = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(toggle.onChanged, isNull);
  });

  group('the offer of biometric unlock', () {
    testWidgets('turns it on', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.see(find.text('Turn on'));

      await tester.scrollAndTap(find.text('Turn on'));
      await tester.see(field('Password'));
      await tester.pump(const Duration(seconds: 1));
      await tester.type('Password', testPassword);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.until(() => test.vault.biometricsOn);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Turn on'), findsNothing);
      expect(find.text('Not now'), findsNothing);
    });

    testWidgets('is not made again after a no', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      await tester.see(find.text('Not now'));
      await tester.scrollAndTap(find.text('Not now'));
      await tester.pump();
      expect(find.text('Turn on'), findsNothing);

      await tester.finish(test.vault.lock);
      await tester.finish(() => test.vault.unlockWithPassword(testPassword));
      expect(await tester.finish(test.vault.shouldOfferBiometrics), isFalse);
    });
  });
}
