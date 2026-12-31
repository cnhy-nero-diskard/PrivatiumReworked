import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/test_vault.dart';

/// The smallest phone and the smallest window on a Mac.
const _phoneAndMac = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.macOS,
});

/// On the smallest screen there is, and with text of twice the size. Anything
/// that doesn't fit is an error, and what can be pressed has to be in reach.
extension on WidgetTester {
  void makeSmall() {
    view
      ..physicalSize = defaultTargetPlatform == TargetPlatform.android
          ? const Size(320, 568)
          : const Size(360, 400)
      ..devicePixelRatio = 1;
    platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(platformDispatcher.clearTextScaleFactorTestValue);
  }

  /// Presses [text], after scrolling to it as someone would.
  Future<void> reach(String text) async {
    final target = find.text(text);
    await ensureVisible(target);
    await pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget, reason: text);
    await tap(target);
    // It may go on turning for a while, so this doesn't wait for that.
    await pump();
    await pump(const Duration(seconds: 1));
  }
}

void main() {
  testWidgets('setup fits', (tester) async {
    final test = await TestVault.empty(tester);
    tester.makeSmall();
    await tester.pumpApp(test);
    await tester.type('New password', 'short');
    await tester.reach('Continue');
    expect(find.text('Use at least 10 characters.'), findsOneWidget);
    await tester.type('New password', testPassword);
    await tester.type('Repeat new password', testPassword);
    await tester.reach('Continue');
    await tester.see(find.text('Write down your recovery code'));
    final words = tester.shownWords;
    await tester.reach("I've written them down");
    await tester.see(find.text('Check your recovery code'));
    await tester.reach('Show the words again');
    await tester.reach("I've written them down");
    await tester.typeAskedWords(words);
    await tester.reach('Finish');
    await tester.see(find.text('Your journal is open, and still empty.'));
  }, variant: _phoneAndMac);

  testWidgets('so do the pages for a journal that does not open', (
    tester,
  ) async {
    final test = await TestVault.withJournal(tester);
    await tester.finish(() async {
      await test.vault.turnOnBiometrics(password: testPassword);
      await test.vault.lock(byHand: true);
    });
    tester.makeSmall();
    await tester.pumpApp(test);
    await tester.reach('Forgot your password?');
    await tester.reach('Unlock');
    await tester.see(find.textContaining('24 words, and this has 0'));
    await tester.reach('Use your password');

    test.file('journal.db').renameSync(test.file('moved').path);
    await tester.finish(test.vault.reload);
    await tester.see(find.text('Your journal is missing'));
    await tester.reach('Start with an empty journal');
    await tester.reach('Cancel');
    test.file('moved').renameSync(test.file('journal.db').path);
    await tester.reach('Try again');
    await tester.see(find.text('Unlock'));

    test.file('keyring.enc').renameSync(test.file('moved').path);
    await tester.finish(test.vault.reload);
    await tester.see(find.text("Your journal can't be opened"));
    test.file('moved').renameSync(test.file('keyring.enc').path);
    await tester.reach('Try again');
    await tester.see(find.text('Unlock'));
  }, variant: _phoneAndMac);
}
