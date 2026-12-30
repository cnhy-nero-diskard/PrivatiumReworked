import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/sync/hlc.dart';
import 'package:privatium/sync/sealed_file.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/sync/sync_engine.dart' show OtherJournal;
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/updates/update_note.dart';
import 'package:privatium/updates/update_sender.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/import_files.dart';
import '../support/memory_storage.dart';
import '../support/sync_device.dart';
import '../support/updates.dart';

const _note = 'update.enc';
String _apk(int build) => 'update.00000000000$build.apk';

final _offline = throwsA(
  isA<StorageException>().having(
    (error) => error.problem,
    'problem',
    StorageProblem.offline,
  ),
);

void main() {
  late FileSealer sealer;
  late MemoryFolder folder;
  late MemoryStorage storage;

  setUpAll(() async => sealer = sealerFor(await VaultCrypto.load()));
  setUp(() {
    folder = MemoryFolder();
    storage = MemoryStorage(folder);
  });

  /// What the other devices would find in the folder now.
  UpdateNote? noted() => folder.names.contains(_note)
      ? UpdateNote.open(sealer, folder[_note].bytes)
      : null;

  Future<UpdateFile> chosen(Uint8List apk) => UpdateFile.read(FakeFile(apk));

  /// With a way to the folder of its own, as whoever sends something has.
  Future<void> send(UpdateFile file, {void Function(int sent)? onProgress}) {
    storage = MemoryStorage(folder)
      ..before = storage.before
      ..beforePart = storage.beforePart;
    return UpdateSender(storage, sealer).send(file, onProgress: onProgress);
  }

  Map<String, String> contents() => {
    for (final file in folder.files) file.name: base64Encode(file.bytes),
  };

  test('what is shown is what the others get to know', () async {
    final apk = apkOf(news: '- One thing.\n- Another.');
    final file = await chosen(apk);
    expect(
      file.note,
      UpdateNote(
        version: '1.2.0',
        build: 5,
        size: apk.length,
        sha256: '${sha256.convert(apk)}',
        news: '• One thing.\n• Another.',
        android: 28,
      ),
    );
    await send(file);
    expect(noted(), file.note);
    expect(folder[_apk(5)].bytes, apk);
  });

  test('the app goes first, and the note last', () async {
    await send(await chosen(apkOf(version: '1.1.0', build: 4)));
    expect(storage.requests, ['list', 'upload ${_apk(4)}', 'write $_note']);

    final sent = <int>[];
    final apk = apkOf();
    final before = noted();
    storage.beforePart = (_, _) => expect(noted(), before);
    await send(await chosen(apk), onProgress: sent.add);
    expect(storage.requests, [
      'list',
      'read $_note',
      'upload ${_apk(5)}',
      'write $_note',
      'delete ${_apk(4)}',
    ]);
    expect(noted()?.build, 5);
    expect(sent.first, lessThan(apk.length));
    expect(sent.last, apk.length);
  });

  test('without a connection, nobody hears of it', () async {
    await send(await chosen(apkOf(version: '1.1.0', build: 4)));
    final before = contents();
    final file = await chosen(apkOf());

    storage.beforePart = (_, at) =>
        at > 4000 ? throw const StorageException(StorageProblem.offline) : null;
    await expectLater(send(file), _offline);
    expect(contents(), before);

    // It is there now, but that is all.
    storage
      ..beforePart = null
      ..before = (request) => request == 'write $_note'
          ? throw const StorageException(StorageProblem.offline)
          : null;
    await expectLater(send(file), _offline);
    expect(noted()?.build, 4);
    expect(folder.names, contains(_apk(5)));

    // So it isn't sent again.
    storage.before = null;
    final sent = <int>[];
    await send(file, onProgress: sent.add);
    expect(storage.requests, [
      'list',
      'read $_note',
      'write $_note',
      'delete ${_apk(4)}',
    ]);
    expect(sent, [file.note.size]);
    expect(noted(), file.note);
  });

  test('nor if someone changes their mind', () async {
    final file = await chosen(apkOf());
    final sending = send(
      file,
      onProgress: (sent) {
        if (sent > file.note.size ~/ 2) storage.close();
      },
    );
    await expectLater(sending, _offline);
    expect(folder.files, isEmpty);
  });

  test('only a higher build number can be sent', () async {
    final last = await chosen(apkOf());
    await send(last);
    final before = contents();
    for (final (version, build, isSame) in [
      ('1.2.0', 5, true),
      ('1.3.0', 5, false),
      ('9.0.0', 4, false),
    ]) {
      final file = await chosen(apkOf(version: version, build: build));
      await expectLater(
        send(file),
        throwsA(
          isA<AlreadySent>()
              .having((error) => error.last, 'last', last.note)
              .having((error) => error.isSame, 'isSame', isSame),
        ),
      );
      expect(storage.requests, ['list', 'read $_note']);
    }
    expect(contents(), before);
  });

  test('the same one goes again if the note is damaged', () async {
    final file = await chosen(apkOf());
    await send(file);
    folder[_note].bytes[100] ^= 1;
    expect(noted, throwsA(isA<SealedFileException>()));
    await send(file);
    expect(storage.requests, ['list', 'read $_note', 'write $_note']);
    expect(noted(), file.note);

    // Even after another build with the same number.
    folder[_note].bytes[100] ^= 1;
    final apk = apkOf(news: '- Something else.');
    await send(await chosen(apk));
    expect(noted()?.news, '• Something else.');
    expect(folder[_apk(5)].bytes, apk);
    expect(folder.files, hasLength(2));
  });

  test('the same one goes again if its APK is gone or damaged', () async {
    final apk = apkOf();
    final file = await chosen(apk);
    await send(file);
    for (final change in [
      () => folder.remove(_apk(5)),
      () => folder[_apk(5)].bytes = Uint8List.fromList([1, 2, 3]),
    ]) {
      change();
      // Another one with that number would not be what the note says.
      final other = await chosen(apkOf(news: '- Something else.'));
      await expectLater(send(other), throwsA(isA<AlreadySent>()));
      await send(file);
      expect(folder[_apk(5)].bytes, apk);
      expect(noted(), file.note);
      expect(folder.files, hasLength(2));
    }
  });

  test('the update of another journal stays as it is', () async {
    final other = sealerFor(await VaultCrypto.load(), keyId: 2);
    folder.putUpdate(other, version: '1.1.0', build: 4);
    final before = contents();
    final file = await chosen(apkOf());
    await expectLater(send(file), throwsA(isA<OtherJournal>()));
    expect(contents(), before);
  });

  group('the older ones go', () {
    const phone = '0198f0c2-7a51-7c1e-8a1b-2f0d6f3f9a11';
    const mac = '0198f0c2-7a51-7c1e-8a1b-2f0d6f3f9a22';
    final hlc = Hlc.parse('000001798456789-0001-$phone');

    /// Every kind of file that there is, and some that only look like it.
    final others = [
      SyncFileName.keyring,
      for (final device in [phone, mac]) ...[
        SyncFileName.device(device),
        SyncFileName.snapshot(device, hlc),
        for (final seq in [1, 2, 3, 4]) SyncFileName.ops(device, seq),
      ],
      'update.apk',
      'update.3.apk',
      'update.0000000000003.apk',
      'update.000000000003.apk.enc',
      'update.000000000003.enc',
      'Update.000000000003.apk',
      'ops.000000000003.apk',
      'something else',
    ];

    setUp(() {
      for (final (at, name) in others.indexed) {
        folder.files.add(
          MemoryFile(name, Uint8List.fromList([1, 2, at]), folder.now),
        );
      }
      for (final build in [1, 3, 4]) {
        folder.putUpdate(sealer, build: build);
      }
      // One that never got as far as its note.
      folder.files.add(MemoryFile(_apk(9), Uint8List(10), folder.now));
    });

    test('and nothing else', () async {
      final before = contents();
      final apk = apkOf();
      await send(await chosen(apk));
      expect(contents(), {
        for (final name in [...others, _apk(9)]) name: before[name],
        _apk(5): base64Encode(apk),
        _note: contents()[_note],
      });
      expect(storage.requests.where((it) => it.startsWith('delete')), [
        for (final build in [1, 3, 4]) 'delete ${_apk(build)}',
      ]);
    });

    test('or else the next time', () async {
      storage.before = (request) => request.startsWith('delete')
          ? throw const StorageException(StorageProblem.offline)
          : null;
      final file = await chosen(apkOf());
      await send(file);
      expect(noted(), file.note);
      expect(folder.names, containsAll([_apk(1), _apk(3), _apk(4), _apk(5)]));

      storage.before = null;
      await send(await chosen(apkOf(version: '1.3.0', build: 6)));
      expect(folder.names.toSet(), {...others, _note, _apk(6), _apk(9)});
    });

    test('but not before the new one is announced', () async {
      storage.before = (request) => request == 'write $_note'
          ? throw const StorageException(StorageProblem.offline)
          : null;
      await expectLater(send(await chosen(apkOf())), _offline);
      expect(noted()?.build, 4);
      expect(folder.names, containsAll([_apk(1), _apk(3), _apk(4)]));
    });
  });

  test('a debug build is another app', () async {
    await expectLater(
      chosen(apkOf(isDebug: true)),
      throwsA(
        isA<ImportException>().having(
          (error) => error.message,
          'message',
          contains("isn't the app that has your real journal"),
        ),
      ),
    );
  });

  test('a file that changes on the way is not what was shown', () async {
    final apk = apkOf();
    final file = await chosen(apk);
    final sending = send(file, onProgress: (sent) => apk[apk.length - 1] = 1);
    await expectLater(sending, throwsA(isA<UpdateFileChanged>()));
    expect(noted(), isNull);

    // What has arrived is no use to anyone, and doesn't stay.
    final again = await chosen(apk..[apk.length - 1] = 0);
    await send(again);
    expect(noted(), again.note);
    expect(folder[_apk(5)].bytes, apk);
  });
}
