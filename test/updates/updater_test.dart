import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/sync/sync_engine.dart' show OtherJournal;
import 'package:privatium/updates/app_installer.dart';
import 'package:privatium/updates/changelog.dart';
import 'package:privatium/updates/update_download.dart';
import 'package:privatium/updates/update_note.dart';
import 'package:privatium/updates/update_sender.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/widgets/update_status.dart';

import '../support/fake_github.dart';
import '../support/import_files.dart';
import '../support/installed_app.dart';
import '../support/memory_storage.dart';
import '../support/test_vault.dart' show testPassword;
import '../support/updates.dart';

void main() {
  late MemoryFolder shared;
  late InstalledApp phone;

  setUp(() async {
    shared = MemoryFolder();
    phone = await InstalledApp.withJournal('Phone', shared);
  });

  String status() => updateStatus(phone.updater);

  /// Sends [apk] from [app], as the page on a Mac does, and returns its note.
  Future<UpdateNote> sendFrom(InstalledApp app, Uint8List apk) async {
    final file = await UpdateFile.read(FakeFile(apk));
    await UpdateSender(app.sync.openFolder()!, app.vault.sealer).send(file);
    return file.note;
  }

  test('an app is up to date until a newer one is sent', () async {
    expect(phone.updater.update, isNull);
    expect(status(), 'Up to date');

    final note = shared.putUpdate(phone.vault.sealer, version: '1.2.0');
    expect(phone.updater.update, isNull, reason: 'nobody has looked yet');
    await phone.syncNow();
    expect(phone.updater.update, note);
    expect(status(), 'Version 1.2.0 is available');
  });

  test('whoever shows that is told right away', () async {
    final said = <String>{};
    phone.updater.addListener(() => said.add(status()));
    shared.putUpdate(phone.vault.sealer);
    // The rest of the sync takes its time.
    phone.account.after = (request) {
      if (request == 'list') said.clear();
      if (request.startsWith('write ops')) {
        expect(said, contains('Version 1.2.0 is available'));
      }
    };
    await phone.write('one');
    await phone.syncNow();
    expect(phone.account.requests.last, startsWith('write ops'));
  });

  test('the same version is no update, and neither is an older one', () async {
    for (final build in [4, 3, 1]) {
      shared.putUpdate(phone.vault.sealer, version: '9.0.0', build: build);
      await phone.syncNow();
      expect(phone.updater.update, isNull, reason: 'build $build');
      expect(status(), 'Up to date');
    }
  });

  test('it is still known without a connection', () async {
    final note = shared.putUpdate(phone.vault.sealer);
    await phone.syncNow();
    phone.account.isOffline = true;
    await phone.vault.lock();
    expect(phone.updater.update, isNull);
    await phone.vault.unlockWithPassword(testPassword);
    await phone.idle();
    expect(phone.updater.update, note);

    // Also by an app that was ended, until it is that version itself.
    await phone.kill();
    await phone.vault.unlockWithPassword(testPassword);
    await phone.idle();
    expect(phone.updater.update, note);
    phone.installed = (version: '1.2.0', build: 5);
    await phone.kill();
    await phone.vault.unlockWithPassword(testPassword);
    await phone.idle();
    expect(phone.updater.update, isNull);
    expect(status(), 'Up to date');
  });

  test('if nobody can read what was sent, it says so', () async {
    shared.putUpdate(phone.vault.sealer);
    shared['update.enc'].bytes[100] ^= 1;
    await phone.syncNow();
    expect(phone.updater.update, isNull);
    expect(phone.updater.isUnreadable, isTrue);
    expect(status(), "The last update can't be read, and has to be sent again");

    shared.removeUpdates();
    await phone.syncNow();
    expect(phone.updater.isUnreadable, isFalse);
    expect(status(), 'Up to date');
  });

  test('without sync, nobody knows', () async {
    shared.putUpdate(phone.vault.sealer);
    await phone.syncNow();
    await phone.sync.turnOff();
    expect(phone.updater.update, isNull);
    expect(status(), 'Not looking for updates, as sync is off');

    await phone.sync.connect();
    await phone.synced();
    expect(status(), 'Version 1.2.0 is available');
  });

  test('it is not up to date if others have a newer version', () async {
    final keyring = shared['keyring.enc'];
    final before = keyring.bytes;
    keyring.bytes = utf8.encode('{"format": "privatium-keyring-v2"}');
    await phone.sync.sync();
    expect(phone.sync.failure, isA<KeyringUnreadable>());
    expect(phone.updater.isBehind, isTrue);
    expect(status(), 'Another device has a newer version');

    // Once it is there, that is what counts.
    shared.putUpdate(phone.vault.sealer);
    await phone.sync.sync();
    expect(status(), 'Version 1.2.0 is available');

    keyring.bytes = before;
    await phone.syncNow();
    expect(phone.updater.isBehind, isFalse);
  });

  test('another journal has updates of its own', () async {
    final other = await InstalledApp.withJournal('Mac', MemoryFolder());
    final note = other.account.folder.putUpdate(other.vault.sealer);
    await other.syncNow();
    expect(other.updater.update, note);

    // Now it becomes part of the one on the phone.
    other.account.folder = shared;
    await other.sync.turnOff();
    final found = await other.sync.connect();
    await other.sync.joinWithPassword(
      found!,
      testPassword,
      ownPassword: testPassword,
    );
    await other.synced();
    expect(other.updater.update, isNull);
    expect(updateStatus(other.updater), 'Up to date');
  });

  group('with another journal in the same Google Drive,', () {
    late InstalledApp other;

    setUp(() async {
      other = await InstalledApp.withJournal('Mac', MemoryFolder());
    });

    test('its folder gets none of the updates from here', () async {
      shared.putUpdate(phone.vault.sealer);
      await phone.syncNow();
      expect(status(), 'Version 1.2.0 is available');

      // Someone has removed Privatium from there, and the other one came first.
      shared.files.clear();
      other.account.folder = shared;
      await other.sync.turnOff();
      await other.sync.connect();
      await other.synced();
      Map<String, String> contents() => {
        for (final file in shared.files) file.name: base64Encode(file.bytes),
      };
      for (final hasUpdate in [false, true]) {
        if (hasUpdate) shared.putUpdate(other.vault.sealer);
        final before = contents();
        await expectLater(
          sendFrom(phone, apkOf(version: '1.3.0', build: 6)),
          throwsA(isA<OtherJournal>()),
        );
        expect(contents(), before);

        // Nor does anyone here hear of what is in there.
        await phone.sync.sync();
        expect(phone.sync.failure, isA<OtherJournal>());
        expect(phone.updater.update, isNull);
        expect(phone.updater.isUnreadable, isFalse);
        expect(status(), 'Up to date');
      }
    });

    test('what that has left here can be replaced', () async {
      // Version 1.1.0 did that.
      shared.putUpdate(other.vault.sealer);
      await phone.syncNow();
      expect(
        status(),
        "The last update can't be read, and has to be sent again",
      );
      final note = await sendFrom(phone, apkOf());
      await phone.syncNow();
      expect(phone.updater.update, note);
    });
  });

  group('a download', () {
    late UpdateNote note;

    /// Where it stops, until that is released.
    late Completer<void> held;

    setUp(() async {
      note = shared.putUpdate(phone.vault.sealer);
      await phone.syncNow();
      phone.account.requests.clear();
      held = Completer<void>();
    });

    void holdAt(int bytes) =>
        phone.account.beforePart = (_, at) => at == bytes ? held.future : null;

    /// What was asked for of the update itself.
    Iterable<String> asked() => phone.account.requests
        .where((request) => request.startsWith('download'))
        .map((request) => request.split(' ').last);

    /// What is on the device, and how much of it.
    Map<String, int> kept() => {
      if (phone.updates.existsSync())
        for (final file in phone.updates.listSync().whereType<File>())
          file.uri.pathSegments.last.split('.').last: file.lengthSync(),
    };

    Future<void> ready() => phone.until(() => phone.updater.isReady);

    /// Starts it, and waits until [bytes] are here.
    Future<void> begin({required int bytes}) async {
      holdAt(bytes);
      unawaited(phone.updater.download());
      await phone.until(() => phone.updater.arrived == bytes);
      expect(status(), 'Downloading version 1.2.0');
    }

    test('only begins if someone wants it', () async {
      await phone.syncNow();
      expect(asked(), isEmpty);
      expect(phone.updater.isWanted, isFalse);

      await phone.updater.download();
      expect(asked(), ['0']);
      expect(status(), 'Version 1.2.0 is ready to install');
      expect(phone.updater.isWanted, isFalse);
      expect(kept(), {'apk': note.size});
      // Once is enough.
      await phone.updater.download();
      await phone.syncNow();
      expect(asked(), ['0']);
    });

    test('goes on after the journal was locked', () async {
      await begin(bytes: 4000);
      await phone.vault.lock();
      expect(phone.updater.isDownloading, isFalse);
      phone.account.beforePart = null;
      await phone.unlock();
      await ready();
      expect(asked(), ['0', '4000']);
      expect(kept(), {'apk': note.size});
      expect(phone.updater.isWanted, isFalse);
    });

    test('goes on after the app has ended', () async {
      await begin(bytes: 4000);
      await phone.kill();
      phone.account.beforePart = null;
      expect(phone.updater.isDownloading, isFalse);
      await phone.unlock();
      await ready();
      expect(asked(), ['0', '4000']);
      expect(kept(), {'apk': note.size});
    });

    test('is not in the way of anything else', () async {
      await begin(bytes: 4000);
      await phone.write('Meanwhile');
      await phone.syncNow();
      expect(shared.ops, isNotEmpty);
      expect(await phone.shown(), ['Title: Meanwhile']);
      expect(phone.updater.arrived, 4000);
      held.complete();
      await ready();
      expect(asked(), ['0']);
    });

    test('goes on once there is a connection again', () async {
      for (final again in [phone.sync.sync, () => phone.updater.download()]) {
        var isLost = true;
        phone.account.beforePart = (_, at) => isLost && at == 4000
            ? throw const StorageException(StorageProblem.offline)
            : null;
        phone.account.requests.clear();
        await phone.updater.download();
        expect(status(), "Version 1.2.0 isn't all here yet");
        expect(phone.updater.problem, isA<StorageException>());
        expect(kept(), {'part': 4000});

        // Not before, or it would try all the time.
        phone.account.isOffline = true;
        await phone.sync.sync();
        await phone.idle();
        expect(asked(), ['0']);

        isLost = false;
        phone.account.isOffline = false;
        await again();
        await ready();
        expect(asked(), ['0', '4000']);
        expect(phone.updater.problem, isNull);
        await phone.updater.cancel();
      }
    });

    test('can be cancelled, and then it is as before', () async {
      await begin(bytes: 4000);
      await phone.updater.cancel();
      expect(kept(), isEmpty);
      expect(status(), 'Version 1.2.0 is available');
      expect(phone.updater.problem, isNull);
      phone.account.beforePart = null;
      await phone.syncNow();
      await phone.kill();
      await phone.unlock();
      await phone.idle();
      expect(asked(), ['0']);
      expect(status(), 'Version 1.2.0 is available');

      // Someone can want it again right after that.
      final updater = phone.updater;
      await begin(bytes: 4000);
      unawaited(updater.cancel());
      phone.account.beforePart = null;
      await updater.download();
      expect(asked(), ['0', '0', '0']);
      expect(kept(), {'apk': note.size});
      // Even when it is ready.
      await updater.cancel();
      expect(kept(), isEmpty);
      expect(status(), 'Version 1.2.0 is available');
    });

    test('ends if there is an even newer version', () async {
      await begin(bytes: 4000);
      shared.putUpdate(phone.vault.sealer, version: '1.3.0', build: 6);
      await phone.syncNow();
      expect(status(), 'Version 1.3.0 is available');
      await phone.until(() => kept().isEmpty);
      await phone.syncNow();
      await phone.kill();
      phone.account.beforePart = null;
      await phone.unlock();
      await phone.idle();
      expect(asked(), ['0']);
      expect(status(), 'Version 1.3.0 is available');

      // Or if that one is complete.
      await phone.updater.download();
      expect(kept(), hasLength(1));
      shared.putUpdate(phone.vault.sealer, version: '1.4.0', build: 7);
      await phone.syncNow();
      expect(status(), 'Version 1.4.0 is available');
      await phone.until(() => kept().isEmpty);
    });

    test('of something else is not tried again by itself', () async {
      final apk = shared['update.000000000005.apk'];
      apk.bytes[100] ^= 1;
      await phone.updater.download();
      expect(phone.updater.problem, isA<UpdateDamaged>());
      expect(status(), 'Version 1.2.0 is available');
      expect(kept(), isEmpty);
      await phone.syncNow();
      expect(asked(), ['0']);

      apk.bytes[100] ^= 1;
      await phone.updater.download();
      expect(phone.updater.problem, isNull);
      expect(status(), 'Version 1.2.0 is ready to install');
    });

    test('works again once the Mac has sent the same once more', () async {
      const name = 'update.000000000006.apk';
      final apk = apkOf(version: '1.3.0', build: 6);
      final note = await sendFrom(phone, apk);
      await phone.syncNow();
      for (final (change, goesOn) in [
        (() => shared.remove(name), true),
        (() => shared[name].bytes[100] ^= 1, false),
      ]) {
        change();
        for (var times = 0; times < 2; times++) {
          await phone.updater.download();
          expect(phone.updater.isReady, isFalse);
          expect(
            updateProblem(phone.updater.problem!),
            contains('send it again from the Mac'),
          );
        }
        expect(await sendFrom(phone, apk), note);
        await phone.syncNow();
        // Nobody has to wait for one that never came. But it doesn't get all of
        // something wrong again and again.
        if (!goesOn) await phone.updater.download();
        await phone.until(() => phone.updater.isReady);
        expect(phone.updater.problem, isNull);
        expect(status(), 'Version 1.3.0 is ready to install');
        await phone.updater.cancel();
      }
    });

    test('does not begin if this Android is too old for it', () async {
      shared.putUpdate(
        phone.vault.sealer,
        version: '1.3.0',
        build: 6,
        android: 37,
      );
      await phone.syncNow();
      // The setting for that wouldn't help either.
      phone.installer.allows = false;
      await phone.updater.download();
      expect(
        phone.updater.problem,
        isA<NotInstalled>().having(
          (it) => it.problem,
          'problem',
          InstallProblem.systemTooOld,
        ),
      );
      expect(phone.updater.needsPermission, isFalse);
      expect(phone.updater.isWanted, isFalse);
      expect(status(), 'Version 1.3.0 is available');
      await phone.syncNow();
      expect(asked(), isEmpty);

      phone.installer
        ..level = 37
        ..allows = true;
      await phone.updater.download();
      expect(phone.updater.problem, isNull);
      expect(status(), 'Version 1.3.0 is ready to install');
    });

    test('is only needed once', () async {
      await phone.updater.download();
      await phone.kill();
      await phone.unlock();
      await phone.idle();
      expect(status(), 'Version 1.2.0 is ready to install');
      expect(asked(), ['0']);

      // Unless Android has needed the space.
      await phone.vault.lock();
      phone.updates.deleteSync(recursive: true);
      await phone.unlock();
      await phone.idle();
      expect(status(), 'Version 1.2.0 is available');
    });

    test('waits while sync is off', () async {
      await begin(bytes: 4000);
      await phone.sync.turnOff();
      expect(status(), 'Not looking for updates, as sync is off');
      phone.account.beforePart = null;
      await phone.updater.download();
      expect(asked(), ['0']);
      await phone.sync.connect();
      await phone.synced();
      await ready();
      expect(asked(), ['0', '4000']);
    });

    test('shows that someone wants it after all', () async {
      await phone.updater.later();
      expect(phone.updater.isOffered, isFalse);
      await begin(bytes: 4000);
      expect(phone.updater.isOffered, isTrue);
      await phone.vault.lock();
      await phone.unlock();
      expect(phone.updater.isOffered, isTrue);
    });

    test('is nothing for a debug build', () async {
      phone.isRelease = false;
      await phone.kill();
      await phone.unlock();
      await phone.updater.download();
      expect(asked(), isEmpty);
      expect(kept(), isEmpty);
    });
  });

  group('while Android lets it install nothing', () {
    setUp(() async {
      shared.putUpdate(phone.vault.sealer);
      await phone.syncNow();
      phone.account.requests.clear();
      phone.installer.allows = false;
    });

    Iterable<String> asked() => phone.account.requests.where(
      (request) => request.startsWith('download'),
    );

    /// Taps "Update", and goes to the setting.
    Future<void> goToSetting() async {
      await phone.updater.download();
      expect(phone.updater.needsPermission, isTrue);
      await phone.updater.askToAllow();
    }

    test('an update only says so, and downloads nothing', () async {
      await phone.updater.download();
      expect(phone.updater.needsPermission, isTrue);
      expect(phone.updater.isWanted, isFalse);
      expect(status(), 'Version 1.2.0 is available');
      await phone.syncNow();
      await phone.vault.lock();
      await phone.unlock();
      await phone.idle();
      expect(phone.updater.needsPermission, isFalse);
      expect(phone.installer.calls, isEmpty);
      expect(asked(), isEmpty);
    });

    test('it goes on by itself once that is allowed', () async {
      phone.installer.inSetting = () => phone.installer.allows = true;
      await goToSetting();
      expect(phone.installer.calls, ['ask']);
      expect(phone.updater.needsPermission, isFalse);
      expect(status(), 'Version 1.2.0 is ready to install');
      expect(asked(), hasLength(1));

      // It doesn't ask when there is no need to.
      await phone.updater.cancel();
      await phone.updater.download();
      expect(phone.installer.calls, ['ask']);
      expect(status(), 'Version 1.2.0 is ready to install');
    });

    test('it is as before if someone says no', () async {
      phone.installer.inSetting = () async {
        // Not even if there is a connection meanwhile.
        await phone.syncNow();
        expect(phone.updater.isDownloading, isFalse);
      };
      await goToSetting();
      expect(phone.updater.needsPermission, isFalse);
      expect(phone.updater.isWanted, isFalse);
      expect(phone.updater.isOffered, isTrue);
      expect(status(), 'Version 1.2.0 is available');

      // Whatever happens to the setting later.
      phone.installer.allows = true;
      await phone.syncNow();
      await phone.kill();
      await phone.unlock();
      await phone.idle();
      expect(asked(), isEmpty);
      expect(phone.installer.calls, ['ask']);
    });

    /// Goes to the setting, where the app ends.
    Future<void> endInSetting() async {
      phone.installer.inSetting = () => Completer<void>().future;
      await phone.updater.download();
      unawaited(phone.updater.askToAllow());
      await phone.until(() => phone.installer.calls.isNotEmpty);
      await phone.kill();
    }

    test('it goes on after Android has ended the app for that', () async {
      await endInSetting();
      phone.installer.allows = true;
      await phone.unlock();
      await phone.until(() => phone.updater.isReady);
      expect(phone.installer.calls, ['ask']);
      expect(asked(), hasLength(1));
    });

    test('it does not ask again if that did not change it', () async {
      await endInSetting();
      await phone.unlock();
      await phone.idle();
      expect(phone.updater.isWanted, isFalse);
      expect(status(), 'Version 1.2.0 is available');

      phone.installer.allows = true;
      await phone.vault.lock();
      await phone.unlock();
      await phone.idle();
      expect(asked(), isEmpty);
      expect(phone.installer.calls, ['ask']);
    });

    test('someone may lock the journal in the meantime', () async {
      phone.installer.inSetting = () async {
        await phone.vault.lock();
        phone.installer.allows = true;
        await phone.unlock();
      };
      await goToSetting();
      await phone.until(() => phone.updater.isReady);
      expect(asked(), hasLength(1));
    });

    test('an even newer version has to be wanted by itself', () async {
      phone.installer.inSetting = () async {
        shared.putUpdate(phone.vault.sealer, version: '1.3.0', build: 6);
        await phone.syncNow();
        phone.installer.allows = true;
      };
      await goToSetting();
      await phone.syncNow();
      expect(status(), 'Version 1.3.0 is available');
      expect(phone.updater.isWanted, isFalse);
      expect(asked(), isEmpty);
    });
  });

  group('an install', () {
    late UpdateNote note;

    setUp(() async {
      note = shared.putUpdate(phone.vault.sealer);
      await phone.syncNow();
      await phone.updater.download();
    });

    test('begins with what was sent, and ends with a closed journal', () async {
      late File given;
      phone.installer.onPrepare = (apk) {
        given = apk;
        expect(phone.vault.status, VaultStatus.unlocked);
        expect(status(), 'About to install version 1.2.0');
      };
      phone.installer.onCommit = () =>
          expect(phone.vault.status, VaultStatus.locked);
      // Twice is once.
      await Future.wait([phone.updater.install(), phone.updater.install()]);
      expect(phone.installer.calls, ['prepare 5', 'commit 1']);
      expect(phone.updater.installing, '1.2.0');
      expect('${sha256.convert(given.readAsBytesSync())}', note.sha256);
    });

    test('needs all of an update', () async {
      await phone.updater.cancel();
      await phone.updater.install();
      expect(phone.installer.calls, isEmpty);
      expect(phone.vault.status, VaultStatus.unlocked);
    });

    test('does not go on if the journal was locked meanwhile', () async {
      phone.installer.onGiveUp = () =>
          Future<void>.delayed(const Duration(milliseconds: 20));
      for (final comesBack in [false, true]) {
        phone.installer.calls.clear();
        phone.installer.onPrepare = (_) async {
          await phone.vault.lock();
          if (comesBack) await phone.unlock();
        };
        await phone.updater.install();
        await phone.until(() => phone.updater.installing == null);
        expect(phone.installer.calls, ['prepare 5', 'give up']);
        expect(phone.vault.status, switch (comesBack) {
          true => VaultStatus.unlocked,
          false => VaultStatus.locked,
        });
        if (!comesBack) await phone.unlock();
        await phone.idle();
        expect(status(), 'Version 1.2.0 is ready to install');
      }
    });
  });

  group('after an update', () {
    /// Ends the app and starts another version of it, as Android does.
    Future<void> replace(String version, int build) async {
      const news = {'1.3.0': 'Three.', '1.2.0': 'Two.', '1.1.0': 'One.'};
      phone.installed = (version: version, build: build);
      // It knows nothing of later ones.
      phone.changelog = Changelog.parse(
        [
          for (final MapEntry(:key, :value) in news.entries)
            if (key.compareTo(version) <= 0) '## $key\n\n- $value\n',
        ].join('\n'),
      );
      await phone.kill();
    }

    List<String> news() => [
      for (final (:version, :news) in phone.updater.news) '$version: $news',
    ];

    test('it says once what is new', () async {
      await replace('1.2.0', 5);
      await phone.unlock();
      expect(news(), ['1.2.0: • Two.']);
      for (final close in [phone.vault.lock, phone.kill]) {
        await close();
        expect(news(), isEmpty);
        await phone.unlock();
        expect(news(), isEmpty);
      }
    });

    test('it stays until someone has closed it', () async {
      await replace('1.2.0', 5);
      await phone.unlock();
      await phone.syncNow();
      expect(news(), hasLength(1));
      phone.updater.closeNews();
      expect(news(), isEmpty);
    });

    test('what is new in a version that was skipped is there too', () async {
      await replace('1.3.0', 6);
      await phone.unlock();
      expect(news(), ['1.3.0: • Three.', '1.2.0: • Two.']);
    });

    test('there is nothing to compare a journal with at first', () async {
      // A new one was all that this phone had until now.
      expect(news(), isEmpty);
      // One from 1.0.1 has never heard of this.
      await phone.database.deleteMeta('update.seen');
      await phone.kill();
      await phone.unlock();
      expect(news(), isEmpty);
      await replace('1.2.0', 5);
      await phone.unlock();
      expect(news(), ['1.2.0: • Two.']);
    });

    test('its APK is gone before the journal is open', () async {
      shared.putUpdate(phone.vault.sealer);
      await phone.syncNow();
      await phone.updater.download();
      // Another start of the old version leaves it alone.
      await phone.kill();
      await phone.unlock();
      await phone.idle();
      expect(phone.updater.isReady, isTrue);

      await replace('1.2.0', 5);
      await phone.until(() => phone.updates.listSync().isEmpty);
      expect(phone.vault.status, VaultStatus.locked);
      await phone.unlock();
      await phone.idle();
      expect(status(), 'Up to date');
    });

    test('an install that never happened is given up', () async {
      shared.putUpdate(phone.vault.sealer);
      await phone.syncNow();
      await phone.updater.download();
      await phone.updater.install();
      expect(phone.installer.sessions, {1});
      await phone.kill();
      await phone.until(() => phone.installer.sessions.isEmpty);
      expect(phone.installer.calls, ['prepare 5', 'commit 1', 'give up']);
      expect(phone.vault.status, VaultStatus.locked);
      expect(phone.updater.installing, isNull);
    });
  });

  group('on GitHub,', () {
    late FakeGitHub gitHub;

    setUp(() => gitHub = FakeGitHub());

    /// Waits until nothing is going on any more.
    Future<void> quiet() async {
      await phone.idle();
      await phone.until(() => !phone.updater.isLooking);
      await phone.idle();
    }

    /// Locks the journal and opens it again, [after] some time.
    Future<void> reopen({Duration after = Duration.zero}) async {
      await phone.vault.lock();
      phone.ahead += after;
      await phone.vault.unlockWithPassword(testPassword);
      await quiet();
    }

    /// Starts an app that looks there, and opens its journal.
    Future<void> start({bool syncs = false}) async {
      if (!syncs) await phone.sync.turnOff();
      phone.gitHub = gitHub;
      await phone.kill();
      await phone.vault.unlockWithPassword(testPassword);
      await quiet();
    }

    /// What is on the device, and how much of it.
    Map<String, int> kept() => {
      if (phone.updates.existsSync())
        for (final file in phone.updates.listSync().whereType<File>())
          file.uri.pathSegments.last.split('.').last: file.lengthSync(),
    };

    Future<void> ready() => phone.until(() => phone.updater.isReady);

    /// Downloads until [bytes] are here, and then waits until what this returns
    /// is completed.
    Future<Completer<void>> begin({int bytes = 4000}) async {
      final held = Completer<void>();
      final reached = Completer<void>();
      gitHub.beforePart = (at) {
        // Only this time, as it goes on from there later.
        if (at != bytes || reached.isCompleted) return null;
        reached.complete();
        return held.future;
      };
      unawaited(phone.updater.download());
      await reached.future;
      await phone.until(() => phone.updater.arrived == bytes);
      return held;
    }

    /// Downloads until the connection is lost after 4,000 bytes.
    Future<void> lose() async {
      gitHub.beforePart = (at) =>
          at == 4000 ? throw const SocketException('Lost') : null;
      await phone.updater.download();
      gitHub.beforePart = null;
      expect(kept(), {'part': 4000});
    }

    Iterable<String> driveDownloads() => phone.account.requests
        .where((request) => request.startsWith('download'))
        .map((request) => request.split(' ').last);

    tearDown(() => expect(gitHub.open, 0, reason: 'all is closed again'));

    test('a newer release is found without sync', () async {
      final note = gitHub.release();
      await start();
      expect(phone.sync.isOn, isFalse);
      expect(phone.updater.isConnected, isTrue);
      expect(phone.updater.update, note);
      expect(phone.updater.isFromGitHub, isTrue);
      expect(phone.updater.isOffered, isTrue);
      expect(status(), 'Version 1.2.0 is available');
      expect(gitHub.looks, 1);

      // Nothing else happens before someone wants it.
      expect(gitHub.asksForApk, isEmpty);
      expect(kept(), isEmpty);
      await phone.updater.download();
      expect(status(), 'Version 1.2.0 is ready to install');
      expect(kept(), {'apk': note.size});
      await phone.updater.install();
      expect(phone.installer.calls, ['prepare 5', 'commit 1']);
    });

    test(
      'a look during prepare keeps the APK until install is taken back',
      () async {
        final note = gitHub.release();
        await start();
        await phone.updater.download();
        final preparing = Completer<void>();
        final continuePrepare = Completer<void>();
        phone.installer.onPrepare = (_) {
          preparing.complete();
          return continuePrepare.future;
        };

        final installing = phone.updater.install();
        await preparing.future;
        final newer = gitHub.release(version: '1.3.0', build: 6);
        await phone.updater.lookNow();
        expect(phone.updater.installing, '1.2.0');
        expect(kept(), {'apk': note.size});

        continuePrepare.complete();
        await installing;
        expect(kept(), {'apk': note.size});
        await phone.kill();
        await reopen();
        expect(phone.updater.update, newer);
        expect(kept(), isEmpty);
      },
    );

    test('a failed take back does not block another release', () async {
      gitHub.release();
      await start();
      await phone.updater.download();
      await phone.updater.install();
      expect(phone.vault.status, VaultStatus.locked);

      var fail = true;
      phone.installer.onGiveUp = () {
        if (fail) {
          fail = false;
          throw const NotInstalled(InstallProblem.other);
        }
      };
      final newer = gitHub.release(version: '1.3.0', build: 6);
      await reopen();
      await phone.until(() => phone.updater.installing == null);
      await phone.updater.lookNow();

      expect(phone.updater.update, newer);
      expect(phone.updater.installing, isNull);
      expect(status(), 'Version 1.3.0 is available');
    });

    test('it is found the next day, and asked no more than that', () async {
      gitHub.release(version: '1.1.0', build: 4);
      await start();
      expect(gitHub.looks, 1);
      expect(phone.updater.update, isNull);
      expect(phone.updater.hasAnswer, isTrue);
      expect(status(), 'Up to date');

      final note = gitHub.release();
      await reopen(after: const Duration(hours: 1));
      await phone.kill();
      await reopen(after: const Duration(hours: 22, minutes: 59));
      expect(gitHub.looks, 1);
      expect(phone.updater.update, isNull);
      await reopen(after: const Duration(minutes: 1));
      expect(gitHub.looks, 2);
      expect(phone.updater.update, note);

      // That is still known without asking again, also after another start.
      gitHub.isOffline = true;
      final asked = gitHub.requests.length;
      await reopen(after: const Duration(hours: 1));
      expect(phone.updater.update, note);
      await phone.kill();
      await reopen();
      expect(phone.updater.update, note);
      expect(gitHub.requests, hasLength(asked));
      // Until it is that version itself.
      phone.installed = (version: '1.2.0', build: 5);
      await phone.kill();
      await reopen();
      expect(phone.updater.update, isNull);
      expect(status(), 'Up to date');
    });

    test('without a connection, the next unlock tries again', () async {
      gitHub
        ..release()
        ..isOffline = true;
      await start(syncs: true);
      expect(phone.updater.update, isNull);
      expect(phone.updater.lookProblem, isNull, reason: 'nobody has asked');
      // Sync doesn't mind.
      await phone.write('one');
      await phone.syncNow();
      expect(shared.ops, isNotEmpty);

      gitHub.isOffline = false;
      await phone.syncNow();
      expect(gitHub.looks, 0);
      await reopen(after: const Duration(minutes: 1));
      expect(gitHub.looks, 1);
      expect(phone.updater.update, isNotNull);
    });

    test(
      'a response without a note counts for timing, not as an answer',
      () async {
        await start();
        expect(gitHub.looks, 1);
        expect(phone.updater.lookedAt, isNull);
        expect(phone.updater.hasAnswer, isFalse);
        expect(status(), 'No answer from GitHub yet');

        await reopen(after: const Duration(hours: 23));
        expect(gitHub.looks, 1);
        await reopen(after: const Duration(hours: 1));
        expect(gitHub.looks, 2);
        expect(phone.updater.lookedAt, isNull);
        expect(phone.updater.hasAnswer, isFalse);
      },
    );

    test('a clock that was wrong does not stop it for years', () async {
      gitHub.release();
      phone.ahead = const Duration(days: 900);
      await start();
      expect(gitHub.looks, 1);
      await reopen();
      expect(gitHub.looks, 1);
      phone.ahead = Duration.zero;
      await reopen();
      expect(gitHub.looks, 2);
      await reopen();
      expect(gitHub.looks, 2);
    });

    test('a response counts at lock', () async {
      gitHub.release();
      await phone.sync.turnOff();
      phone.gitHub = gitHub;
      await phone.kill();
      await phone.idle();
      expect(gitHub.requests, isEmpty);
      await phone.updater.lookNow();
      await phone.updater.lookOnGitHub(true);
      expect(gitHub.requests, isEmpty);

      // And what was asked is over when it locks.
      final held = Completer<void>();
      final responseReceived = Completer<void>();
      gitHub.beforePart = (_) {
        if (!responseReceived.isCompleted) responseReceived.complete();
        return held.future;
      };
      await phone.vault.unlockWithPassword(testPassword);
      await phone.until(() => phone.updater.isLooking);
      await responseReceived.future;
      await phone.vault.lock();
      expect(gitHub.open, 0);
      held.complete();
      await phone.idle();
      expect(phone.updater.isLooking, isFalse);
      gitHub.beforePart = null;
      for (var unlock = 0; unlock < 5; unlock++) {
        await reopen(after: const Duration(hours: 1));
      }
      expect(gitHub.looks, 1);
      expect(phone.updater.update, isNull);
      await reopen(after: const Duration(hours: 19));
      expect(gitHub.looks, 2);
      expect(phone.updater.update, isNotNull);
    });

    test('a bad answer leaves what was known', () async {
      final note = gitHub.release();
      await start();
      final lookedAt = phone.updater.lookedAt;
      for (final (index, change) in [
        () => gitHub.say('not a note'),
        () => gitHub.say({...note.toJson(), 'news': 'a' * 70000}),
        () => gitHub.say({...note.toJson(), 'build': -6}),
        () => gitHub.files.remove('v1.2.0/update.json'),
        () => gitHub.before = (_) => FakeGitHub.answer(429),
        () => gitHub.before = (_) => throw StateError('Made up'),
        () =>
            gitHub.before = (_) =>
                FakeGitHub.sendOn('https://example.com/note'),
      ].indexed) {
        change();
        final looks = gitHub.looks;
        await reopen(after: const Duration(days: 1));
        // Without an HTTP response, the next unlock tries again.
        await reopen();
        expect(gitHub.looks, looks + (index == 5 ? 2 : 1));
        expect(phone.updater.update, note);
        expect(phone.updater.lookedAt, lookedAt);
        expect(status(), 'Version 1.2.0 is available');
      }
    });

    test('nor does it matter if the journal has nonsense about it', () async {
      final note = gitHub.release();
      await start();
      for (final row in ['', '[]', '{"note": {}, "at": "then"}']) {
        await phone.database.writeMeta('update.github', row);
        final looks = gitHub.looks;
        await reopen();
        expect(gitHub.looks, looks + 1);
        expect(phone.updater.update, note);
      }
    });

    test('someone can look at any time', () async {
      gitHub.release(version: '1.1.0', build: 4);
      await start();
      final note = gitHub.release();
      final looking = phone.updater.lookNow();
      expect(phone.updater.isLooking, isTrue);
      // Twice is once.
      await phone.updater.lookNow();
      await looking;
      expect(phone.updater.isLooking, isFalse);
      expect(gitHub.looks, 2);
      expect(phone.updater.update, note);
      expect(phone.updater.lookedAt, phone.now());

      // That counts for the day, too.
      await reopen(after: const Duration(hours: 23));
      expect(gitHub.looks, 2);
    });

    test('and hears if that did not work', () async {
      gitHub.isOffline = true;
      await start();
      expect(phone.updater.hasAnswer, isFalse);
      await phone.updater.lookNow();
      expect(phone.updater.lookProblem, isA<StorageException>());
      expect(phone.updater.hasAnswer, isFalse);
      expect(phone.updater.lookedAt, isNull);

      gitHub
        ..isOffline = false
        ..release();
      await phone.updater.lookNow();
      expect(phone.updater.lookProblem, isNull);
      expect(phone.updater.update, isNotNull);

      // Only until the journal locks.
      gitHub.isOffline = true;
      await phone.updater.lookNow();
      expect(phone.updater.lookProblem, isNotNull);
      await reopen();
      expect(phone.updater.lookProblem, isNull);
    });

    group('together with Google Drive,', () {
      test('the higher build number counts', () async {
        final sent = shared.putUpdate(phone.vault.sealer);
        final released = gitHub.release(version: '1.3.0', build: 6);
        await start(syncs: true);
        expect(phone.updater.update, released);
        expect(phone.updater.isFromGitHub, isTrue);
        await phone.updater.download();
        expect(gitHub.asksForApk, [0]);
        expect(driveDownloads(), isEmpty);
        expect(kept(), {'apk': released.size});

        // The other way around, and back to the first one.
        final next = shared.putUpdate(
          phone.vault.sealer,
          version: '1.4.0',
          build: 7,
        );
        await phone.syncNow();
        expect(phone.updater.update, next);
        expect(phone.updater.isFromGitHub, isFalse);
        expect(phone.updater.isReady, isFalse);
        await phone.until(() => kept().isEmpty);
        await phone.updater.download();
        expect(driveDownloads(), ['0']);
        expect(gitHub.asksForApk, [0]);

        gitHub.takeDown('1.3.0');
        shared.removeUpdates();
        shared.putUpdate(phone.vault.sealer);
        await phone.syncNow();
        expect(phone.updater.update, released, reason: 'as GitHub said last');
        await phone.updater.lookOnGitHub(false);
        expect(phone.updater.update, sent);
      });

      test('the one from Google Drive does if they are the same', () async {
        gitHub.release();
        final sent = shared.putUpdate(phone.vault.sealer);
        await start(syncs: true);
        expect(phone.updater.update, sent);
        expect(phone.updater.isFromGitHub, isFalse);
        await phone.updater.download();
        expect(status(), 'Version 1.2.0 is ready to install');
        expect(driveDownloads(), ['0']);
        expect(gitHub.asksForApk, isEmpty);
      });

      test('"Later" is about both', () async {
        gitHub.release();
        await start(syncs: true);
        await phone.updater.later();
        expect(phone.updater.isOffered, isFalse);
        final sent = shared.putUpdate(
          phone.vault.sealer,
          news: '• Said in another way.',
        );
        await phone.syncNow();
        expect(phone.updater.update, sent);
        expect(phone.updater.isOffered, isFalse);

        gitHub.release(version: '1.3.0', build: 6);
        await phone.updater.lookNow();
        expect(phone.updater.isOffered, isTrue);
      });

      test('the rest of a download can come from there', () async {
        final note = gitHub.release();
        await start(syncs: true);
        await lose();
        shared.putUpdate(phone.vault.sealer, news: '• In other words.');
        await phone.syncNow();
        await ready();
        expect(gitHub.asksForApk, [0]);
        expect(driveDownloads(), ['4000']);
        expect(kept(), {'apk': note.size});
        expect(phone.updater.problem, isNull);
      });

      test('also if it is still going on', () async {
        final note = gitHub.release();
        await start(syncs: true);
        await begin();
        shared.putUpdate(phone.vault.sealer);
        await phone.syncNow();
        await ready();
        expect(gitHub.open, 0);
        expect(gitHub.asksForApk, [0]);
        expect(driveDownloads(), ['4000']);
        expect(kept(), {'apk': note.size});
      });

      test('a download from there is not lost to an older release', () async {
        gitHub.release();
        shared.putUpdate(phone.vault.sealer, version: '1.3.0', build: 6);
        await start(syncs: true);
        phone.account.beforePart = (_, at) => at == 4000
            ? throw const StorageException(StorageProblem.offline)
            : null;
        await phone.updater.download();
        expect(kept(), {'part': 4000});

        // GitHub's is known first, each time that the journal is opened.
        phone.account
          ..beforePart = null
          ..isOffline = true;
        for (final again in [reopen, phone.kill, reopen]) {
          await again();
        }
        expect(kept(), {'part': 4000});
        expect(phone.updater.isWanted, isTrue);
        phone.account.isOffline = false;
        await phone.syncNow();
        await ready();
        expect(driveDownloads(), ['0', '4000']);
        expect(gitHub.asksForApk, isEmpty);
      });

      test('nor because sync is off for a while', () async {
        gitHub.release(version: '1.1.0', build: 4);
        shared.putUpdate(phone.vault.sealer);
        await start(syncs: true);
        phone.account.beforePart = (_, at) => at == 4000
            ? throw const StorageException(StorageProblem.offline)
            : null;
        await phone.updater.download();
        phone.account.beforePart = null;
        await phone.sync.turnOff();
        expect(status(), 'Up to date');
        await reopen();
        expect(kept(), {'part': 4000});
        await phone.sync.connect();
        await phone.synced();
        await ready();
        expect(driveDownloads(), ['0', '4000']);
      });
    });

    group('a download', () {
      late UpdateNote note;

      setUp(() async {
        note = gitHub.release();
        await start();
      });

      test('goes on after the next unlock, without looking first', () async {
        await begin();
        await phone.vault.lock();
        expect(gitHub.open, 0);
        await reopen();
        await ready();
        expect(gitHub.asksForApk, [0, 4000]);
        expect(gitHub.looks, 1);
        expect(kept(), {'apk': note.size});

        // So it does if the app has ended.
        await phone.updater.cancel();
        await begin();
        await phone.kill();
        await reopen();
        await ready();
        expect(gitHub.asksForApk, [0, 4000, 0, 4000]);
        expect(phone.updater.isWanted, isFalse);
      });

      test('goes on when someone tries again, and not before', () async {
        await lose();
        expect(phone.updater.problem, isA<StorageException>());
        expect(phone.updater.isProblemFromGitHub, isTrue);
        expect(status(), "Version 1.2.0 isn't all here yet");
        await phone.updater.lookNow();
        await phone.idle();
        expect(gitHub.asksForApk, [0]);
        await phone.updater.download();
        expect(gitHub.asksForApk, [0, 4000]);
        expect(phone.updater.isReady, isTrue);
        expect(phone.updater.problem, isNull);
      });

      test('of a release that is gone asks for another one', () async {
        final older = gitHub.release(version: '1.2.1', build: 6);
        gitHub.release(version: '1.3.0', build: 7);
        await phone.updater.lookNow();
        gitHub.takeDown('1.3.0', before: '1.2.1');
        final looks = gitHub.looks;
        await phone.updater.download();
        await quiet();
        expect(gitHub.looks, looks + 1);
        expect(phone.updater.update, older);
        expect(phone.updater.isWanted, isFalse);
        expect(phone.updater.problem, isNull);

        // If there is none, it says so, and doesn't ask all the time.
        gitHub.takeDown('1.2.1');
        await phone.updater.download();
        await quiet();
        expect(gitHub.looks, looks + 2);
        expect(
          phone.updater.problem,
          isA<StorageException>().having(
            (it) => it.problem,
            'problem',
            StorageProblem.missing,
          ),
        );
        expect(phone.updater.update, older);
      });

      test('an automatic retry only looks again when due', () async {
        gitHub.files.remove('v1.2.0/Privatium-1.2.0+5.apk');
        await phone.updater.download();
        await quiet();
        expect(gitHub.looks, 2, reason: 'the tap asks once after the 404');
        expect(phone.updater.isWanted, isTrue);

        for (var unlock = 0; unlock < 5; unlock++) {
          await reopen(after: const Duration(hours: 1));
        }
        expect(gitHub.looks, 2);

        await reopen(after: const Duration(hours: 19));
        expect(gitHub.looks, 3, reason: 'the 24-hour interval has passed');
      });

      test('ends if there is an even newer release', () async {
        await begin();
        final newer = gitHub.release(version: '1.3.0', build: 6);
        await phone.updater.lookNow();
        expect(phone.updater.update, newer);
        expect(phone.updater.isDownloading, isFalse);
        expect(phone.updater.isWanted, isFalse);
        await phone.until(() => kept().isEmpty);
      });

      test('of something else is deleted, and can be tried again', () async {
        const name = 'v1.2.0/Privatium-1.2.0+5.apk';
        final apk = gitHub.files[name]!;
        gitHub.files[name] = Uint8List.fromList(apk)..[100] ^= 1;
        await phone.updater.download();
        expect(phone.updater.problem, isA<UpdateDamaged>());
        expect(phone.updater.isProblemFromGitHub, isTrue);
        expect(kept(), isEmpty);
        await reopen();
        expect(gitHub.asksForApk, [0]);
        gitHub.files[name] = apk;
        await phone.updater.download();
        expect(phone.updater.isReady, isTrue);
      });

      test('with another key is deleted before Android sees it', () async {
        await phone.updater.download();
        phone.installer.onPrepare = (_) =>
            throw const NotInstalled(InstallProblem.otherKey);
        await phone.updater.install();
        expect(phone.installer.calls, isNot(contains(startsWith('commit'))));
        expect(phone.updater.problem, isA<NotInstalled>());
        expect(phone.updater.isProblemFromGitHub, isTrue);
        expect(phone.updater.isReady, isFalse);
        await phone.until(() => kept().isEmpty);
      });

      test('waits for the setting of Android, also if it restarts', () async {
        phone.installer.allows = false;
        await phone.updater.download();
        expect(phone.updater.needsPermission, isTrue);
        expect(gitHub.asksForApk, isEmpty);
        phone.installer.inSetting = () => Completer<void>().future;
        unawaited(phone.updater.askToAllow());
        await phone.until(() => phone.installer.calls.isNotEmpty);
        await phone.kill();
        phone.installer.allows = true;
        await reopen();
        await ready();
        expect(gitHub.asksForApk, [0]);
      });

      test('does not begin while the setting is open', () async {
        phone.installer.allows = false;
        await phone.updater.download();
        phone.installer.inSetting = () async {
          // Now the same is in Google Drive.
          await phone.sync.connect();
          shared.putUpdate(phone.vault.sealer);
          await phone.syncNow();
          expect(phone.updater.isFromGitHub, isFalse);
          expect(phone.updater.isDownloading, isFalse);
          expect(driveDownloads(), isEmpty);
        };
        await phone.updater.askToAllow();
        expect(phone.updater.isWanted, isFalse);
        await phone.syncNow();
        expect(driveDownloads(), isEmpty);
      });
    });

    group('if that is turned off,', () {
      test('nothing connects to it on any later day', () async {
        gitHub.release();
        await start(syncs: true);
        expect(phone.updater.looksOnGitHub, isTrue);
        await phone.updater.lookOnGitHub(false);
        expect(phone.updater.looksOnGitHub, isFalse);
        expect(phone.updater.update, isNull);
        final asked = gitHub.requests.length;

        for (var day = 0; day < 3; day++) {
          await reopen(after: const Duration(days: 1));
          await phone.updater.lookNow();
          await phone.updater.download();
          await phone.kill();
        }
        await reopen();
        expect(gitHub.requests, hasLength(asked));
        expect(phone.updater.looksOnGitHub, isFalse);

        // The Mac can still send one.
        final sent = shared.putUpdate(phone.vault.sealer);
        await phone.syncNow();
        expect(phone.updater.update, sent);
        await phone.updater.download();
        expect(phone.updater.isReady, isTrue);
        expect(gitHub.requests, hasLength(asked));
      });

      test('a download from there ends, and leaves nothing', () async {
        gitHub.release();
        await start();
        await begin();
        await phone.updater.lookOnGitHub(false);
        expect(gitHub.open, 0);
        expect(phone.updater.update, isNull);
        expect(phone.updater.isOffered, isFalse);
        expect(phone.updater.isDownloading, isFalse);
        expect(phone.updater.isConnected, isFalse);
        await phone.until(() => kept().isEmpty);

        // Nor does it come back by itself when it is on again.
        await phone.updater.lookOnGitHub(true);
        await quiet();
        expect(phone.updater.isWanted, isFalse);
        expect(status(), 'Version 1.2.0 is available');
        expect(gitHub.asksForApk, [0]);
        expect(gitHub.looks, 1, reason: 'the answer is from today');

        // The same goes for one that is complete.
        await phone.updater.download();
        expect(kept(), contains('apk'));
        await phone.updater.lookOnGitHub(false);
        expect(phone.updater.isReady, isFalse);
        await phone.until(() => kept().isEmpty);
        await phone.updater.install();
        expect(phone.installer.calls, isEmpty);
      });

      test('a response counts while off', () async {
        gitHub.release();
        final held = Completer<void>();
        var hasResponded = false;
        gitHub.beforePart = (_) {
          hasResponded = true;
          return held.future;
        };
        await phone.sync.turnOff();
        phone.gitHub = gitHub;
        await phone.kill();
        await phone.vault.unlockWithPassword(testPassword);
        await phone.until(() => hasResponded);
        expect(phone.updater.isLooking, isTrue);
        await phone.updater.lookOnGitHub(false);
        expect(phone.updater.isLooking, isFalse);
        expect(gitHub.open, 0);
        held.complete();
        await phone.idle();
        expect(phone.updater.update, isNull);

        // Turning it on again doesn't ask twice in a day.
        gitHub.beforePart = null;
        await phone.updater.lookOnGitHub(true);
        expect(phone.updater.update, isNull);
        expect(gitHub.looks, 1);
        await reopen(after: const Duration(hours: 24));
        expect(phone.updater.update, isNotNull);
        expect(gitHub.looks, 2);
      });

      test('before a response, it looks once it is on again', () async {
        gitHub.release();
        final held = Completer<void>();
        gitHub.before = (_) async {
          await held.future;
          return null;
        };
        await phone.sync.turnOff();
        phone.gitHub = gitHub;
        await phone.kill();
        await phone.vault.unlockWithPassword(testPassword);
        await phone.until(() => gitHub.looks == 1);
        await phone.updater.lookOnGitHub(false);
        expect(gitHub.open, 0);
        held.complete();
        await phone.idle();
        expect(phone.updater.update, isNull);
        expect(gitHub.looks, 1);

        gitHub.before = null;
        await phone.updater.lookOnGitHub(true);
        expect(phone.updater.update, isNotNull);
        expect(gitHub.looks, 2);
      });

      test('a download from Google Drive goes on', () async {
        gitHub.release();
        shared.putUpdate(phone.vault.sealer);
        await start(syncs: true);
        final held = Completer<void>();
        phone.account.beforePart = (_, at) => at == 4000 ? held.future : null;
        unawaited(phone.updater.download());
        await phone.until(() => phone.updater.arrived == 4000);
        await phone.updater.lookOnGitHub(false);
        held.complete();
        await ready();
        expect(driveDownloads(), ['0']);
      });

      test('it is so on this device only', () async {
        await start(syncs: true);
        await phone.updater.lookOnGitHub(false);
        await phone.syncNow();
        final other = await InstalledApp.on('Another phone', shared);
        other.gitHub = gitHub;
        await other.kill();
        final found = await other.sync.connect();
        await other.sync.joinWithPassword(found!, testPassword);
        await other.synced();
        await other.until(() => !other.updater.isLooking);
        expect(other.updater.looksOnGitHub, isTrue);
        // Nor does this one forget it without sync.
        await phone.sync.turnOff();
        await reopen();
        expect(phone.updater.looksOnGitHub, isFalse);
      });
    });

    test('a Mac and a debug build never connect to it', () async {
      gitHub.release();
      for (final change in [
        () => phone.isMac = true,
        () => phone
          ..isMac = false
          ..isRelease = false,
      ]) {
        change();
        await start();
        await phone.updater.lookNow();
        await phone.updater.lookOnGitHub(true);
        await phone.updater.download();
        await reopen(after: const Duration(days: 2));
        expect(phone.updater.canLookOnGitHub, isFalse);
        expect(phone.updater.looksOnGitHub, isFalse);
        expect(phone.updater.isConnected, isFalse);
        expect(phone.updater.update, isNull);
        expect(gitHub.requests, isEmpty);
      }
    });
  });

  test('a build that takes no part in it knows nothing', () async {
    shared.putUpdate(phone.vault.sealer);
    phone.isRelease = false;
    await phone.kill();
    await phone.unlock();
    expect(phone.sync.update, isNotNull);
    expect(phone.updater.update, isNull);
    expect(phone.updater.installed, (version: '1.1.0', build: 4));

    shared['update.enc'].bytes[100] ^= 1;
    await phone.syncNow();
    expect(phone.updater.isUnreadable, isFalse);
  });
}
