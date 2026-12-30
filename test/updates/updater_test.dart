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
    expect(status(), 'Updates come through sync, which is off');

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
      expect(status(), 'Updates come through sync, which is off');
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
      for (final comesBack in [false, true]) {
        phone.installer.calls.clear();
        phone.installer.onPrepare = (_) async {
          await phone.vault.lock();
          if (comesBack) await phone.unlock();
        };
        await phone.updater.install();
        expect(phone.installer.calls, ['prepare 5', 'give up']);
        expect(phone.updater.installing, isNull);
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
