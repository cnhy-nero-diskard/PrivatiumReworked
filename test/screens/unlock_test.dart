import 'dart:io';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/vault/biometric_seal.dart';
import 'package:privatium/vault/journal_copy.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/vault/vault_crypto.dart';
import 'package:privatium/widgets/action_state.dart';
import 'package:privatium/widgets/app_mark.dart';
import 'package:privatium/widgets/update_status.dart';

import '../support/old_journal.dart';
import '../support/test_vault.dart';

const _home = 'Your journal is open, and still empty.';
const _phoneAndMac = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.macOS,
});

void main() {
  /// A locked journal, on screen.
  Future<TestVault> locked(
    WidgetTester tester, {
    bool biometrics = false,
    bool byHand = false,
  }) async {
    final test = await TestVault.withJournal(tester);
    await tester.finish(() async {
      if (biometrics) await test.vault.turnOnBiometrics(password: testPassword);
      await test.vault.lock(byHand: byHand);
    });
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpApp(test);
    return test;
  }

  testWidgets('opens with the password only', (tester) async {
    await locked(tester);
    expect(find.byType(AppMark), findsOneWidget);
    expect(find.textContaining('fingerprint'), findsNothing);

    await tester.type('Password', 'a wrong password');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.see(find.text("That isn't the password."));
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );

    await tester.type('Password', testPassword);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.see(find.text(_home));
    expect(find.text('Forgot your password?'), findsNothing);
  });

  testWidgets('opens with the recovery code, then takes a new password', (
    tester,
  ) async {
    final test = await locked(tester);
    final words = test.recoveryCode.words;
    await tester.type('Password', 'a wrong password');
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.text("That isn't the password."));
    await tester.scrollAndTap(find.text('Forgot your password?'));
    await tester.pump();
    expect(find.textContaining('Type the 24 words'), findsOneWidget);
    // Not the one from setup, which may have been replaced since.
    expect(find.textContaining('the last one you confirmed'), findsOneWidget);
    expect(find.text("That isn't the password."), findsNothing);

    // Someone may remember it after all.
    await tester.scrollAndTap(find.text('Use your password'));
    await tester.pump();
    expect(find.textContaining('Type the 24 words'), findsNothing);
    expect(field('Password'), findsOneWidget);
    await tester.scrollAndTap(find.text('Forgot your password?'));
    await tester.pump();

    await tester.type('Recovery code', words.take(12).join(' '));
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.textContaining('has 24 words, and this has 12'));

    await tester.type('Recovery code', '${('abandon ' * 23)}art');
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.textContaining('That code is for another journal'));

    await tester.type('Recovery code', words.join('\n').toUpperCase());
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.text(_home));

    await tester.scrollAndTap(find.text('Forgot your password?'));
    await tester.see(field('New password'));
    expect(field('Current password'), findsNothing);
    await tester.type('New password', 'the next password');
    await tester.type('Repeat new password', 'the next password');
    await tester.scrollAndTap(
      find.widgetWithText(FilledButton, 'Change password'),
    );
    await tester.see(find.text('Your new password works from now on.'));
    await tester.see(find.text(_home));
    expect(find.text('Forgot your password?'), findsNothing);

    await tester.finish(test.vault.lock);
    await tester.type('Password', 'the next password');
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.text(_home));
  });

  testWidgets('after a replacement, asks for the last code confirmed', (
    tester,
  ) async {
    final test = await TestVault.withJournal(tester);
    final words = test.recoveryCode.words;
    late List<String> next;
    await tester.finish(() async {
      final code = await test.vault.newRecoveryCode(password: testPassword);
      await test.vault.useRecoveryCode(code);
      next = code.words;
      await test.vault.lock();
    });

    await tester.pumpApp(test);
    await tester.scrollAndTap(find.text('Forgot your password?'));
    await tester.pump();
    expect(find.textContaining('the last one you confirmed'), findsOneWidget);

    await tester.type('Recovery code', words.join(' '));
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.textContaining('That code is for another journal'));

    await tester.type('Recovery code', next.join(' '));
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.text(_home));
  });

  testWidgets('says when a newer version has changed the journal', (
    tester,
  ) async {
    final test = await TestVault.withJournal(tester);
    await tester.finish(() async {
      await test.database.customStatement('PRAGMA user_version = 99');
      await test.vault.lock();
    });
    final before = test.file('journal.db').readAsBytesSync();
    await tester.pumpApp(test);
    await tester.type('Password', testPassword);
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.textContaining('A newer version of Privatium'));
    expect(test.vault.status, VaultStatus.locked);
    // Nothing syncs now, so an update has to get here in another way.
    final byHand = find.text(updateByHand);
    expect(byHand, findsOneWidget);
    if (defaultTargetPlatform == TargetPlatform.android) {
      expect(find.textContaining("this phone's browser"), findsOneWidget);
      expect(find.textContaining('adb install -r'), findsOneWidget);
      expect(find.textContaining('Never uninstall Privatium'), findsOneWidget);
    } else {
      expect(find.textContaining('Applications folder'), findsOneWidget);
    }
    expect(test.file('journal.db').readAsBytesSync(), before);

    // It isn't the answer to everything.
    await tester.type('Password', 'a wrong password');
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.text("That isn't the password."));
    expect(byHand, findsNothing);
  }, variant: _phoneAndMac);

  testWidgets('says so if the journal cannot be copied for an upgrade', (
    tester,
  ) async {
    final test = await TestVault.empty(tester);
    final obstacle = Directory('${test.folder.path}/copying');
    await tester.runAsync(() async {
      final crypto = await VaultCrypto.load();
      await OldJournal.make(test.folder, crypto, tables: 3);
      File('${obstacle.path}/file').createSync(recursive: true);
      await test.vault.reload();
    });
    await tester.pumpApp(test);
    await tester.type('Password', testPassword);
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.textContaining('has to copy your journal'));
    expect(find.textContaining('still as it was'), findsOneWidget);
    expect(test.vault.status, VaultStatus.locked);
    // On a full device, it says that this is why.
    expect(
      explain(const JournalNotCopied(isFull: true)),
      contains('there is too little space for that'),
    );

    // Another try is one press away.
    obstacle.deleteSync(recursive: true);
    await tester.type('Password', testPassword);
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.until(() => test.vault.status == VaultStatus.unlocked);
    await tester.pumpAndSettle();
  });

  testWidgets('asks for a fingerprint by itself', (tester) async {
    final test = await locked(tester, biometrics: true);

    await tester.see(find.text(_home));
    expect(test.biometrics.prompts, 1);
  });

  testWidgets('asks once, and then only when its button is pressed', (
    tester,
  ) async {
    final test = await TestVault.withJournal(tester);
    test.biometrics.problem = null;
    await tester.finish(() async {
      await test.vault.turnOnBiometrics(password: testPassword);
      await test.vault.lock();
    });
    test.biometrics.problem = BiometricProblem.cancelled;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpApp(test);
    await tester.until(() => test.biometrics.prompts == 1);

    // Closing the system's prompt brings the app to the front again.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(test.biometrics.prompts, 1);
    expect(find.text('Your journal is locked'), findsOneWidget);

    test.biometrics.problem = null;
    await tester.scrollAndTap(find.text('Use fingerprint or face'));
    await tester.see(find.text(_home));
    expect(test.biometrics.prompts, 2);
  });

  testWidgets('leaves someone who pressed Lock alone', (tester) async {
    final test = await locked(tester, biometrics: true, byHand: true);
    await tester.pump(const Duration(seconds: 1));

    expect(test.biometrics.prompts, 0);
    expect(find.text('Use fingerprint or face'), findsOneWidget);
  });

  testWidgets('waits to ask until the app is in front', (tester) async {
    final test = await TestVault.withJournal(tester);
    await tester.pumpApp(test);
    await tester.finish(
      () => test.vault.turnOnBiometrics(password: testPassword),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.finish(test.vault.lock);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Your journal is locked'), findsOneWidget);
    expect(test.biometrics.prompts, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.see(find.text(_home));
    expect(test.biometrics.prompts, 1);
  });

  testWidgets('says why biometrics no longer work, and takes the password', (
    tester,
  ) async {
    final test = await locked(tester, biometrics: true, byHand: true);
    test.biometrics.problem = BiometricProblem.invalidated;
    await tester.scrollAndTap(find.text('Use fingerprint or face'));
    await tester.see(find.textContaining('biometric unlock is off'));
    expect(find.text('Use fingerprint or face'), findsNothing);

    await tester.type('Password', testPassword);
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.text(_home));
  });

  testWidgets('says something even when it runs into a bug', (tester) async {
    final test = await locked(tester, biometrics: true, byHand: true);
    test.biometrics.error = UnsupportedError('a message with secrets');
    final log = <String?>[];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => log.add(message);
    await tester.scrollAndTap(find.text('Use fingerprint or face'));
    await tester.see(find.text('Something went wrong. Try again.'));
    debugPrint = original;

    expect(log.single, contains('UnsupportedError'));
    expect(log.single, isNot(contains('a message with secrets')));
  });

  group('without the file of the journal', () {
    Future<TestVault> missing(WidgetTester tester) async {
      final test = await locked(tester);
      test.file('journal.db').renameSync(test.file('moved').path);
      await tester.type('Password', testPassword);
      await tester.scrollAndTap(find.text('Unlock'));
      await tester.see(find.text('Your journal is missing'));
      expect(find.text(test.file('journal.db').path), findsOneWidget);
      expect(test.file('journal.db').existsSync(), isFalse);
      return test;
    }

    testWidgets('it can be put back', (tester) async {
      final test = await missing(tester);
      await tester.scrollAndTap(find.text('Try again'));
      await tester.until(
        () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
        reason: 'it to have looked',
      );
      expect(find.text('Your journal is missing'), findsOneWidget);
      test.file('moved').renameSync(test.file('journal.db').path);
      await tester.scrollAndTap(find.text('Try again'));
      await tester.see(find.text('Unlock'));
    });

    testWidgets('it starts empty only if someone says so twice', (
      tester,
    ) async {
      final test = await missing(tester);
      await tester.scrollAndTap(find.text('Start with an empty journal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(test.vault.status, VaultStatus.missing);
      await tester.scrollAndTap(find.text('Start with an empty journal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start empty'));
      await tester.see(find.text('Unlock'));
      await tester.type('Password', testPassword);
      await tester.scrollAndTap(find.text('Unlock'));
      await tester.see(find.text(_home));
    });
  });

  testWidgets('tells a damaged journal from a wrong password', (tester) async {
    final test = await locked(tester);
    final journal = test.file('journal.db');
    journal.writeAsBytesSync(journal.readAsBytesSync()..[60] ^= 1);

    await tester.type('Password', testPassword);
    await tester.scrollAndTap(find.text('Unlock'));
    await tester.see(find.textContaining('is damaged'));
    expect(test.vault.status, VaultStatus.locked);
  });
}
