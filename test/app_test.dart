import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/vault/vault.dart';

import 'support/test_vault.dart';

void main() {
  testWidgets('starts under the name Privatium, with setup', (tester) async {
    await tester.pumpApp(await TestVault.empty(tester));

    expect(find.text('Set up your journal'), findsOneWidget);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
      'Privatium',
    );
  });

  for (final brightness in Brightness.values) {
    testWidgets('follows the system ${brightness.name} theme', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpApp(await TestVault.empty(tester));

      final context = tester.element(find.text('Set up your journal'));
      expect(Theme.of(context).brightness, brightness);
    });
  }

  testWidgets('drops every page and dialog when it locks', (tester) async {
    final test = await TestVault.withJournal(tester);
    await tester.pumpApp(test);
    await tester.scrollAndTap(find.byTooltip('Settings'));
    await tester.see(find.text('Lock automatically'));
    showDialog<void>(
      context: tester.element(find.text('Lock automatically')),
      builder: (_) => const Dialog(child: Text('a dialog with journal text')),
    ).ignore();
    await tester.see(find.text('a dialog with journal text'));

    final locked = test.vault.lock();
    await tester.pump();

    expect(find.text('Your journal is locked'), findsOneWidget);
    expect(
      find.text('a dialog with journal text', skipOffstage: false),
      findsNothing,
    );
    expect(find.text('Lock automatically', skipOffstage: false), findsNothing);
    expect(find.text('Privatium', skipOffstage: false), findsNothing);
    await tester.finish(() => locked);
  });

  group('quits only once it has written', () {
    testWidgets('a new recovery code', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      final code = await tester.finish(
        () => test.vault.newRecoveryCode(password: testPassword),
      );
      final changing = test.vault.useRecoveryCode(code);
      final left = await tester.quit(test);
      await tester.runAsync(() => left.unlockWithRecoveryCode(code));
      expect(left.status, VaultStatus.unlocked);
      await tester.runAsync(left.lock);
      await tester.finish(() => changing);
    });

    testWidgets('a new recovery code while it was locking', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      final code = await tester.finish(
        () => test.vault.newRecoveryCode(password: testPassword),
      );
      final changing = test.vault.useRecoveryCode(code);
      final locking = test.vault.lock();
      final left = await tester.quit(test);
      await tester.runAsync(() => left.unlockWithRecoveryCode(code));
      expect(left.status, VaultStatus.unlocked);
      await tester.runAsync(left.lock);
      await tester.finish(() => Future.wait([changing, locking]));
    });

    testWidgets('a setting', (tester) async {
      final test = await TestVault.withJournal(tester);
      await tester.pumpApp(test);
      final setting = test.vault.setAutoLockAfter(const Duration(minutes: 15));
      final left = await tester.quit(test);
      await tester.runAsync(() => left.unlockWithPassword(testPassword));
      expect(left.autoLockAfter, const Duration(minutes: 15));
      await tester.runAsync(left.lock);
      await tester.finish(() => setting);
    });
  });

  testWidgets('quits if the storage never answers, also while it is locking', (
    tester,
  ) async {
    final test = await TestVault.withJournal(tester);
    await tester.pumpApp(test);
    final (:holding, :release) = test.holdStorage();
    final locking = test.vault.lock();
    await tester.askToQuit();
    expect(test.ended, isFalse);
    await tester.until(() => test.ended, reason: 'for the app to end');
    release();
    await tester.finish(() => Future.wait([holding, locking]));
  });

  testWidgets('asks for no fingerprint on its way out', (tester) async {
    final test = await TestVault.withJournal(tester);
    await tester.runAsync(
      () => test.vault.turnOnBiometrics(password: testPassword),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpApp(test);
    await tester.quit(test);
    await tester.pumpAndSettle();
    // Nobody gets to see it any more, but it is there.
    expect(find.text('Your journal is locked'), findsNothing);
    expect(
      find.text('Your journal is locked', skipOffstage: false),
      findsOneWidget,
    );
    // It would read this first.
    await tester.finish(test.file('biometric.key').readAsBytes);
    expect(test.biometrics.prompts, 0);
  });

  testWidgets('says that the key file is missing instead of offering setup', (
    tester,
  ) async {
    final test = await TestVault.withJournal(tester);
    final keyring = test.file('keyring.enc');
    final contents = keyring.readAsStringSync();
    await tester.finish(() async {
      await test.vault.lock();
      keyring.deleteSync();
      await test.vault.reload();
    });
    await tester.pumpApp(test);

    expect(find.text("Your journal can't be opened"), findsOneWidget);
    expect(find.text(keyring.path), findsOneWidget);

    keyring.writeAsStringSync(contents);
    await tester.scrollAndTap(find.text('Try again'));
    await tester.see(find.text('Your journal is locked'));
  });
}
