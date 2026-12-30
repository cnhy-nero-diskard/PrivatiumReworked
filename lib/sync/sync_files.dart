import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import '../data/records.dart';
import 'hlc.dart';
import 'sealed_file.dart';
import 'storage.dart';

/// The names of the files in the plan's Drive layout.
abstract final class SyncFileName {
  static const keyring = 'keyring.enc';

  static String device(String deviceId) => 'device.$deviceId.enc';

  static String ops(String deviceId, int seq) =>
      'ops.$deviceId.${'$seq'.padLeft(12, '0')}.enc';

  static String snapshot(String deviceId, Hlc hlc) => 'snap.$deviceId.$hlc.enc';

  /// What the newest version of the app is. See UpdateNote.
  static const update = 'update.enc';

  /// The app itself, as Android installs it. This one isn't sealed.
  static String updateApk(int build) =>
      'update.${'$build'.padLeft(12, '0')}.apk';

  /// The id of the device that wrote the snapshot called [name].
  static String deviceOfSnapshot(String name) => name.split('.')[1];
}

/// What is in a [SyncStorage], going by the names of the files.
final class SyncFolder {
  SyncFolder(List<StoredFile> files) {
    files.forEach(add);
  }

  /// A file that has any other name is left out.
  void add(StoredFile file) {
    if (file.name == SyncFileName.keyring) {
      keyring = file;
    } else if (_device.firstMatch(file.name) case final match?) {
      devices[match[1]!] = file;
    } else if (_ops.firstMatch(file.name) case final match?) {
      (ops[match[1]!] ??= {})[int.parse(match[2]!)] = file;
    } else if (_snapshot.hasMatch(file.name)) {
      snapshots
        ..add(file)
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    } else if (file.name == SyncFileName.update) {
      update = file;
    } else if (_updateApk.firstMatch(file.name) case final match?) {
      updateApks[int.parse(match[1]!)] = file;
    }
  }

  static const _uuid = '[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}';
  static final _device = RegExp('^device\\.($_uuid)\\.enc\$');
  static final _ops = RegExp('^ops\\.($_uuid)\\.([0-9]{12})\\.enc\$');
  static final _snapshot = RegExp(
    '^snap\\.$_uuid\\.[0-9]{15}-[0-9a-f]{4}-$_uuid\\.enc\$',
  );
  static final _updateApk = RegExp(r'^update\.([0-9]{12})\.apk$');

  StoredFile? keyring;

  /// By the id of the device.
  final devices = <String, StoredFile>{};

  /// The files with changes, by the id of the device and then by their number.
  final ops = <String, Map<int, StoredFile>>{};

  /// The newest first.
  final snapshots = <StoredFile>[];

  /// The note about the newest version of the app.
  StoredFile? update;

  /// The versions of the app, by their build numbers.
  final updateApks = <int, StoredFile>{};

  bool hasOps(String deviceId, int seq) =>
      ops[deviceId]?.containsKey(seq) ?? false;
}

/// What is in a file with changes: all that one device had to say at one time.
final class OpsBatch {
  const OpsBatch({
    required this.deviceId,
    required this.seq,
    required this.records,
  });

  /// Throws a [SealedFileException] if [file] isn't that.
  factory OpsBatch.open(
    FileSealer sealer,
    Uint8List file, {
    required String deviceId,
    required int seq,
  }) => readSealed(() {
    final name = SyncFileName.ops(deviceId, seq);
    final json = sealer.open(name, SealedType.ops, file);
    if (json['device_id'] != deviceId || json['seq'] != seq) {
      throw const FormatException('Not the file that it says');
    }
    return OpsBatch(
      deviceId: deviceId,
      seq: seq,
      records: _records(json['records']),
    );
  });

  static Uint8List seal(
    FileSealer sealer, {
    required String deviceId,
    required int seq,
    required EncodedRecords records,
  }) => sealer.sealEncoded(
    SyncFileName.ops(deviceId, seq),
    SealedType.ops,
    records._in({'device_id': deviceId, 'seq': seq}),
  );

  /// The same [file] as another device would have made it, or by another number.
  static Uint8List renamed(
    FileSealer sealer,
    Uint8List file, {
    required ({String deviceId, int seq}) from,
    required ({String deviceId, int seq}) to,
  }) {
    final json = sealer.open(
      SyncFileName.ops(from.deviceId, from.seq),
      SealedType.ops,
      file,
    );
    return sealer.seal(SyncFileName.ops(to.deviceId, to.seq), SealedType.ops, {
      ...json,
      'device_id': to.deviceId,
      'seq': to.seq,
    });
  }

