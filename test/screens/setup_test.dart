import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/vault/recovery_code.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/widgets/app_mark.dart';

import '../support/test_vault.dart';

void main() {
  /// Gets through the password step.
  Future<TestVault> choosePassword(WidgetTester tester) async {
    final test = await TestVault.empty(tester);
    await tester.pumpApp(test);
    await tester.type('New password', testPassword);
    await tester.type('Repeat new password', testPassword);
    await tester.scrollAndTap(find.text('Continue'));
    await tester.see(find.text('Write down your recovery code'));
    return test;
  }

  testWidgets('makes a journal that the password and the code open', (
    tester,
  ) async {
    final test = await choosePassword(tester);
    final words = tester.shownWords;
    expect(words, hasLength(24));
    expect(find.textContaining('nobody can read your journal'), findsOneWidget);
    expect(test.folder.listSync(), isEmpty, reason: 'nothing is confirmed yet');

    await tester.scrollAndTap(find.text("I've written them down"));
    await tester.see(find.text('Check your recovery code'));
    expect(tester.shownWords, isEmpty);
    await tester.typeAskedWords(words);
    await tester.scrollAndTap(find.text('Finish'));
    await tester.see(find.text('Your journal is open, and still empty.'));

    expect(test.file('keyring.enc').existsSync(), isTrue);
    await tester.finish(() async {
      await test.vault.lock();
      await test.vault.unlockWithPassword(testPassword);
      await test.vault.lock();
      await test.vault.unlockWithRecoveryCode(
        RecoveryCode.parse(words.join(' ')),
      );
    });
    expect(test.vault.status, VaultStatus.unlocked);
  });

  testWidgets('says how far someone is, and what the words are for', (
    tester,
  ) async {
    await tester.pumpApp(await TestVault.empty(tester));
    expect(find.text('Step 1 of 3: Password'), findsOneWidget);
    expect(find.byType(AppMark), findsOneWidget);

    await tester.type('New password', testPassword);
    await tester.type('Repeat new password', testPassword);
    await tester.scrollAndTap(find.text('Continue'));
    await tester.see(find.text('Step 2 of 3: Recovery code'));
    // In two columns, from the top to the bottom.
    final places = [
      for (var number = 1; number <= 24; number++)
        tester.getTopLeft(find.textContaining(RegExp('^$number\\. '))),
    ];
    for (final (place, at) in places.indexed.skip(1)) {
      final before = places[place - 1];
      expect(place == 12 ? at.dx > before.dx : at.dy > before.dy, isTrue);
    }
    // The warning comes before the button to go on.
    expect(
      tester.getTopLeft(find.textContaining('nobody can read')).dy,
      lessThan(tester.getTopLeft(find.text("I've written them down")).dy),
    );

    await tester.scrollAndTap(find.text("I've written them down"));
    await tester.see(find.text('Step 3 of 3: Three words'));
    await tester.scrollAndTap(find.text('Show the words again'));
    await tester.see(find.text('Step 2 of 3: Recovery code'));
  });

  testWidgets('refuses a short password and one that was mistyped', (
    tester,
  ) async {
    await tester.pumpApp(await TestVault.empty(tester));

    await tester.type('New password', 'too short');
    await tester.type('Repeat new password', 'too short');
    await tester.scrollAndTap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Use at least 10 characters.'), findsOneWidget);

    await tester.type('New password', testPassword);
    await tester.type('Repeat new password', '${testPassword}x');
    await tester.scrollAndTap(find.text('Continue'));
    await tester.pump();
    expect(find.text("The two passwords aren't the same."), findsOneWidget);
  });

  testWidgets('needs all three words to be right', (tester) async {
    final test = await choosePassword(tester);
    final words = tester.shownWords;
    await tester.scrollAndTap(find.text("I've written them down"));
    await tester.see(find.text('Check your recovery code'));

    final last = tester
        .widgetList<Text>(find.textContaining(RegExp(r'^Word \d+$')))
        .last
        .data!;
    await tester.typeAskedWords(words);
    await tester.type(last, 'privatium');
    await tester.scrollAndTap(find.text('Finish'));
    await tester.pump();

    expect(find.text("$last isn't right."), findsOneWidget);
    expect(test.vault.status, VaultStatus.empty);
    expect(test.folder.listSync(), isEmpty);

    // Capitals and spaces are fine.
    await tester.typeAskedWords([
      for (final w in words) ' ${w.toUpperCase()} ',
    ]);
    await tester.scrollAndTap(find.text('Finish'));
    await tester.see(find.text('Your journal is open, and still empty.'));
  });

  testWidgets('goes back a step at a time and leaves nothing behind', (
    tester,
  ) async {
    final test = await choosePassword(tester);
    final words = tester.shownWords;
    await tester.scrollAndTap(find.text("I've written them down"));
    await tester.see(find.text('Check your recovery code'));

    await tester.binding.handlePopRoute();
    await tester.see(find.text('Write down your recovery code'));
    expect(tester.shownWords, words);

    await tester.binding.handlePopRoute();
    await tester.see(find.text('Set up your journal'));
    expect(test.folder.listSync(), isEmpty);

    await tester.type('New password', testPassword);
    await tester.type('Repeat new password', testPassword);
    await tester.scrollAndTap(find.text('Continue'));
    await tester.see(find.text('Write down your recovery code'));
    expect(tester.shownWords, isNot(words));
  });

  testWidgets('starts over with new words after being left alone', (
    tester,
  ) async {
    final test = await choosePassword(tester);
    final words = tester.shownWords;

    // This is what auto-lock does.
    await tester.finish(test.vault.lock);
    await tester.see(find.textContaining('you were away for a while'));
    expect(find.textContaining('throw them away'), findsOneWidget);
    expect(find.text('Step 1 of 3: Password'), findsOneWidget);
    expect(tester.shownWords, isEmpty);
    expect(test.folder.listSync(), isEmpty);

    await tester.type('New password', testPassword);
    await tester.type('Repeat new password', testPassword);
    await tester.scrollAndTap(find.text('Continue'));
    await tester.see(find.text('Write down your recovery code'));
    expect(tester.shownWords, isNot(words));
  });

  testWidgets('moves from field to field with the keyboard', (tester) async {
    await tester.pumpApp(await TestVault.empty(tester));
    await tester.showKeyboard(field('New password'));
    tester.testTextInput.enterText(testPassword);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    tester.testTextInput.enterText(testPassword);
    await tester.testTextInput.receiveAction(TextInputAction.done);

    await tester.see(find.text('Write down your recovery code'));
  });
}
