import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/ids.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/vault/recovery_code.dart';
import 'package:privatium/vault/vault.dart';

import '../support/installed_app.dart';
import '../support/memory_storage.dart';

/// How many made-up days to go through. More of them take
/// `--dart-define=days=200`, and the first is `--dart-define=first_day=100`.
///
/// Unlike the random histories, these are about whole apps that all do something
/// at once. So how a day goes also depends on how quick the computer is.
const _days = int.fromEnvironment('days', defaultValue: 10);
const _first = int.fromEnvironment('first_day');

/// Someone with one device, who does things at random while it syncs.
final class _Person {
  _Person(this.app, this.random, this.unreplaced, this.code);

  final InstalledApp app;
  final Random random;

  /// Every text that somebody wrote and nobody has changed or deleted since,
  /// while seeing it. None of them may get lost.
  final Set<String> unreplaced;

  /// Opens the journal, whatever its password is by now.
  final RecoveryCode code;

  /// All that this one has done, for when it goes wrong.
  final done = <String>[];

  /// The entry on the screen, as it was when it was opened.
  ({String id, EntryVersion version})? page;

  int _made = 0;

  /// Whether something happens that does so one time in [times].
  bool _oneIn(int times) => random.nextInt(times) == 0;

  Future<void> live() async {
    for (var steps = 120; steps > 0; steps--) {
      final step = app.vault.status == VaultStatus.unlocked
          ? _step()
          : _oneIn(3)
          ? null
          : ('unlock', _unlock);
      if (step case (final name, final action)?) {
        done.add(name);
        await action();
      }
      if (_oneIn(3)) {
        await Future<void>.delayed(Duration(milliseconds: random.nextInt(4)));
      }
    }
  }

  (String, FutureOr<void> Function()) _step() => switch (random.nextInt(32)) {
    < 6 => ('write', () => _save(newRecordId(now: app.now()), null)),
    < 12 => ('open', _open),
    < 19 => ('save', _change),
    19 => ('delete', _delete),
    20 || 21 => ('sync', () => unawaited(app.sync.sync())),
    22 => ('leave', app.leave),
    23 || 24 => ('come back', app.comeBack),
    25 => ('lock', _lock),
    26 => ('lock by itself', app.vault.lock),
    // Nothing may be written while the files are copied.
    27 => ('kill', () => app.database.change(app.kill)),
    28 => ('go offline or not', () => app.account.isOffline = _oneIn(3)),
    29 => ('turn it on or off', _turnOnOrOff),
    30 => ('change the password', _changePassword),
    _ when _oneIn(6) => ('empty the folder', app.account.folder.files.clear),
    _ => ('send all', () => unawaited(app.sync.sendEverything())),
  };

  Future<void> _unlock() async {
    page = null;
    await app.vault.unlockWithRecoveryCode(code);
    if (!_oneIn(4)) app.comeBack();
  }

  Future<void> _lock() async {
    await app.sync.lock();
    if (random.nextBool()) await app.sync.sent;
  }

  Future<void> _open() async {
    page = null;
    final live = [
      for (final row in await app.database.select(app.database.entries).get())
        if (row.deletedHlc == null) row.id,
    ];
    if (live.isEmpty) return;
    final id = live[random.nextInt(live.length)];
    // Another device may have deleted it in between.
    if (await app.journal.readEntry(id) case final version?) {
      page = (id: id, version: version);
    }
  }

  Future<void> _change() async {
    if (page case (:final id, :final version)?) await _save(id, version);
  }

  Future<void> _save(String id, EntryVersion? from) async {
    app.account.folder.pass(Duration(seconds: random.nextInt(100)));
    final text = 'text ${_made++} of ${app.name}';
    unreplaced.add(text);
    final content =
        (from?.content ??
                EntryContent(kind: EntryKind.entry, day: Day.of(app.now())))
            .copyWith(body: EntryBody.plain(text));
    final stamp = await app.journal.saveEntry(
      id,
      content,
      madeFrom: from?.stamp,
    );
    if (from != null) unreplaced.remove(from.content.body.text);
    page = (id: id, version: (content: content, stamp: stamp));
  }

  Future<void> _delete() async {
    if (page case (:final id, :final version)?) {
      await app.journal.deleteEntry(id, madeFrom: version.stamp);
      unreplaced.remove(version.content.body.text);
      page = null;
    }
  }

  Future<void> _turnOnOrOff() async {
    if (app.sync.isOn) {
      if (_oneIn(3)) await app.sync.turnOff();
      return;
    }
    try {
      expect(await app.sync.connect(), isNull);
    } on StorageException {
      // Not now.
    }
  }

  Future<void> _changePassword() async {
    if (app.vault.unlockedWith != UnlockedWith.recoveryCode) return;
    await app.vault.replaceForgottenPassword(
      'password ${_made++} of ${app.name}',
    );
  }
}

void main() {
  for (var seed = _first; seed < _first + _days; seed++) {
    test('day $seed', () async {
      final random = Random(seed);
      final shared = MemoryFolder();
      final first = await InstalledApp.withJournal('A', shared);
      final apps = [
        first,
        await InstalledApp.joined('B', shared),
        if (seed.isOdd) await InstalledApp.joined('C', shared),
      ];
      final unreplaced = <String>{};
      final people = [
        for (final app in apps)
          _Person(
            app,
            Random(random.nextInt(1 << 30)),
            unreplaced,
            first.recoveryCode,
          ),
      ];
      addTearDown(() {
        for (final _Person(:app, :done) in people) {
          printOnFailure('${app.name}: ${done.join(', ')}');
          for (final problem in app.sync.problems) {
            printOnFailure('  $problem about ${problem.deviceId}');
          }
        }
        printOnFailure(shared.names.join('\n'));
      });

      // The connection is slow, and lost now and then, before or after something
      // is done.
      for (final app in apps) {
        void maybeFail(String _) {
          if (random.nextInt(25) == 0) {
            throw const StorageException(StorageProblem.offline);
          }
        }

        app.account
          ..wait = (() =>
              Future.delayed(Duration(microseconds: random.nextInt(3000))))
          ..before = maybeFail
          ..after = maybeFail;
      }
      await Future.wait([for (final person in people) person.live()]);

      for (final app in apps) {
        app.account
          ..isOffline = false
          ..wait = null
          ..before = null
          ..after = null;
      }
      for (final app in apps) {
        if (app.vault.status != VaultStatus.unlocked) {
          await app.vault.unlockWithRecoveryCode(first.recoveryCode);
        }
        app.comeBack();
        await app.idle();
        if (!app.sync.isOn) expect(await app.sync.connect(), isNull);
        await app.idle();
      }
      for (var round = 0; round < 4; round++) {
        for (final app in apps) {
          await app.syncNow();
        }
      }
      final everything = {...await first.everything()};
      for (final app in apps) {
        expect(app.sync.problems, isEmpty);
        expect({...await app.everything()}, everything);
        final texts = [
          for (final entry in await app.shown())
            entry.substring(entry.indexOf(': ') + 2),
        ];
        expect(texts, containsAll(unreplaced));
        expect(texts.toSet(), hasLength(texts.length), reason: 'none is twice');
        // They all have the same password by now.
        expect(app.vault.sharedKeyring(), first.vault.sharedKeyring());
        // It has nothing more to say.
        app.account.requests.clear();
        await app.syncNow();
        expect(app.account.requests, ['list']);
      }
    });
  }
}
