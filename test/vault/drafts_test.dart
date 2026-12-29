import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry.dart';
import 'package:privatium/data/entry_draft.dart';
import 'package:privatium/vault/drafts.dart';
import 'package:privatium/vault/keyring.dart';
import 'package:privatium/vault/vault.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/fake_biometric_seal.dart';
import '../support/test_vault.dart';

final class _Page implements DraftPage {
  _Page(this.draft, {bool saves = false}) : lastSave = Future.value(saves);

  @override
  Map<String, Object?>? draft;

  @override
  Future<bool> lastSave;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late VaultCrypto crypto;
  late Directory folder;

  setUpAll(() async => crypto = await VaultCrypto.load());
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('privatium_drafts_');
  });
  tearDown(() => folder.delete(recursive: true));

  Future<Vault> start() async {
    final vault = await Vault.open(
      folder: folder,
      crypto: crypto,
      biometrics: FakeBiometricSeal(),
      settings: quickArgon2,
    );
    addTearDown(vault.lock);
    return vault;
  }

  Future<Vault> setUpJournal() async {
    final vault = await start();
    await vault.prepare(testPassword);
    await vault.create();
    return vault;
  }

  List<String> files() => [
    for (final file in folder.listSync().whereType<File>())
      if (file.uri.pathSegments.last case final name
          when name.startsWith('draft.'))
        name,
  ];

  /// Reads everything that was kept, and lets go of it.
  Future<(List<Object?>, RecoveredDrafts?)> recovered(Vault vault) async {
    final found = <Object?>[];
    final result = await vault.recoverDrafts(
      (draft) async => found.add(draft['n']),
    );
    return (found, result);
  }

  test('what pages could not save is there after a restart', () async {
    final first = await setUpJournal();
    for (var n = 1; n <= 3; n++) {
      first.addPage(_Page({'n': n}));
    }
    first
      ..addPage(_Page({'n': 4}, saves: true))
      ..addPage(_Page(null));
    await first.lock();
    expect(files(), hasLength(3));

    final vault = await start();
    await vault.unlockWithPassword(testPassword);
    final (found, result) = await recovered(vault);
    expect(found, unorderedEquals([1, 2, 3]));
    expect(result, (saved: 3, lost: 0, failure: null, isOnlyInMemory: false));
    expect(files(), isEmpty);
    final (nothing, none) = await recovered(vault);
    expect((nothing.length, none), (0, null));
  });

  test('it is in a file before the last try to save it is over', () async {
    final vault = await setUpJournal();
    final saving = Completer<bool>();
    vault.addPage(_Page({'n': 1})..lastSave = saving.future);
    final locking = vault.lock();
    expect(vault.status, VaultStatus.locked);
    while (files().singleOrNull?.endsWith('.enc') != true) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    saving.complete(true);
    await locking;
    expect(files(), isEmpty);
  });

  test('a page that is gone, or that fails, keeps nothing open', () async {
    final vault = await setUpJournal();
    final page = _Page({'n': 1});
    vault
      ..addPage(page)
      ..removePage(page)
      // This can't be JSON.
      ..addPage(_Page({'n': Object()}))
      ..addPage(_Page({'n': 2}));
    await vault.lock();
    expect(vault.status, VaultStatus.locked);
    await vault.unlockWithPassword(testPassword);
    expect((await recovered(vault)).$1, [2]);
  });

  test('without room for a file it stays in memory', () async {
    final vault = await setUpJournal();
    vault.addPage(_Page({'n': 1}));
    Future<void> allow(String mode) =>
        Process.run('chmod', [mode, folder.path]);
    await allow('555');
    addTearDown(() => allow('755'));
    await vault.lock();
    expect(files(), isEmpty);
    await allow('755');
    await vault.unlockWithPassword(testPassword);

    // Trying again writes it down, if there is room by now.
    final failed = await vault.recoverDrafts(
      (_) => throw const FileSystemException(),
    );
    expect(failed!.failure, isA<FileSystemException>());
    expect(failed.isOnlyInMemory, isFalse);
    expect(files(), hasLength(1));
    expect((await recovered(vault)).$1, [1]);
    expect(files(), isEmpty);
  });

  test('what fails is kept, and comes before what is kept later', () async {
    final vault = await setUpJournal();
    final page = _Page(null);
    vault.addPage(page);
    for (var n = 1; n <= 3; n++) {
      page.draft = {'n': n};
      await vault.lock();
      await vault.unlockWithPassword(testPassword);
      await vault.recoverDrafts((_) => throw const FileSystemException());
    }
    expect((await recovered(vault)).$1, [1, 2, 3]);
  });

  test('it comes along to a journal that this one joins', () async {
    final vault = await setUpJournal();
    vault.addPage(_Page({'n': 1}));
    await vault.lock();
    await vault.unlockWithPassword(testPassword);

    final elsewhere = await Directory.systemTemp.createTemp('privatium_other_');
    addTearDown(() => elsewhere.delete(recursive: true));
    final other = await Vault.open(
      folder: elsewhere,
      crypto: crypto,
      biometrics: FakeBiometricSeal(),
      settings: quickArgon2,
    );
    addTearDown(other.lock);
    await other.prepare('the password of the other');
    await other.create();
    await vault.joinWithPassword(
      Keyring.decode(utf8.decode(other.sharedKeyring())),
      'the password of the other',
      ownPassword: testPassword,
    );
    expect((await recovered(vault)).$1, [1]);
  });

  test('a draft is the same after it was JSON', () {
    final content = EntryContent(
      kind: EntryKind.quickNote,
      day: const Day(2026, 6, 8),
      time: const ClockTime(21, 5),
      title: 'By the sea',
      body: EntryBody.plain('We swam.\nIt was cold.'),
      mood: Mood.sad,
      folderId: 'folder1',
      tagIds: const ['tag1', 'tag2'],
    );
    for (final each in [
      content,
      EntryContent(kind: EntryKind.entry, day: const Day(2026, 6, 8)),
      null,
    ]) {
      final json = EntryDraft(
        id: 'entry1',
        content: each,
        newTags: const {'tag2': 'Lake'},
        madeFrom: 'stamp',
      ).toJson();
      final draft = EntryDraft.fromJson(json);
      expect(draft.id, 'entry1');
      expect(draft.content, each);
      expect(draft.newTags, {'tag2': 'Lake'});
      expect(draft.madeFrom, 'stamp');
    }
    expect(() => EntryDraft.fromJson({}), throwsFormatException);
    expect(() => EntryDraft.fromJson({'id': 1}), throwsFormatException);
  });
}
