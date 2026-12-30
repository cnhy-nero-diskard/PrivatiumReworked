// None of these should ever take long.
@Timeout(Duration(seconds: 20))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/sync/drive_storage.dart';
import 'package:privatium/sync/google_client.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/sync/sync.dart';
import 'package:privatium/sync/sync_engine.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/vault.dart';

import '../support/fake_account.dart';
import '../support/fake_drive.dart';
import '../support/installed_app.dart';
import '../support/memory_storage.dart';
import '../support/sync_device.dart' show shownIn;
import '../support/test_vault.dart';

void main() {
  late MemoryFolder shared;
  setUp(() => shared = MemoryFolder());

  group('before anyone has signed in', () {
    test('nothing is asked of the account', () async {
      final app = await InstalledApp.on('Phone', shared);
      await app.setUp();
      await app.write('Something');
      await app.sync.sync();
      await app.sync.lock();
      await app.vault.unlockWithPassword(testPassword);
      await pumpEventQueue();
      expect(app.sync.isOn, isFalse);
      expect(app.sync.lastDone, isNull);
      expect(app.account.asked, 0);
      expect(app.account.opened, isEmpty);
    });

    test('they can decide not to', () async {
      final app = await InstalledApp.on('Phone', shared);
      await app.setUp();
      app.account.answer = () async => null;
      expect(await app.sync.connect(), isNull);
      expect(app.sync.isOn, isFalse);
      expect(shared.files, isEmpty);
    });

    test('it can fail, and nothing has changed', () async {
      final app = await InstalledApp.on('Phone', shared);
      await app.setUp();
      app.account.answer = () async =>
          throw const StorageException(StorageProblem.offline);
      await expectLater(app.sync.connect(), throwsA(isA<StorageException>()));
      app.account
        ..answer = (() async => FakeAccount.secret)
        ..isOffline = true;
      await expectLater(app.sync.connect(), throwsA(isA<StorageException>()));
      expect(app.sync.isOn, isFalse);
      app.account.isOffline = false;
      expect(await app.sync.connect(), isNull);
      expect(app.sync.isOn, isTrue);
    });

    test('they are not kept waiting if the journal locks', () async {
      final app = await InstalledApp.on('Phone', shared);
      await app.setUp();
      final answer = Completer<String?>();
      app.account.answer = () => answer.future;
      final connecting = app.sync.connect();
      await app.vault.lock();
      app.sync.cancelConnect();
      expect(app.account.wasCancelled, isTrue);
      answer.complete(FakeAccount.secret);
      expect(await connecting, isNull);
      expect(shared.files, isEmpty);
      await app.vault.unlockWithPassword(testPassword);
      await pumpEventQueue();
      expect(app.sync.isOn, isFalse);
    });
  });

  group('when connecting is cancelled', () {
    /// Nothing has been turned on or sent, now or later.
    Future<void> expectNothing(InstalledApp app, {int files = 0}) async {
      await app.idle();
      expect(app.sync.isOn, isFalse);
      expect(app.sync.failure, isNull);
      expect(shared.files, hasLength(files));
      await app.vault.lock();
      await app.vault.unlockWithPassword(testPassword);
      await app.idle();
      expect(app.sync.isOn, isFalse);
      expect(shared.files, hasLength(files));
    }

    test('after the sign-in, nothing is turned on', () async {
      final app = await InstalledApp.on('Phone', shared);
      await app.setUp();
      await app.write('Something');
      final asked = Completer<void>();
      final answer = Completer<void>();
      app.account.wait = () {
        if (!asked.isCompleted) asked.complete();
        return answer.future;
      };
      final connecting = app.sync.connect();
      await asked.future;
      app.sync.cancelConnect();
      // Nobody has to wait for the answer.
      expect(await connecting, isNull);
      expect(app.account.opened.single.isClosed, isTrue);
      answer.complete();
      await expectNothing(app);

      app.account.wait = null;
      expect(await app.sync.connect(), isNull);
      await app.synced();
      expect(shared.ops, hasLength(1));
    });

    test('while they sign in, whatever comes back', () async {
      final app = await InstalledApp.on('Phone', shared);
      await app.setUp();
      for (final fails in [false, true]) {
        final answer = Completer<String?>();
        app.account.answer = () => answer.future;
        final connecting = app.sync.connect();
        app.sync.cancelConnect();
        fails
            ? answer.completeError(
                const StorageException(StorageProblem.refused),
              )
            : answer.complete(FakeAccount.secret);
        expect(await connecting, isNull);
        expect(app.account.opened, isEmpty);
        await expectNothing(app);
      }
    });

    test('at any moment, it is all or nothing', () async {
      final app = await InstalledApp.on('Phone', shared);
      await app.setUp();
      var cancelled = 0;
      for (var turns = 0; ; turns++) {
        var isDone = false;
        final connecting = app.sync.connect().whenComplete(() => isDone = true);
        for (var turn = 0; turn < turns && !isDone; turn++) {
          await Future<void>.delayed(Duration.zero);
        }
        if (isDone) break;
        app.sync.cancelConnect();
        cancelled++;
        expect(await connecting, isNull);
        await expectNothing(app);
      }
      expect(cancelled, greaterThan(1));
      await app.synced();
      expect(app.sync.isOn, isTrue);
    });

    test('another journal that was found is not offered', () async {
      await InstalledApp.withJournal('Phone', shared);
      final files = shared.files.length;
      final app = await InstalledApp.on('Mac', shared);
      await app.setUp();
      app.account.after = (request) {
        if (request == 'read keyring.enc') app.sync.cancelConnect();
      };
      expect(await app.sync.connect(), isNull);
      app.account.after = null;
      await expectNothing(app, files: files);
      expect(await app.sync.connect(), isNotNull);
    });

    test('a sync that is on stays as it was', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      app.account.after = (request) {
        if (request == 'read keyring.enc') app.sync.cancelConnect();
      };
      expect(await app.sync.connect(), isNull);
      app.account.after = null;
      expect(app.sync.isOn, isTrue);
      await app.write('Something');
      await app.vault.lock();
      await app.unlock();
      expect(shared.ops, hasLength(1));
    });
  });

  group('once someone has signed in', () {
    test('the journal is sent, and again whenever it is opened', () async {
      final app = await InstalledApp.on('Phone', shared);
      await app.setUp();
      await app.write('Before');
      final seen = <bool>[];
      app.sync.addListener(() => seen.add(app.sync.isRunning));
      expect(await app.sync.connect(), isNull);
      await app.synced();
      expect(app.sync.isOn, isTrue);
      expect(app.sync.lastDone, isNotNull);
      expect(seen, containsAllInOrder([true, false]));
      expect(shared.ops, hasLength(1));
      expect(app.sync.devices.values.single, app.info);

      await app.write('After');
      await app.vault.lock();
      expect(app.sync.isOn, isFalse);
      expect(app.sync.lastDone, isNull);
      await app.unlock();
      await app.until(() => shared.ops.length == 2);
      // Also after the app was started again.
      await app.write('Later');
      await app.kill();
      await app.unlock();
      await app.until(() => shared.ops.length == 3);
      expect(app.account.asked, 1);
    });

    test('an update shows here at once, and elsewhere after a sync', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      final other = await InstalledApp.joined('Mac', shared);
      final id = app.sync.deviceId!;
      expect(other.sync.devices[id]!.version, isNull);

      await app.vault.lock();
      app
        ..info = const DeviceInfo(
          name: 'Phone',
          platform: 'test',
          version: '1.1.0',
          build: 4,
        )
        ..account.isOffline = true;
      await app.vault.unlockWithPassword(testPassword);
      await app.until(() => app.sync.failure != null);
      expect(app.sync.devices[id], app.info);
      await other.syncNow();
      expect(other.sync.devices[id]!.version, isNull);

      app.account.isOffline = false;
      await app.syncNow();
      await other.syncNow();
      for (final each in [app, other]) {
        expect(each.sync.devices[id], app.info);
        expect(each.sync.devices, hasLength(2));
      }
    });

    test('what gets into the account is only in the journal', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      final files = app.folder.listSync(recursive: true).whereType<File>();
      expect(files, hasLength(2));
      for (final file in [
        for (final file in files) file.readAsBytesSync(),
        for (final file in shared.files) file.bytes,
      ]) {
        expect(latin1.decode(file), isNot(contains(FakeAccount.secret)));
      }
      await app.vault.lock();
      expect(
        latin1.decode(File('${app.folder.path}/journal.db').readAsBytesSync()),
        isNot(contains(FakeAccount.secret)),
      );
    });

    test('a failure is there to see until it works again', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      final last = app.sync.lastDone;
      await app.write('On the train');
      app.account.isOffline = true;
      await app.sync.sync();
      expect(
        app.sync.failure,
        isA<StorageException>().having(
          (error) => error.problem,
          'problem',
          StorageProblem.offline,
        ),
      );
      expect(app.sync.isRunning, isFalse);
      expect(app.sync.lastDone, last);
      app.account.isOffline = false;
      shared.pass(const Duration(hours: 1));
      await app.syncNow();
      expect(app.sync.lastDone!.isAfter(last!), isTrue);
      expect(shared.ops, hasLength(1));
    });

    test('there is one sync at a time, and then once more', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      var running = 0;
      var most = 0;
      app.account
        ..requests.clear()
        ..before = ((request) => most = most < ++running ? running : most)
        ..after = ((_) => running--);
      await Future.wait([for (var i = 0; i < 5; i++) app.sync.sync()]);
      expect(most, 1);
      // The first one, and one for all that came while it was running.
      expect(app.account.requests, ['list', 'list']);
      await app.sync.sync();
      expect(app.account.requests, hasLength(3));
    });

    test('a new password goes out at once', () async {
      final a = await InstalledApp.withJournal('Phone', shared);
      bool isThere() =>
          listEquals(shared['keyring.enc'].bytes, a.vault.sharedKeyring());
      expect(isThere(), isTrue);
      await a.vault.changePassword(current: testPassword, next: 'the next one');
      expect(isThere(), isFalse);
      await a.until(isThere);
      await a.vault.useRecoveryCode(
        await a.vault.newRecoveryCode(password: 'the next one'),
      );
      expect(isThere(), isFalse);
      await a.until(isThere);
      await a.synced();
      expect(a.sync.failure, isNull);
    });

    test('it can be turned off, and on again', () async {
      final a = await InstalledApp.withJournal('Phone', shared);
      final b = await InstalledApp.joined('Mac', shared);
      await a.write('One');
      await a.syncNow();
      final files = [...shared.names];
      await a.sync.turnOff();
      expect(a.sync.isOn, isFalse);
      expect(a.account.opened.last.isClosed, isTrue);
      expect(shared.names, files);

      await a.write('Two');
      a.account.requests.clear();
      await a.sync.sync();
      await a.vault.lock();
      await a.vault.unlockWithPassword(testPassword);
      await pumpEventQueue();
      expect(a.sync.isOn, isFalse);
      expect(a.account.requests, isEmpty);

      expect(await a.sync.connect(), isNull);
      await a.synced();
      await b.syncNow();
      expect(await b.shown(), ['Title: One', 'Title: Two']);
      // It is still the same device.
      expect(b.sync.devices, hasLength(2));
    });

    test('turning it off ends what it is doing', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      await app.write('Something');
      late Future<void> off;
      app.account.before = (request) {
        if (request.startsWith('write ops.')) off = app.sync.turnOff();
      };
      await app.sync.sync();
      await off;
      await app.idle();
      expect(app.sync.failure, isNull);
      app.account.before = null;
      await app.sync.connect();
      await app.synced();
      expect(shared.ops, hasLength(1));
    });

    test('a build that cannot sign in leaves it alone', () async {
      final app = await InstalledApp.withJournal('Mac', shared);
      app.account.isAvailable = false;
      await app.vault.lock();
      await app.vault.unlockWithPassword(testPassword);
      await pumpEventQueue();
      expect(app.sync.isAvailable, isFalse);
      expect(app.sync.isOn, isFalse);
      app.account.isAvailable = true;
      await app.vault.lock();
      await app.unlock();
      expect(app.sync.isOn, isTrue);
    });
  });

  group('when the journal locks', () {
    test('a sync ends, and the next one goes on from there', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      await app.write('Something');
      late Future<void> locked;
      app.account.before = (request) {
        if (request.startsWith('write ops.')) locked = app.vault.lock();
      };
      await app.sync.sync();
      await locked;
      expect(app.vault.status, VaultStatus.locked);
      expect(app.account.opened.last.isClosed, isTrue);
      expect(app.sync.failure, isNull);
      app.account.before = null;
      await app.unlock();
      final b = await InstalledApp.joined('Mac', shared);
      expect(await b.shown(), ['Title: Something']);
    });

    test('by hand, what was written still goes out', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      final id = await app.write('Something');
      app.account.requests.clear();
      final locking = app.sync.lock();
      await app.until(() => app.vault.status == VaultStatus.locked);
      expect(app.vault.lockedByHand, isTrue);
      // The key is gone by now, and nothing needs it.
      expect(app.vault.holdsKey, isFalse);
      await locking;
      await app.sync.sent;
      expect(shared.ops, hasLength(1));
      expect(app.account.requests, ['list', startsWith('write ops.')]);
      expect(app.account.opened.last.isClosed, isTrue);

      // The journal finds out that it has arrived, and doesn't send it twice.
      await app.unlock();
      await app.syncNow();
      expect(shared.ops, hasLength(1));
      await app.write('More', id: id);
      await app.syncNow();
      final b = await InstalledApp.joined('Mac', shared);
      expect(await b.shown(), ['Title: More']);
    });

    test('by hand, nothing is asked if there is nothing to send', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      app.account.requests.clear();
      await app.sync.lock();
      await app.sync.sent;
      expect(app.vault.status, VaultStatus.locked);
      expect(app.account.requests, isEmpty);
    });

    test('by hand, and nothing gets through, it is kept', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      await app.write('One');
      app.account.isOffline = true;
      await app.sync.lock();
      await app.sync.sent;
      expect(shared.ops, isEmpty);
      app.account.isOffline = false;
      await app.unlock();
      await app.syncNow();
      final b = await InstalledApp.joined('Mac', shared);
      expect(await b.shown(), ['Title: One']);
    });

    test('by hand, and the folder is another one by now', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      await app.write('Something');
      shared.files.clear();
      await app.sync.lock();
      await app.sync.sent;
      expect(shared.files, isEmpty);
    });

    test('and is opened again at once, the two do not mix', () async {
      final app = await InstalledApp.withJournal('Phone', shared);
      final arrived = Completer<void>();
      for (var i = 0; i < 3; i++) {
        await app.write('Entry $i');
      }
      app.account.before = (request) {
        if (request.startsWith('write ops.') && !arrived.isCompleted) {
          arrived.complete();
        }
      };
      await app.sync.lock();
      await arrived.future;
      await app.unlock();
      await app.syncNow();
      final b = await InstalledApp.joined('Mac', shared);
      expect(await b.shown(), hasLength(3));
      expect(await b.everything(), await app.everything());
    });
  });

  group('on a device without a journal', () {
    test('there may be none in the account either', () async {
      final app = await InstalledApp.on('Mac', shared);
      await expectLater(app.sync.connect(), throwsA(isA<NoJournalFound>()));
      expect(app.vault.status, VaultStatus.empty);
      expect(shared.files, isEmpty);
    });

    test('the one in the account may be damaged or too new', () async {
      await InstalledApp.withJournal('Phone', shared);
      final app = await InstalledApp.on('Mac', shared);
      for (final (file, isNewer) in [
        ('damaged', false),
        ('{"format": "privatium-keyring-v2"}', true),
      ]) {
        shared['keyring.enc'].bytes = utf8.encode(file);
        await expectLater(
          app.sync.connect(),
          throwsA(
            isA<KeyringUnreadable>().having(
              (error) => error.isNewer,
              'newer',
              isNewer,
            ),
          ),
        );
      }
      expect(app.vault.status, VaultStatus.empty);
    });

    test('a wrong password leaves everything as it was', () async {
      final a = await InstalledApp.withJournal('Phone', shared);
      await a.write('Something');
      await a.syncNow();
      final app = await InstalledApp.on('Mac', shared);
      final found = (await app.sync.connect())!;
      await expectLater(
        app.sync.joinWithPassword(found, 'a guess'),
        throwsA(isA<WrongPassword>()),
      );
      expect(app.vault.status, VaultStatus.empty);
      expect(app.folder.listSync(), isEmpty);
      // It goes on from there.
      await app.sync.joinWithPassword(found, testPassword);
      await app.synced();
      expect(await app.shown(), ['Title: Something']);
      expect(app.sync.isOn, isTrue);
      expect(
        {for (final device in app.sync.devices.values) device.name},
        {'Phone', 'Mac'},
      );
      await app.vault.lock();
      await app.unlock();
      expect(app.account.asked, 1);
    });
  });

  group('on a device with another journal', () {
    late InstalledApp a;
    late InstalledApp b;

    setUp(() async {
      a = await InstalledApp.withJournal('Phone', shared);
      await a.write('From the phone');
      await a.syncNow();
      b = await InstalledApp.on('Mac', shared);
      await b.setUp(password: 'the password of the Mac');
      await b.write('From the Mac');
    });

    test('nothing happens without the password of the first', () async {
      final files = [...shared.names];
      final found = await b.sync.connect();
      expect(found, isNotNull);
      expect(b.sync.isOn, isFalse);
      await expectLater(
        b.sync.joinWithPassword(
          found!,
          'the password of the Mac',
          ownPassword: 'the password of the Mac',
        ),
        throwsA(isA<WrongPassword>()),
      );
      expect(b.sync.failure, isNull);
      expect(await b.shown(), ['Title: From the Mac']);
      expect(shared.names, files);
    });

    test('a damaged keyring does not make the folder its own', () async {
      shared['keyring.enc'].bytes = utf8.encode('damaged');
      final files = [...shared.names];
      expect(await b.sync.connect(), isNull);
      await b.idle();
      expect(b.sync.failure, isA<KeyringUnreadable>());
      expect(shared.names, files);
      expect(utf8.decode(shared['keyring.enc'].bytes), 'damaged');

      // The one whose journal it is puts it right.
      await a.syncNow();
      await b.sync.sync();
      expect(b.sync.failure, isA<OtherJournal>());
      final found = await b.sync.connect();
      await b.sync.joinWithPassword(
        found!,
        testPassword,
        ownPassword: 'the password of the Mac',
      );
      await b.synced();
      expect(await b.shown(), hasLength(2));
    });

    test('nor does a missing one', () async {
      shared.remove('keyring.enc');
      final files = [...shared.names];
      expect(await b.sync.connect(), isNull);
      await b.idle();
      expect(b.sync.failure, isA<KeyringUnreadable>());
      expect(shared.names, files);

      // As above.
      await a.syncNow();
      expect(shared.names, contains('keyring.enc'));
      await b.sync.sync();
      expect(b.sync.failure, isA<OtherJournal>());
    });

    test('they become one', () async {
      final found = await b.sync.connect();
      await b.sync.joinWithRecoveryCode(
        found!,
        a.recoveryCode,
        ownPassword: 'the password of the Mac',
      );
      await b.synced();
      await a.syncNow();
      for (final app in [a, b]) {
        expect(await app.shown(), [
          'Title: From the Mac',
          'Title: From the phone',
        ]);
      }
      expect(await b.everything(), await a.everything());
    });

    test('it says why, if they do not', () async {
      final found = await b.sync.connect();
      // Something is in the way of the copy, as if the disk were full.
      final obstacle = File('${b.folder.path}/joining')..createSync();
      await expectLater(
        b.sync.joinWithPassword(
          found!,
          testPassword,
          ownPassword: 'the password of the Mac',
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(b.vault.status, VaultStatus.unlocked);
      expect(b.sync.failure, isA<FileSystemException>());
      expect(b.sync.isOn, isFalse);
      expect(await b.shown(), ['Title: From the Mac']);
      obstacle.deleteSync();
      await b.sync.joinWithPassword(
        found,
        testPassword,
        ownPassword: 'the password of the Mac',
      );
      await b.synced();
      expect(b.sync.failure, isNull);
      expect(await b.shown(), hasLength(2));
    });

    test('that has taken the folder over, joining needs no sign-in', () async {
      // Both were on, and then someone removed the app from their Drive.
      shared.files.clear();
      await b.sync.connect();
      await b.synced();
      await a.sync.sync();
      expect(a.sync.failure, isA<OtherJournal>());
      expect(await shownIn(a.database), ['Title: From the phone']);
      final found = await a.sync.connect();
      expect(a.account.asked, 1);
      await a.sync.joinWithPassword(
        found!,
        'the password of the Mac',
        ownPassword: testPassword,
      );
      await a.synced();
      await b.syncNow();
      expect(await b.shown(), hasLength(2));
      expect(await b.everything(), await a.everything());
    });
  });

  test('a wrong clock is remembered until someone has seen it', () async {
    final a = await InstalledApp.withJournal('Phone', shared);
    final b = await InstalledApp.joined('Mac', shared);
    b.ahead = const Duration(hours: 2);
    await b.write('From the future');
    await b.syncNow();
    await a.syncNow();
    void expectWarning() => expect(
      a.sync.problems.single,
      isA<WrongClock>().having(
        (problem) => problem.ahead.inMinutes,
        'minutes ahead',
        closeTo(120, 1),
      ),
    );
    expectWarning();
    await a.syncNow();
    expectWarning();
    await a.kill();
    await a.unlock();
    expectWarning();
    await a.sync.dismissClocks();
    expect(a.sync.problems, isEmpty);
    await a.syncNow();
    await a.vault.lock();
    await a.unlock();
    expect(a.sync.problems, isEmpty);
  });

  group('without being asked, it syncs', () {
    late InstalledApp app;

    setUp(() async {
      app = await InstalledApp.withJournal('Phone', shared);
      app.account.requests.clear();
    });

    test('when someone comes back', () async {
      app.leave();
      await app.idle();
      // There was nothing to send.
      expect(app.account.requests, isEmpty);
      app.comeBack();
      await app.idle();
      expect(app.account.requests, ['list']);
    });

    test('when someone leaves and has written something', () async {
      await app.write('One');
      await app.idle();
      expect(app.account.requests, isEmpty);
      app.leave();
      await app.idle();
      expect(app.account.requests, ['list', startsWith('write ops.')]);
    });

    test('when something is only saved after they have left', () async {
      app.leave();
      await app.idle();
      await app.write('One');
      await app.idle();
      expect(shared.ops, hasLength(1));
      await app.write('Two');
      await app.idle();
      expect(shared.ops, hasLength(2));
    });

    test('but writes no snapshot while they are leaving', () async {
      await app.write('One');
      await app.syncNow();
      shared.remove(shared.ops.single);
      await app.write('Two');
      app.leave();
      await app.idle();
      expect(shared.ops, hasLength(1));
      expect(shared.snapshots, isEmpty);
      app.comeBack();
      await app.idle();
      expect(shared.snapshots, hasLength(1));
    });

    test('but not while the journal is locked', () async {
      await app.write('One');
      await app.vault.lock();
      app.leave();
      app.comeBack();
      await app.idle();
      expect(app.account.requests, isEmpty);
      await app.unlock();
      expect(shared.ops, hasLength(1));
    });

    test('and hears from Flutter when that is', () async {
      final binding = TestWidgetsFlutterBinding.instance;
      addTearDown(
        () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
      );
      await app.write('One');
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await app.idle();
      expect(shared.ops, hasLength(1));
      app.account.requests.clear();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await app.idle();
      expect(app.account.requests, ['list']);
    });
  });

  group('a way to the folder of its own', () {
    late InstalledApp app;
    setUp(() async {
      app = await InstalledApp.withJournal('Phone', shared);
      shared.files.add(
        MemoryFile('update.apk', Uint8List(5000), DateTime.utc(2026, 12, 29)),
      );
    });

    /// Lets it go on from [at], once what [meanwhile] does is done.
    Future<int> download(
      SyncStorage folder, {
      required int at,
      required Future<void> Function() meanwhile,
    }) async {
      await folder.list();
      final (from: _, :bytes) = await folder.download('update.apk');
      var arrived = 0;
      await for (final part in bytes) {
        arrived += part.length;
        if (arrived == at) await meanwhile();
      }
      return arrived;
    }

    test('stays open while syncs come and go', () async {
      final folder = app.sync.openFolder()!;
      final arrived = await download(
        folder,
        at: 2000,
        meanwhile: () async {
          await app.write('While it goes on');
          await app.syncNow();
          expect(shared.ops, hasLength(1));
          // Even if that one is ended.
          unawaited(app.sync.sync());
          await app.idle();
        },
      );
      expect(arrived, 5000);
      expect(app.sync.failure, isNull);
    });

    test('can be open twice, and closing one is not the other', () async {
      final one = app.sync.openFolder()!;
      final other = app.sync.openFolder()!;
      one.close();
      expect(await other.list(), hasLength(shared.files.length));
      await app.syncNow();
    });

    for (final (moment, end) in <(String, Future<void> Function())>[
      ('the journal locks', () => app.vault.lock()),
      ('it is locked by hand', () => app.sync.lock()),
      ('sync is turned off', () => app.sync.turnOff()),
      ('the app ends', () async => app.sync.stop()),
    ]) {
      test('is closed when $moment', () async {
        final folder = app.sync.openFolder()!;
        await expectLater(
          download(folder, at: 2000, meanwhile: end),
          throwsA(
            isA<StorageException>().having(
              (error) => error.problem,
              'problem',
              StorageProblem.offline,
            ),
          ),
        );
        expect(app.account.opened.map((storage) => storage.isClosed), [
          for (final _ in app.account.opened) isTrue,
        ]);
        expect(app.sync.openFolder(), isNull);
      });
    }

    test('is not there without a sign-in', () async {
      final other = await InstalledApp.on('Tablet', shared);
      expect(other.sync.openFolder(), isNull);
      await other.setUp();
      expect(other.sync.openFolder(), isNull);
      expect(other.account.opened, isEmpty);
    });
  });

  test('two devices share a journal through Google Drive', () async {
    // Everything but Google Drive itself, with a list on several pages.
    SyncStorage drive(MemoryFolder folder) => DriveStorage(
      FakeAccess(),
      client: GoogleClient(FakeDrive(folder)..pageSize = 3),
    );
    final a = await InstalledApp.on('Phone', shared);
    a.account.service = drive;
    await a.setUp();
    for (var i = 0; i < 10; i++) {
      await a.write('Text $i', title: 'Entry $i', tags: ['tag ${i % 3}']);
    }
    // So long that it goes up in parts.
    await a.write('A long day. ' * 60000);
    expect(await a.sync.connect(), isNull);
    await a.synced();

    final b = await InstalledApp.on('Mac', shared);
    b.account.service = drive;
    final found = await b.sync.connect();
    await b.sync.joinWithPassword(found!, testPassword);
    await b.synced();
    expect(await b.shown(), hasLength(11));
    expect(await b.everything(), await a.everything());

    for (var i = 0; i < 4; i++) {
      await b.write('More $i');
      b.leave();
      await b.idle();
      b.comeBack();
      await b.idle();
    }
    await b.write('Last');
    await b.sync.lock();
    await b.sync.sent;
    await a.syncNow();
    expect(await a.shown(), hasLength(16));

    // Someone has removed the app from their Drive.
    shared.files.clear();
    await a.write('After that');
    await a.syncNow();
    await b.unlock();
    await b.syncNow();
    expect(await b.shown(), hasLength(17));
    expect(await b.everything(), await a.everything());
    for (final app in [a, b]) {
      expect(app.sync.problems, isEmpty);
    }
  });

  test('someone can send everything again', () async {
    final a = await InstalledApp.withJournal('Phone', shared);
    final b = await InstalledApp.joined('Mac', shared);
    await a.write('One');
    await a.syncNow();
    shared[shared.ops.single].bytes[100] ^= 1;
    await b.syncNow();
    expect(b.sync.problems.single, isA<UnreadableChanges>());
    expect(await b.shown(), isEmpty);

    await a.syncNow();
    expect(shared.snapshots, isEmpty);
    // Nobody waits for that while leaving, so it is done later.
    a.account.isOffline = true;
    await a.sync.sendEverything();
    a.account.isOffline = false;
    await a.syncNow();
    expect(shared.snapshots, hasLength(1));
    await b.syncNow();
    expect(b.sync.problems, isEmpty);
    expect(await b.shown(), ['Title: One']);
    // Only once.
    await a.syncNow();
    expect(shared.snapshots, hasLength(1));
  });
}
