import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/app.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/vault/recovery_code.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/vault/vault_crypto.dart';
import 'package:privatium/widgets/private_text_field.dart';

import 'fake_biometric_seal.dart';

/// The least work Argon2id allows, to keep the tests quick.
const quickArgon2 = Argon2Settings(memoryKib: 8, iterations: 1);

const testPassword = 'a long enough password';

/// A real vault in a temporary folder, for one widget test.
final class TestVault {
  TestVault._(this.vault, this.folder, this.biometrics);

  final Vault vault;
  final Directory folder;
  final FakeBiometricSeal biometrics;

  /// The code from setup. Only there if the vault started with a journal.
  late final RecoveryCode recoveryCode;

  File file(String name) => File('${folder.path}/$name');

  /// What the app has open, to look at and to change behind its back.
  JournalDatabase get database => vault.database;
  Journal get journal => Journal(database);

  static Future<TestVault> empty(WidgetTester tester) async {
    // Each test leaves its journal open, in a folder of its own.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final test = (await tester.runAsync(() async {
      final folder = await Directory.systemTemp.createTemp('privatium_app_');
      final biometrics = FakeBiometricSeal();
      final vault = await Vault.open(
        folder: folder,
        crypto: await VaultCrypto.load(),
        biometrics: biometrics,
        settings: quickArgon2,
      );
      return TestVault._(vault, folder, biometrics);
    }))!;
    // The journal may still be open here, which its deletion doesn't mind.
    addTearDown(() => test.folder.deleteSync(recursive: true));
    return test;
  }

  /// One with an open journal, whose password is [testPassword].
  static Future<TestVault> withJournal(WidgetTester tester) async {
    final test = await empty(tester);
    await tester.runAsync(() async {
      await test.vault.prepare(testPassword);
      test.recoveryCode = test.vault.newJournal!.recoveryCode;
      await test.vault.create();
    });
    return test;
  }
}

extension AppTester on WidgetTester {
  Future<void> pumpApp(TestVault test) async {
    // As tall as a phone, so that nothing has to be scrolled into view.
    view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    // A list from the journal ends with a timer, right after the page is gone.
    addTearDown(() => pump(Duration.zero));
    await pumpWidget(PrivatiumApp(vault: test.vault));
    await pump();
  }

  /// Pumps until [done]. The vault uses files and other isolates, which take
  /// real time that the test's own clock knows nothing about.
  Future<void> until(bool Function() done, {String? reason}) async {
    for (var tries = 0; !done(); tries++) {
      if (tries == 3000) fail('Gave up waiting: ${reason ?? 'no reason'}');
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> see(Finder finder) =>
      until(() => finder.evaluate().isNotEmpty, reason: 'to see $finder');

  /// Lets [action] finish. Timers that it starts follow the test's clock.
  ///
  /// Don't use the vault in [runAsync] once the app has used it: its queue then
  /// waits for the test's clock, which stands still in there.
  Future<T> finish<T>(Future<T> Function() action) async {
    var done = false;
    final result = action().whenComplete(() => done = true)..ignore();
    await until(() => done, reason: 'for an action to finish');
    return result;
  }

  /// Lets [action] fail, and returns what it threw.
  Future<Object?> failure(Future<void> Function() action) => finish(() async {
    try {
      await action();
    } on Exception catch (error) {
      return error;
    }
    return null;
  });

  /// Has the app quit, and returns its answer. The vault is a locked one, with a
  /// copy of the files as they are at that moment. The app would leave no more.
  /// It isn't the app's own, so it can be used in [runAsync].
  Future<(AppExitResponse, Vault)> quit(TestVault test) async {
    final files = Directory.systemTemp.createTempSync('privatium_copy_');
    addTearDown(() => files.deleteSync(recursive: true));
    final answer = await finish(() async {
      final answer = await binding.handleRequestAppExit();
      for (final file in test.folder.listSync().whereType<File>()) {
        file.copySync('${files.path}/${file.uri.pathSegments.last}');
      }
      return answer;
    });
    final left = await runAsync(
      () async => Vault.open(
        folder: files,
        crypto: await VaultCrypto.load(),
        biometrics: FakeBiometricSeal(),
      ),
    );
    return (answer, left!);
  }

  /// Taps [finder], after scrolling to it if needed.
  Future<void> scrollAndTap(Finder finder) async {
    await ensureVisible(finder);
    await pump();
    await tap(finder);
    await pump();
  }

  /// Types into the field called [label].
  Future<void> type(String label, String text) async {
    await enterText(field(label), text);
    await pump();
  }

  /// The 24 words on screen, in order.
  List<String> get shownWords {
    final numbered = RegExp(r'^(\d+)\. ([a-z]+)$');
    final words = <int, String>{};
    for (final text in widgetList<Text>(find.byType(Text))) {
      if (numbered.firstMatch(text.data ?? '') case final match?) {
        words[int.parse(match[1]!)] = match[2]!;
      }
    }
    return [for (var place = 1; place <= words.length; place++) words[place]!];
  }

  /// Answers the question for three of [words].
  Future<void> typeAskedWords(List<String> words) async {
    final label = RegExp(r'^Word (\d+)$');
    final asked = [
      for (final field in widgetList<PrivateTextField>(
        find.byType(PrivateTextField),
      ))
        field.label,
    ];
    expect(asked, hasLength(3));
    for (final each in asked) {
      await type(each, words[int.parse(label.firstMatch(each)![1]!) - 1]);
    }
  }
}

Finder field(String label) => find.widgetWithText(PrivateTextField, label);
