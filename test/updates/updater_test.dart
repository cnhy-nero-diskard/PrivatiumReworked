import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/widgets/update_status.dart';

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
