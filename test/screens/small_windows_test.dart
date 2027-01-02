import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/widgets/private_text_field.dart';

import '../support/fake_github.dart';
import '../support/import_app.dart';
import '../support/import_files.dart';
import '../support/journal_app.dart';
import '../support/test_vault.dart';
import '../support/updates.dart';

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

  testWidgets('so do the folders, with a keyboard', (tester) async {
    await openJournal(
      tester,
      const {},
      (journal) => journal.createFolder(name: 'Travel', color: 0x757575),
    );
    tester.makeSmall();
    await tester.pumpAndSettle();
    await tester.choose(find.byTooltip(RegExp('^Filter')));
    await tester.scrollAndTap(find.byTooltip('Change folders'));
    await tester.pumpAndSettle();
    await tester.reach('New folder');
    if (defaultTargetPlatform == TargetPlatform.android) {
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
    }
    await tester.type('Name', 'Travel');
    await tester.ensureVisible(find.byTooltip('Grey'));
    await tester.choose(find.byTooltip('Grey').hitTestable());
    expect(find.text('Color: Grey'), findsOneWidget);
    // Saving a name that is taken fails. The name field, and why it failed,
    // have to come back into view by themselves: scrolling down to Grey and
    // Save left them above the part that can be seen.
    await tester.reach('Save');
    await tester.see(find.text('There is already one by that name.'));
    await tester.pumpAndSettle();
    final seen = tester.getRect(find.byType(SingleChildScrollView).first);
    final error = tester.getRect(
      find.text('There is already one by that name.'),
    );
    expect(error.top, greaterThanOrEqualTo(seen.top));
    expect(error.bottom, lessThanOrEqualTo(seen.bottom));
    final field = tester.getRect(find.byType(TextField));
    expect(field.top, greaterThanOrEqualTo(seen.top));
    expect(field.bottom, lessThanOrEqualTo(seen.bottom));

    await tester.ensureVisible(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.type('Name', 'A walk along the river');
    await tester.reach('Save');
    tester.view.viewInsets = FakeViewPadding.zero;
    final added = find.byTooltip('Delete A walk along the river');
    await tester.see(added);
    await tester.pumpAndSettle();
    // A row can be under the button for a new one, so it is scrolled to.
    await tester.scrollAndTap(added);
    await tester.pumpAndSettle();
    await tester.reach('Delete');
    await tester.until(
      () => added.evaluate().isEmpty,
      reason: 'for the new folder to be gone',
    );
    await tester.pumpAndSettle();
    await tester.scrollAndTap(find.byTooltip('Delete Travel'));
    await tester.pumpAndSettle();
    await tester.reach('Delete');
    await tester.see(find.text('No folders yet'));
  }, variant: _phoneAndMac);

  testWidgets('no page or field loses the end of its name', (tester) async {
    await openJournal(tester);
    tester.makeSmall();
    await tester.pumpAndSettle();

    /// Expects all of [name] in one line, without going behind [next].
    void expectWhole(Finder name, [Finder? next]) {
      final words = tester.renderObject<RenderParagraph>(
        find.descendant(of: name, matching: find.byType(RichText)),
      );
      expect(words.didExceedMaxLines, isFalse, reason: '$name');
      final right = next == null
          ? tester.view.physicalSize.width
          : tester.getRect(next).left;
      expect(tester.getRect(name).right, lessThanOrEqualTo(right));
    }

    Finder title(String name) =>
        find.descendant(of: find.byType(AppBar), matching: find.text(name));
    await tester.tap(find.byTooltip(RegExp('^Settings')).hitTestable());
    await tester.pumpAndSettle();
    await tester.reach('Change password');
    expectWhole(title('Change password'));
    for (final label in ['New password', 'Repeat new password']) {
      final field = find.widgetWithText(PasswordField, label);
      expectWhole(
        find.descendant(of: field, matching: find.text(label)),
        find.descendant(of: field, matching: find.byType(IconButton)),
      );
    }
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.reach('New recovery code');
    expectWhole(title('New recovery code'));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.reach('Import');
    await tester.reach('From the old Privatium');
    expectWhole(title('Import from the old Privatium'));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('the page of the update fits on a phone', (tester) async {
    final gitHub = FakeGitHub()..release(version: '1.1.0', build: 4);
    final test = await TestVault.withJournal(tester);
    test
      ..isRelease = true
      ..gitHub = gitHub;
    watchScreen(tester);
    tester.makeSmall();
    await tester.pumpApp(test);
    await tester.see(find.text('Your journal is open, and still empty.'));
    await tester.until(() => test.updater.hasAnswer, reason: 'for GitHub');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(RegExp('^Settings')).hitTestable());
    await tester.pumpAndSettle();
    await tester.reach('Version 1.1.0 (4)');
    await tester.see(find.text('Up to date'));

    gitHub.isOffline = true;
    await tester.reach('Check now');
    await tester.see(find.textContaining("GitHub can't be reached"));
    gitHub
      ..isOffline = false
      ..release(news: '- It is quicker.');
    await tester.reach('Check now');
    await tester.see(find.text('Version 1.2.0 is available'));
    await tester.reach('Look for updates on GitHub');
    await tester.see(find.text('Not looking for updates'));
    await tester.reach('Look for updates on GitHub');
    await tester.see(find.text('Version 1.2.0 is available'));
    // And not the title of the page.
    final update = find.widgetWithText(FilledButton, 'Update');
    await tester.ensureVisible(update);
    await tester.pumpAndSettle();
    expect(update.hitTestable(), findsOneWidget);
    await tester.tap(update);
    await tester.see(find.textContaining('Android asks'));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('so do sync and sending an update, on a Mac', (tester) async {
    final test = await TestVault.withJournal(tester);
    test.isRelease = true;
    final picker = FakeFilePicker(tester);
    tester.makeSmall();
    await tester.pumpApp(test);
    await tester.see(find.text('Your journal is open, and still empty.'));
    await tester.pumpAndSettle();
    await tester.command(LogicalKeyboardKey.comma);
    await tester.see(find.text('Lock automatically'));
    await tester.pumpAndSettle();
    await tester.reach('Sync');
    await tester.reach('Connect Google Drive');
    await tester.see(find.text('Sync now'));
    await tester.pumpAndSettle();

    test.account.isOffline = true;
    await tester.reach('Sync now');
    await tester.see(find.text("Google Drive can't be reached"));
    test.account.isOffline = false;
    await tester.reach('Sync now');
    await tester.see(find.textContaining(RegExp('^Synced at ')));
    await tester.reach('Stop syncing this device');
    await tester.reach('Cancel');
    await tester.reach('Send everything again');
    await tester.until(
      () => !test.sync.isRunning,
      reason: 'for everything to be sent',
    );
    await tester.pumpAndSettle();
    await tester.choose(find.byType(BackButton));

    await tester.reach('Send update');
    picker.chosen = FakeFile(apkOf(news: '- It is quicker.'));
    await tester.reach('Choose an APK');
    await tester.see(find.text('Version 1.2.0 (5)'));
    await tester.reach('Choose another one');
    await tester.see(find.text('Version 1.2.0 (5)'));
    await tester.reach('Send to my other devices');
    await tester.see(find.textContaining('is there for your other devices'));
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS}));
}
