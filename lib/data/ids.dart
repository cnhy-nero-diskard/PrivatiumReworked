import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

/// A UUIDv7, which every record gets on the device that makes it. Ids sort by
/// the time in them.
String newRecordId({DateTime? now, Random? random}) {
  final bytes = _randomBytes(random);
  final milliseconds = (now ?? DateTime.now()).millisecondsSinceEpoch;
  for (var at = 0; at < 6; at++) {
    bytes[at] = milliseconds >> (8 * (5 - at));
  }
  return _written(bytes, version: 7);
}

/// A UUIDv4, which names this copy of the journal to its other copies, or one
/// time that it is open. Unlike a record's id, it doesn't even say when it was
/// made.
String newDeviceId({Random? random}) =>
    _written(_randomBytes(random), version: 4);

/// A UUIDv8 made out of [name], for what several devices may import. Each then
/// has it under the same id, so this can never change.
String importedRecordId(String name) => _written(
  Uint8List.fromList(sha256.convert(utf8.encode(name)).bytes.sublist(0, 16)),
  version: 8,
);

Uint8List _randomBytes(Random? random) {
  final source = random ?? Random.secure();
  return Uint8List.fromList(List.generate(16, (_) => source.nextInt(256)));
}

/// As in RFC 9562: the version is the first half of byte 6, and byte 8 starts
/// with the bits 10.
String _written(Uint8List bytes, {required int version}) {
  bytes[6] = version << 4 | bytes[6] & 0x0f;
  bytes[8] = 0x80 | bytes[8] & 0x3f;
  final hex = [
    for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
  ];
  return [
    hex.sublist(0, 4),
    hex.sublist(4, 6),
    hex.sublist(6, 8),
    hex.sublist(8, 10),
    hex.sublist(10),
  ].map((part) => part.join()).join('-');
}
