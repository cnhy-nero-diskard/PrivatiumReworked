import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/ids.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/sync/sync.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/sync/this_device.dart';
import 'package:privatium/updates/app_installer.dart';
import 'package:privatium/updates/changelog.dart';
import 'package:privatium/updates/update_download.dart';
import 'package:privatium/updates/updater.dart';
import 'package:privatium/vault/recovery_code.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/vault/vault_crypto.dart';

import 'fake_account.dart';
import 'fake_biometric_seal.dart';
import 'fake_github.dart';
import 'fake_installer.dart';
import 'memory_storage.dart';
import 'sync_device.dart';
import 'test_vault.dart';

/// The app as it is on one device: a real vault with files of its own, and sync
/// on top of it. Only its pages are missing, and Google Drive.
final class InstalledApp {
  InstalledApp._(
    this.name,
    this.folder,
    this.cache,
    this.account,
    this._crypto,
  );

  static Future<InstalledApp> on(String name, MemoryFolder shared) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Each device has its own, but they are all in this test.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final app = InstalledApp._(
      name,
      await _newFolder(),
      await _newFolder(),
      FakeAccount(shared),
      await VaultCrypto.load(),
    );
    await app._start();
    return app;
  }

  /// One with a new journal in it, which syncs.
  static Future<InstalledApp> withJournal(
    String name,
    MemoryFolder shared,
  ) async {
    final app = await on(name, shared);
    await app.setUp();
    expect(await app.sync.connect(), isNull);
    await app.synced();
    return app;
  }

  /// One that has joined the journal in [shared] by its password.
  static Future<InstalledApp> joined(String name, MemoryFolder shared) async {
    final app = await on(name, shared);
    final found = await app.sync.connect();
    await app.sync.joinWithPassword(found!, testPassword);
    await app.synced();
    return app;
  }

  static Future<Directory> _newFolder() async {
    final folder = await Directory.systemTemp.createTemp('privatium_device_');
    addTearDown(() {
      if (folder.existsSync()) folder.deleteSync(recursive: true);
    });
    return folder;
  }

  final String name;
  Directory folder;

  /// What is in here may go at any time.
  Directory cache;
  final FakeAccount account;
  final installer = FakeInstaller();

  /// Where it looks for releases from the next start on, if this is set.
  FakeGitHub? gitHub;

  /// Whether it is an app for a Mac, which is replaced by hand.
  bool isMac = false;
  final VaultCrypto _crypto;

  late Vault vault;
  late Sync sync;
  late Updater updater;
  late RecoveryCode recoveryCode;

  /// What it says about itself. Without a version, as up to 1.0.1.
  late DeviceInfo info = DeviceInfo(name: name, platform: 'test');

  /// What the updater gets to know about the app, from the next start on.
  AppVersion installed = (version: '1.1.0', build: 4);
  Changelog changelog = Changelog.parse('');
  bool isRelease = true;

  /// How far its clock is ahead.
  Duration ahead = Duration.zero;
  DateTime now() => account.folder.now.add(ahead);

  JournalDatabase get database => vault.database;
  Journal get journal => Journal(database, now: now);

  /// What starting the app does.
  Future<void> _start() async {
    final vault = this.vault = await Vault.open(
      folder: folder,
      crypto: _crypto,
      biometrics: FakeBiometricSeal(),
      settings: quickArgon2,
      now: now,
    );
    final sync = this.sync = Sync(
      vault,
      account,
      thisDevice: () async => info,
      now: now,
    )..start();
    final updater = this.updater = Updater(
      vault,
      sync,
      UpdateDownload(Directory('${cache.path}/updates')),
      isEnabled: isRelease,
      installer: isMac ? null : installer,
      releases: gitHub?.connect,
      installedVersion: () async => installed,
      changelog: () async => changelog,
      now: now,
    );
    // What the app itself does, without any pages to save.
    updater.closeJournal = () async {
      if (vault.status != VaultStatus.unlocked) {
        throw const NotInstalled(InstallProblem.cancelled);
      }
      await sync.lock();
    };
    await updater.start();
    addTearDown(() async {
      updater.stop();
      sync.stop();
      await vault.lock();
    });
  }

  /// Makes a journal, the way the setup page does.
  Future<void> setUp({String password = testPassword}) async {
    await vault.prepare(password);
    recoveryCode = vault.newJournal!.recoveryCode;
    await vault.create();
  }

  /// Ends the app at this very moment, and starts it again. Whatever it was
  /// doing doesn't get any further.
  Future<void> kill() async {
    final left = await _copyOf(folder);
    final leftInCache = await _newFolder();
    if (updates.existsSync()) {
      (await _copyOf(updates)).renameSync('${leftInCache.path}/updates');
    }
    updater.stop();
    sync.stop();
    folder = left;
    cache = leftInCache;
    await _start();
  }

  /// Where an update is until it is installed.
  Directory get updates => Directory('${cache.path}/updates');

  static Future<Directory> _copyOf(Directory folder) async {
    final copy = await _newFolder();
    try {
      for (final file in folder.listSync().whereType<File>()) {
        file.copySync('${copy.path}/${file.uri.pathSegments.last}');
      }
    } on PathNotFoundException {
      // The app has renamed it since, such as a new keyring. So this copy would
      // have some files from before that, and some from after it.
      return _copyOf(folder);
    }
    return copy;
  }

  Future<void> unlock([String password = testPassword]) async {
    await vault.unlockWithPassword(password);
    await synced();
  }

  void leave() => sync.didChangeAppLifecycleState(AppLifecycleState.inactive);
  void comeBack() => sync.didChangeAppLifecycleState(AppLifecycleState.resumed);

  /// Waits for a sync that should be running or about to.
  Future<void> synced() async {
    await until(() => sync.isOn);
    await idle();
    expect(sync.failure, isNull);
  }

  /// Waits until nothing is going on.
  Future<void> idle() async {
    for (var quiet = 0; quiet < 10; quiet++) {
      // Before a sync starts, it asks the journal a few things. It has its answer
      // to each of them before this, however busy the computer is.
      if (vault.status == VaultStatus.unlocked) await database.readMeta('');
      await Future<void>.delayed(const Duration(milliseconds: 1));
      if (sync.isRunning) quiet = 0;
    }
  }

  /// Waits until [done].
  Future<void> until(bool Function() done) async {
    for (var tries = 0; !done(); tries++) {
      if (tries == 5000) fail('Gave up waiting.');
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  /// Syncs, and expects that to work.
  Future<void> syncNow() async {
    await sync.sync();
    expect(sync.failure, isNull);
  }

  /// Writes an entry a minute later, and returns its id.
  Future<String> write(
    String text, {
    String? id,
    String title = 'Title',
    List<String> tags = const [],
    String? folder,
  }) async {
    account.folder.pass(const Duration(minutes: 1));
    final entry = id ?? newRecordId(now: now());
    await database.change(() async {
      await journal.saveEntry(
        entry,
        EntryContent(
          kind: EntryKind.entry,
          day: Day.of(now()),
          title: title,
          body: EntryBody.plain(text),
          tagIds: [for (final tag in tags) await journal.tagNamed(tag)],
          folderId: folder,
        ),
      );
    });
    return entry;
  }

  Future<void> delete(String id) async {
    account.folder.pass(const Duration(minutes: 1));
    await journal.deleteEntry(id);
  }

  /// The entries that can be seen, as "title: text".
  Future<List<String>> shown() => shownIn(database);

  Future<List<String>> everything() => everythingIn(database);
}
