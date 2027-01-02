import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/app.dart';
import 'package:privatium/appearance/appearance_settings.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/sync/sync.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/sync/this_device.dart';
import 'package:privatium/updates/changelog.dart';
import 'package:privatium/updates/update_download.dart';
import 'package:privatium/updates/updater.dart';
import 'package:privatium/vault/recovery_code.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/vault/vault_crypto.dart';
import 'package:privatium/widgets/private_text_field.dart';

import 'fake_account.dart';
import 'fake_biometric_seal.dart';
import 'fake_github.dart';
import 'fake_installer.dart';
import 'memory_storage.dart';

/// The least work Argon2id allows, to keep the tests quick.
const quickArgon2 = Argon2Settings(memoryKib: 8, iterations: 1);

const testPassword = 'a long enough password';

/// A real vault in a temporary folder, for one widget test.
final class TestVault {
  TestVault._(this.vault, this.folder, this.biometrics, this.appearance);

  final Vault vault;
  final Directory folder;
  final FakeBiometricSeal biometrics;

  /// As it would be after another start of the app, if a test loads it again.
  AppearanceSettings appearance;

  /// The Google account of whoever uses the app. Nothing is in it yet.
  final account = FakeAccount(MemoryFolder()..now = DateTime.now().toUtc());
  late final sync = Sync(
    vault,
    account,
    thisDevice: () async => const DeviceInfo(
      name: 'Phone',
      platform: 'test',
      version: '1.1.0',
      build: 4,
    ),
  );

  /// Whether this is a release build, as only those take part in updates. It
  /// counts from when the app is on screen.
  bool isRelease = false;

  /// What the system says about the version of the app.
  Future<AppVersion?> Function() installed = () async =>
      (version: '1.1.0', build: 4);
  late final installer = FakeInstaller()..onCommit = _end;

  /// Where the app looks for releases, if this is set before it is on screen.
  FakeGitHub? gitHub;
  late final updater = Updater(
    vault,
    sync,
    UpdateDownload(Directory('${cache.path}/updates')),
    isEnabled: isRelease,
    installer: defaultTargetPlatform == TargetPlatform.android
        ? installer
        : null,
    releases: gitHub?.connect,
    installedVersion: installed,
    changelog: () async => changelog,
    now: () => DateTime.now().add(ahead),
  );

  /// What it says about its versions.
  Changelog changelog = Changelog.parse('');

  /// What is in here may go at any time.
  late final cache = _newCache();

  static Directory _newCache() {
    final cache = Directory.systemTemp.createTempSync('privatium_cache_');
    addTearDown(() => cache.deleteSync(recursive: true));
    return cache;
  }

  /// How far the clock of the updater is ahead.
  Duration ahead = Duration.zero;

  /// The code from setup. Only there if the vault started with a journal.
  late final RecoveryCode recoveryCode;

  File file(String name) => File('${folder.path}/$name');

  /// Where [appearance] is kept.
  File get appearanceFile => File('${folder.path}.appearance.json');

  /// What the app has open, to look at and to change behind its back.
  JournalDatabase get database => vault.database;
  Journal get journal => Journal(database);

  /// Keeps every change waiting until it is released.
  ({Future<void> holding, void Function() release}) holdStorage() {
    final released = Completer<void>();
    return (
      holding: database.change(() => released.future),
      release: released.complete,
    );
  }

  /// A copy of the files from the moment the app ended.
  Directory? _left;
  bool get ended => _left != null;

  /// Stands in for the end of the app. What still happens after this wouldn't,
  /// so the files are copied right away.
  Future<void> _end() async {
    if (ended) return;
    final left = Directory.systemTemp.createTempSync('privatium_left_');
    addTearDown(() => left.deleteSync(recursive: true));
    for (final file in folder.listSync().whereType<File>()) {
      file.copySync('${left.path}/${file.uri.pathSegments.last}');
    }
    _left = left;
  }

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
      // Next to the vault, and not in it.
      final appearance = File('${folder.path}.appearance.json');
      addTearDown(() {
        if (appearance.existsSync()) appearance.deleteSync();
      });
      return TestVault._(
        vault,
        folder,
        biometrics,
        await AppearanceSettings.load(appearance),
      );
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
    test.sync.start();
    addTearDown(test.sync.stop);
    unawaited(test.updater.start());
    addTearDown(test.updater.stop);
    await pumpWidget(
      PrivatiumApp(
        vault: test.vault,
        sync: test.sync,
        updater: test.updater,
        appearance: test.appearance,
        end: test._end,
      ),
    );
    await pump();
  }

  /// Pumps until [done]. The vault uses files and other isolates, which take
  /// real time that the test's own clock knows nothing about. That one moves by
  /// [step] each time, so how far it gets depends on how fast the computer is.
  Future<void> until(
    bool Function() done, {
    String? reason,
    Duration step = const Duration(milliseconds: 20),
  }) async {
    for (var tries = 0; !done(); tries++) {
      if (tries == 3000) fail('Gave up waiting: ${reason ?? 'no reason'}');
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await pump(step);
    }
  }

  Future<void> see(Finder finder) =>
      until(() => finder.evaluate().isNotEmpty, reason: 'to see $finder');

  /// Lets [time] go by, and what takes real time go on.
  Future<void> wait(Duration time) => finish(() => Future.delayed(time));

  /// Lets [action] finish. Timers that it starts follow the test's clock.
  ///
  /// Don't use the vault in [runAsync] once the app has used it: its queue then
  /// waits for the test's clock, which stands still in there.
  Future<T> finish<T>(
    Future<T> Function() action, {
    Duration step = const Duration(milliseconds: 20),
  }) async {
    var done = false;
    final result = action().whenComplete(() => done = true)..ignore();
    await until(() => done, reason: 'for an action to finish', step: step);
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

  /// Asks the app to quit, as Cmd+Q does. It says no, even if it will: while it
  /// waits for the answer, Flutter takes another Cmd+Q for a yes.
  Future<void> askToQuit() async => expect(
    await finish(binding.handleRequestAppExit),
    AppExitResponse.cancel,
  );

  /// Quits the app, and returns what it [left] behind.
  Future<Vault> quit(
    TestVault test, {
    Duration step = const Duration(milliseconds: 20),
  }) async {
    await askToQuit();
    return left(test, step: step);
  }

  /// Waits for the app to end, and returns a locked vault with what it left
  /// behind. It isn't the app's own, so it can be used in [runAsync].
  ///
  /// The app sends the last changes before it ends, but only for so long. A test
  /// of what was sent has no time go by, with a [step] of zero. Or it would find
  /// nothing if the computer is slow.
  Future<Vault> left(
    TestVault test, {
    Duration step = const Duration(milliseconds: 20),
  }) async {
    await until(() => test.ended, reason: 'for the app to end', step: step);
    return (await runAsync(
      () async => Vault.open(
        folder: test._left!,
        crypto: await VaultCrypto.load(),
        biometrics: FakeBiometricSeal(),
      ),
    ))!;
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