  final String deviceId;
  final int seq;
  final List<SyncRecord> records;
}

/// What is in a snapshot: every record there is, tombstones included.
final class Snapshot {
  const Snapshot({required this.covers, required this.records});

  /// Throws a [SealedFileException] if [file] isn't that.
  static Future<Snapshot> open(
    FileSealer sealer,
    String name,
    Uint8List file,
  ) => _parse(sealer.openEncoded(name, SealedType.snapshot, file));

  /// There is a whole journal in it, so this is up to another isolate. It has a
  /// function to itself, because that gets a copy of all it can see.
  static Future<Snapshot> _parse(Uint8List text) => Isolate.run(
    () => readSealed(() {
      final json = FileSealer.decoded(text);
      final covers = json['covers']! as Map<String, Object?>;
      return Snapshot(
        covers: {
          for (final MapEntry(:key, :value) in covers.entries)
            key: value! as int,
        },
        records: _records(json['records']),
      );
    }),
  );

  static Uint8List seal(
    FileSealer sealer,
    String name, {
    required String deviceId,
    required Map<String, int> covers,
    required EncodedRecords records,
  }) => sealer.sealEncoded(
    name,
    SealedType.snapshot,
    records._in({'device_id': deviceId, 'covers': covers}),
  );

  /// The number of the last file of each device whose changes are in it.
  final Map<String, int> covers;
  final List<SyncRecord> records;
}

/// Records on their way into a file. They are written one at a time, because a
/// whole journal at once would hold up the app.
final class EncodedRecords {
  final _bytes = BytesBuilder(copy: false);
  int _count = 0;

  bool get isEmpty => _count == 0;

  /// Adds a [record] that a function of records.dart has made. If the file would
  /// then have more than [mostBytes], this does nothing and returns false.
  bool add(String type, Map<String, Object?> record, {int? mostBytes}) {
    final encoded = _encode(SyncRecord.toJson(type, record));
    final length = _bytes.length + 1 + encoded.length + _mostAround;
    if (mostBytes != null && length > mostBytes) return false;
    if (_count++ > 0) _bytes.addByte(_comma);
    _bytes.add(encoded);
    return true;
  }

  /// The records with [fields] in front of them, as one JSON object.
  Uint8List _in(Map<String, Object?> fields) {
    final around = _encode({...fields, 'records': const <Object?>[]});
    final end = around.length - ']}'.length;
    return (BytesBuilder(copy: false)
          ..add(Uint8List.sublistView(around, 0, end))
          ..add(_bytes.takeBytes())
          ..add(Uint8List.sublistView(around, end)))
        .takeBytes();
  }

  static Uint8List _encode(Object json) => utf8.encode(jsonEncode(json));

  static const _comma = 0x2c;

  /// More than what an [OpsBatch] has around its records.
  static const _mostAround = 100;
}

/// What a device says about itself.
///
/// Nobody else ever writes that. So more can be added without a new version of
/// the format, and an older app leaves out what it doesn't know.
final class DeviceInfo {
  const DeviceInfo({
    required this.name,
    required this.platform,
    this.version,
    this.build,
  });

  /// Throws a [SealedFileException] if [file] isn't that.
  factory DeviceInfo.open(FileSealer sealer, String deviceId, Uint8List file) =>
      readSealed(
        () => DeviceInfo.fromJson(
          sealer.open(SyncFileName.device(deviceId), SealedType.device, file),
        ),
      );

  factory DeviceInfo.fromJson(Map<String, Object?> json) => DeviceInfo(
    name: json['name']! as String,
    platform: json['platform']! as String,
    version: json['version'] as String?,
    build: json['build'] as int?,
  );

  Uint8List seal(FileSealer sealer, String deviceId) => sealer.seal(
    SyncFileName.device(deviceId),
    SealedType.device,
    {'device_id': deviceId, ...toJson()},
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'platform': platform,
    'version': ?version,
    'build': ?build,
  };

  final String name;
  final String platform;

  /// Which version of the app it has, and the build number of that. Up to 1.0.1,
  /// it didn't say, and then both are null.
  final String? version;
  final int? build;

  @override
  bool operator ==(Object other) =>
      other is DeviceInfo &&
      other.name == name &&
      other.platform == platform &&
      other.version == version &&
      other.build == build;

  @override
  int get hashCode => Object.hash(name, platform, version, build);
}

List<SyncRecord> _records(Object? json) => [
  for (final record in json! as List<Object?>) SyncRecord.fromJson(record),
];
