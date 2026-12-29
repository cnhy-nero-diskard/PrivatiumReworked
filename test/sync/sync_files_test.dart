import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/records.dart';
import 'package:privatium/sync/hlc.dart';
import 'package:privatium/sync/sealed_file.dart';
import 'package:privatium/sync/storage.dart';
import 'package:privatium/sync/sync_files.dart';
import 'package:privatium/vault/vault_crypto.dart';

import '../support/sync_device.dart';

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '22222222-2222-4222-8222-222222222222';
const _stamp = '001798362000000-0000-$_a';

StoredFile _file(String name, {int minutes = 0}) => StoredFile(
  name: name,
  size: 0,
  md5: '',
  addedAt: DateTime.utc(2026, 12, 28, 9, minutes),
);

Map<String, Object?> _tag(String name) => {
  'id': 'tag $name',
  'name': name,
  'name_key': name,
  'created_at': 0,
  'updated_hlc': _stamp,
  'deleted_hlc': null,
  'merged_into': null,
};

Matcher get _isDamaged => throwsA(
  isA<SealedFileException>().having(
    (error) => error.problem,
    'problem',
    SealedFileProblem.damaged,
  ),
);

void main() {
  late FileSealer sealer;

  setUp(() async => sealer = sealerFor(await VaultCrypto.load()));

  test('the names are those of the plan', () {
    expect(SyncFileName.keyring, 'keyring.enc');
    expect(SyncFileName.device(_a), 'device.$_a.enc');
    expect(SyncFileName.ops(_a, 1), 'ops.$_a.000000000001.enc');
    expect(
      SyncFileName.snapshot(_a, Hlc.parse(_stamp)),
      'snap.$_a.$_stamp.enc',
    );
  });

  test('a folder is read by its names, and what is not ours is left out', () {
    final folder = SyncFolder([
      _file(SyncFileName.keyring),
      _file(SyncFileName.device(_a)),
      _file(SyncFileName.ops(_a, 2)),
      _file(SyncFileName.ops(_a, 1)),
      _file(SyncFileName.ops(_b, 1234567)),
      _file(SyncFileName.snapshot(_a, Hlc.parse(_stamp)), minutes: 1),
      _file(SyncFileName.snapshot(_b, Hlc.parse(_stamp)), minutes: 2),
      _file('ops.$_a.3.enc'),
      _file('ops.$_a.000000000003.enc.part'),
      _file('ops.somebody.000000000003.enc'),
      _file('snap.$_a.$_stamp'),
      _file(SyncFileName.update),
      _file(SyncFileName.updateApk(5)),
      _file(SyncFileName.updateApk(12)),
      _file('update.13.apk'),
      _file('update.000000000014.apk.part'),
      _file('update.000000000015.enc'),
      _file('notes.txt'),
    ]);
    expect(folder.keyring!.name, 'keyring.enc');
    expect(folder.devices.keys, [_a]);
    expect(folder.ops[_a]!.keys, unorderedEquals([1, 2]));
    expect(folder.ops[_b]!.keys, [1234567]);
    expect(folder.hasOps(_a, 2), isTrue);
    expect(folder.hasOps(_a, 3), isFalse);
    expect(folder.hasOps('another', 1), isFalse);
    // The newest first, by when it was added and not by its name.
    expect(folder.snapshots.first.name, startsWith('snap.$_b'));
    expect(folder.snapshots, hasLength(2));
    expect(folder.update!.name, 'update.enc');
    expect(folder.updateApks.keys, [5, 12]);
  });

  group('a file with changes', () {
    Uint8List sealed({int seq = 7, List<String> names = const ['one']}) {
      final records = EncodedRecords();
      for (final name in names) {
        expect(records.add(RecordType.tag, _tag(name)), isTrue);
      }
      return OpsBatch.seal(sealer, deviceId: _a, seq: seq, records: records);
    }

    test('comes back as it was', () {
      final batch = OpsBatch.open(
        sealer,
        sealed(names: ['one', 'two']),
        deviceId: _a,
        seq: 7,
      );
      expect(batch.deviceId, _a);
      expect(batch.seq, 7);
      expect(
        [for (final record in batch.records) record.id],
        ['tag one', 'tag two'],
      );
    });

    test('holds what the plan says, and nothing else', () {
      final json = sealer.open(
        SyncFileName.ops(_a, 7),
        SealedType.ops,
        sealed(),
      );
      expect(json, {
        'device_id': _a,
        'seq': 7,
        'records': [
          {
            'type': 'tag',
            'id': 'tag one',
            'hlc': _stamp,
            'deleted': false,
            'record': _tag('one'),
          },
        ],
      });
    });

    test('is not used under another number or device', () {
      expect(
        () => OpsBatch.open(sealer, sealed(), deviceId: _a, seq: 8),
        _isDamaged,
      );
      expect(
        () => OpsBatch.open(sealer, sealed(), deviceId: _b, seq: 7),
        _isDamaged,
      );
    });

    test('is not used at all if one record is wrong', () {
      final name = SyncFileName.ops(_a, 7);
      for (final records in <Object?>[
        null,
        'records',
        [
          SyncRecord.toJson(RecordType.tag, _tag('one')),
          {'type': 'tag'},
        ],
      ]) {
        final file = sealer.seal(name, SealedType.ops, {
          'device_id': _a,
          'seq': 7,
          'records': records,
        });
        expect(
          () => OpsBatch.open(sealer, file, deviceId: _a, seq: 7),
          _isDamaged,
        );
      }
      // Nor if it says that it is another one.
      final other = sealer.seal(name, SealedType.ops, {
        'device_id': _a,
        'seq': 6,
        'records': <Object?>[],
      });
      expect(
        () => OpsBatch.open(sealer, other, deviceId: _a, seq: 7),
        _isDamaged,
      );
    });
  });

  test('records fit into a file of the largest bucket, or say so', () {
    final records = EncodedRecords();
    var added = 0;
    while (records.add(
      RecordType.tag,
      _tag('$added'.padLeft(200)),
      mostBytes: FileSealer.mostText,
    )) {
      added++;
    }
    expect(added, greaterThan(100));
    final file = OpsBatch.seal(
      sealer,
      deviceId: _a,
      seq: 999999999999,
      records: records,
    );
    const around = 46 + VaultCrypto.tagBytes;
    expect(file.length, FileSealer.largestBucket + around);
    final batch = OpsBatch.open(sealer, file, deviceId: _a, seq: 999999999999);
    expect(batch.records, hasLength(added));
  });

  test('a snapshot comes back as it was', () async {
    final name = SyncFileName.snapshot(_a, Hlc.parse(_stamp));
    final file = Snapshot.seal(
      sealer,
      name,
      deviceId: _a,
      covers: {_a: 7, _b: 1},
      records: EncodedRecords()..add(RecordType.tag, _tag('one')),
    );
    final snapshot = await Snapshot.open(sealer, name, file);
    expect(snapshot.covers, {_a: 7, _b: 1});
    expect(snapshot.records.single.id, 'tag one');
    expect(
      () => Snapshot.open(
        sealer,
        SyncFileName.snapshot(_b, Hlc.parse(_stamp)),
        file,
      ),
      _isDamaged,
    );
  });

  test('an empty one works too', () async {
    final name = SyncFileName.snapshot(_a, Hlc.parse(_stamp));
    final file = Snapshot.seal(
      sealer,
      name,
      deviceId: _a,
      covers: {},
      records: EncodedRecords(),
    );
    final snapshot = await Snapshot.open(sealer, name, file);
    expect(snapshot.covers, isEmpty);
    expect(snapshot.records, isEmpty);
  });

  group('a device', () {
    Uint8List sealed(Map<String, Object?> json) => sealer.seal(
      SyncFileName.device(_a),
      SealedType.device,
      {'device_id': _a, 'name': 'Phone', 'platform': 'android', ...json},
    );

    test('says what it is called, and which version it has', () {
      const info = DeviceInfo(
        name: 'Phone “of” mine',
        platform: 'android',
        version: '1.1.0',
        build: 4,
      );
      final file = info.seal(sealer, _a);
      expect(DeviceInfo.open(sealer, _a, file), info);
      expect(sealer.open(SyncFileName.device(_a), SealedType.device, file), {
        'device_id': _a,
        'name': 'Phone “of” mine',
        'platform': 'android',
        'version': '1.1.0',
        'build': 4,
      });
      expect(() => DeviceInfo.open(sealer, _b, file), _isDamaged);
      // Nothing of that can be seen from outside.
      final text = utf8.decode(file, allowMalformed: true);
      expect(text, isNot(contains('android')));
      expect(text, isNot(contains('1.1.0')));
    });

    test('did not say its version up to 1.0.1', () {
      final info = DeviceInfo.open(sealer, _a, sealed({}));
      expect(info, const DeviceInfo(name: 'Phone', platform: 'android'));
      expect((info.version, info.build), (null, null));
      expect(info.toJson(), {'name': 'Phone', 'platform': 'android'});
    });

    test('may say more than this version knows', () {
      final file = sealed({
        'version': '9.0.0',
        'build': 90,
        'color': 'blue',
        'more': [1, 2],
      });
      expect(
        DeviceInfo.open(sealer, _a, file),
        const DeviceInfo(
          name: 'Phone',
          platform: 'android',
          version: '9.0.0',
          build: 90,
        ),
      );
    });

    test('is not known if what it says is wrong', () {
      for (final wrong in <Map<String, Object?>>[
        {'name': null},
        {'platform': 1},
        {'version': 1.1},
        {'build': '4'},
      ]) {
        final file = sealed(wrong);
        expect(() => DeviceInfo.open(sealer, _a, file), _isDamaged);
      }
    });
  });
}
