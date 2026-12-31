import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/appearance/appearance.dart';
import 'package:privatium/appearance/appearance_settings.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/widgets/motion.dart';

import 'support/journal_app.dart';
import 'support/rich_text.dart';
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

  group('the theme', () {
    void setDevice(WidgetTester tester, Brightness brightness) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    }

    Brightness on(WidgetTester tester, Finder page) =>
        Theme.of(tester.element(page)).brightness;

    testWidgets('goes with the device while someone writes', (tester) async {
      setDevice(tester, Brightness.light);
      await openJournal(tester);
      await tester.create();
      await tester.tap(find.byType(QuillEditor));
      await tester.pump();
      await tester.write('Salt and wind');
      final editor = tester.element(find.byType(QuillEditor));
      final focus = FocusManager.instance.primaryFocus;

      setDevice(tester, Brightness.dark);
      await tester.pumpAndSettle();
      expect(on(tester, find.byType(QuillEditor)), Brightness.dark);
      // The very same editor, and the cursor is still in it.
      expect(tester.element(find.byType(QuillEditor)), editor);
      expect(FocusManager.instance.primaryFocus, focus);
      await tester.write(' and rain');
      expect(
        find.textContaining('Salt and wind and rain', findRichText: true),
        findsOneWidget,
      );
      await tester.goBack();
    });

    testWidgets('of what is open above a page goes with it', (tester) async {
      setDevice(tester, Brightness.light);
      await openJournal(tester);
      await tester.choose(find.byTooltip('Filter'));
      final sheet = find.text('Quick notes');
      showDialog<void>(
        context: tester.element(sheet),
        builder: (_) => const AlertDialog(content: Text('A question')),
      ).ignore();
      await tester.pumpAndSettle();

      setDevice(tester, Brightness.dark);
      await tester.pumpAndSettle();
      expect(on(tester, sheet), Brightness.dark);
      expect(on(tester, find.text('A question')), Brightness.dark);
    });

    testWidgets('that someone has chosen stays', (tester) async {
      setDevice(tester, Brightness.light);
      final test = await openJournal(tester);
      await tester.finish(
        () => test.appearance.change(const Appearance(theme: ThemeMode.light)),
      );
      setDevice(tester, Brightness.dark);
      await tester.pumpAndSettle();
      expect(on(tester, newEntry), Brightness.light);
      // Also what the system draws around the page.
      expect(
        SystemChrome.latestStyle?.statusBarIconBrightness,
        Brightness.dark,
      );
    });

    testWidgets('is there before the journal is unlocked', (tester) async {
      setDevice(tester, Brightness.light);
      final test = await openJournal(tester);
      await tester.finish(
        () => test.appearance.change(
          const Appearance(theme: ThemeMode.dark, size: ReadingSize.large),
        ),
      );
      await tester.finish(test.vault.lock);
      await tester.pumpWidget(const SizedBox.shrink());
      // As after a restart.
      test.appearance = (await tester.runAsync(
        () => AppearanceSettings.load(test.appearanceFile),
      ))!;
      await tester.pumpApp(test);
      final page = find.text('Your journal is locked');
      expect(on(tester, page), Brightness.dark);
      expect(
        SystemChrome.latestStyle?.statusBarIconBrightness,
        Brightness.light,
      );
    });

    testWidgets('is no business of the journal or of sync', (tester) async {
      final test = await openJournal(tester, {
        'a': EntryContent(
          kind: EntryKind.entry,
          day: Day(2026, 9, 20),
          title: 'By the sea',
          body: plainText('We swam.'),
        ),
      });
      Future<String> journal() async {
        final meta = await tester.finish(
          () => test.database.customSelect('SELECT * FROM meta').get(),
        );
        return '${await test.everything(tester)} '
            '${[for (final row in meta) row.data]}';
      }

      final before = await journal();
      final files = test.folder.listSync().map((file) => file.path).toSet();
      await tester.finish(
        () => test.appearance.change(
          const Appearance(
            theme: ThemeMode.dark,
            font: ReadingFont.sansSerif,
            size: ReadingSize.largest,
          ),
        ),
      );
      expect(await journal(), before);
      expect(test.folder.listSync().map((file) => file.path).toSet(), files);
      expect(
        test.appearanceFile.readAsStringSync(),
        '{"theme":"dark","font":"sansSerif","size":"largest"}',
      );
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('has no black or white icons in the ${brightness.name} theme', (
      tester,
    ) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await openJournal(tester);
      await tester.pumpAndSettle();
      final settings = find.descendant(
        of: find.byTooltip(RegExp('^Settings')),
        matching: find.byType(RichText),
      );
      final page = Theme.of(tester.element(settings));
      expect(page.brightness, brightness);
      expect(
        tester.widget<RichText>(settings).text.style!.color,
        page.colorScheme.onSurfaceVariant,
      );
    });
  }

  testWidgets('has less motion on every page if a Mac asks', (tester) async {
    final test = await openJournal(tester);
    bool isStill(Finder page) =>
        MediaQuery.disableAnimationsOf(tester.element(page));
    expect(isStill(newEntry), isFalse);
    addTearDown(() => macReducesMotion.value = false);
    macReducesMotion.value = true;
    await tester.pumpAndSettle();
    expect(isStill(newEntry), isTrue);
    await tester.finish(test.vault.lock);
    await tester.pump();
    expect(isStill(find.text('Your journal is locked')), isTrue);
  });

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
