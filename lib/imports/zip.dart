import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:math';
import 'dart:typed_data';

import '../data/imported.dart';

/// A file whose parts can be read without the rest of it.
abstract interface class FileBytes {
  int get length;

  /// The [count] bytes from [start] on, which are all there.
  Future<Uint8List> read(int start, int count);
}

/// A ZIP archive. Only the parts that are needed are read, as a backup can have
/// years of photos in it.
///
/// Everything here throws an [ImportException] if the archive is damaged.
final class ZipArchive {
  ZipArchive._(this._file, this._entries);

  /// Reads the list of files in the archive, which is at its end.
  static Future<ZipArchive> open(FileBytes file) async {
    // It ends with where the list is, and a comment that is almost never there.
    final tailLength = min(file.length, _endLength + 0xffff);
    final tail = await _part(file, file.length - tailLength, tailLength);
    var at = tailLength - _endLength;
    while (at >= 0 && tail.getUint32(at, Endian.little) != 0x06054b50) {
      at--;
    }
    if (at < 0) throw _damaged;
    var count = tail.getUint16(at + 10, Endian.little);
    var length = tail.getUint32(at + 12, Endian.little);
    var start = tail.getUint32(at + 16, Endian.little);

    // More than 4 GB or 65,535 files don't fit in there. Then there is another
    // end before this one, and in between is where that starts.
    if (count == 0xffff || length == _tooLarge || start == _tooLarge) {
      final pointerAt = file.length - tailLength + at - 20;
      final pointer = await _part(file, pointerAt, 20);
      if (pointer.getUint32(0, Endian.little) != 0x07064b50) throw _damaged;
      final end = await _part(file, pointer.getInt64(8, Endian.little), 56);
      if (end.getUint32(0, Endian.little) != 0x06064b50) throw _damaged;
      count = end.getInt64(32, Endian.little);
      length = end.getInt64(40, Endian.little);
      start = end.getInt64(48, Endian.little);
    }

    // About 100 bytes for each file.
    if (length > 64 << 20) throw _damaged;
    final list = await _part(file, start, length);
    final entries = <_Listed>[];
    try {
      for (var next = 0; entries.length < count;) {
        final entry = _Listed.at(next, list);
        entries.add(entry);
        next = entry.next;
      }
    } on RangeError {
      throw _damaged;
    }
    return ZipArchive._(file, entries);
  }

  static const _endLength = 22;

  final FileBytes _file;
  final List<_Listed> _entries;

  /// The names of the files in it, with the folders they are in.
  Iterable<String> get names => _entries.map((entry) => entry.name);

  /// The file called [name], which can't be larger than [limit].
  Future<PackedFile> read(String name, {required int limit}) async {
    final entry = _entries.firstWhere((entry) => entry.name == name);
    if (entry.isLocked) {
      throw const ImportException(
        "This file is locked with a password, so Privatium can't read it.",
      );
    }
    if (entry.length > limit || entry.packedLength > limit) {
      throw const ImportException('This file is too large to read.');
    }
    // The file has a header of its own, whose length the list doesn't say.
    final header = await _part(_file, entry.start, 30);
    if (header.getUint32(0, Endian.little) != 0x04034b50) throw _damaged;
    final nameLength = header.getUint16(26, Endian.little);
    final extraLength = header.getUint16(28, Endian.little);
    final bytes = await _part(
      _file,
      entry.start + 30 + nameLength + extraLength,
      entry.packedLength,
    );
    return PackedFile._(Uint8List.sublistView(bytes), entry);
  }

  static Future<ByteData> _part(FileBytes file, int start, int count) async {
    // Not the sum of the two, which can be too large for a number.
    if (start < 0 || count < 0 || start > file.length - count) throw _damaged;
    return ByteData.sublistView(await file.read(start, count));
  }
}

/// A file out of a [ZipArchive] that still has to be unpacked. That can take a
/// while, and can be done on another isolate.
final class PackedFile {
  PackedFile._(this._bytes, this._entry);

  final Uint8List _bytes;
  final _Listed _entry;

  Uint8List unpack() {
    final bytes = switch (_entry.method) {
      0 => _bytes,
      8 => _inflated(),
      _ => throw const ImportException(
        "This file is packed in a way that Privatium can't read.",
      ),
    };
    if (bytes.length != _entry.length || crc32(bytes) != _entry.checksum) {
      throw _damaged;
    }
    return bytes;
  }

  /// Stops as soon as there is more than there should be. A few bytes can be
  /// made to unpack to gigabytes.
  Uint8List _inflated() {
    final unpacked = _Limited(_entry.length);
    try {
      final decoder = ZLibDecoder(raw: true).startChunkedConversion(unpacked);
      for (var at = 0; at < _bytes.length; at += 0x10000) {
        final end = min(at + 0x10000, _bytes.length);
        decoder.add(Uint8List.sublistView(_bytes, at, end));
      }
      decoder.close();
    } on FormatException {
      throw _damaged;
    }
    return unpacked._bytes.takeBytes();
  }
}

/// What the list in an archive says about one of its files.
final class _Listed {
  _Listed({
    required this.name,
    required this.isLocked,
    required this.method,
    required this.checksum,
    required this.packedLength,
    required this.length,
    required this.start,
    required this.next,
  });

  /// Throws a [RangeError] if [list] ends too soon.
  factory _Listed.at(int at, ByteData list) {
    if (list.getUint32(at, Endian.little) != 0x02014b50) throw _damaged;
    final nameAt = at + 46;
    final extraAt = nameAt + list.getUint16(at + 28, Endian.little);
    final commentAt = extraAt + list.getUint16(at + 30, Endian.little);
    // A number that doesn't fit is in the extra part instead, in the order that
    // they are read in here.
    final large = _largeNumbers(list, extraAt, commentAt).iterator;
    int number(int at) => switch (list.getUint32(at, Endian.little)) {
      _tooLarge when large.moveNext() => large.current,
      final number => number,
    };
    return _Listed(
      name: utf8.decode(
        Uint8List.sublistView(list, nameAt, extraAt),
        allowMalformed: true,
      ),
      isLocked: list.getUint16(at + 8, Endian.little).isOdd,
      method: list.getUint16(at + 10, Endian.little),
      checksum: list.getUint32(at + 16, Endian.little),
      length: number(at + 24),
      packedLength: number(at + 20),
      start: number(at + 42),
      next: commentAt + list.getUint16(at + 32, Endian.little),
    );
  }

  final String name;
  final bool isLocked;
  final int method;
  final int checksum;
  final int packedLength;
  final int length;

  /// Where the file is in the archive.
  final int start;

  /// Where the next one is in the list.
  final int next;

  static List<int> _largeNumbers(ByteData list, int start, int end) {
    for (var at = start; at + 4 <= end;) {
      final kind = list.getUint16(at, Endian.little);
      final dataAt = at + 4;
      at = dataAt + list.getUint16(at + 2, Endian.little);
      if (kind != 1) continue;
      return [
        for (var next = dataAt; next + 8 <= at; next += 8)
          list.getInt64(next, Endian.little),
      ];
    }
    return const [];
  }
}

/// Stands for a number that is too large for its place.
const _tooLarge = 0xffffffff;

const _damaged = ImportException(
  'This file is damaged, or a part of it is missing.',
);

final class _Limited implements Sink<List<int>> {
  _Limited(this._limit);

  final int _limit;
  final _bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> data) {
    if (_bytes.length + data.length > _limit) throw _damaged;
    _bytes.add(data);
  }

  @override
  void close() {}
}

/// The checksum that ZIP archives use.
int crc32(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc = _crcTable[(crc ^ byte) & 0xff] ^ crc >> 8;
  }
  return crc ^ 0xffffffff;
}

final _crcTable = Uint32List.fromList([
  for (var byte = 0; byte < 256; byte++)
    Iterable<int>.generate(8)
        .fold(byte, (crc, _) => crc.isOdd ? 0xedb88320 ^ crc >> 1 : crc >> 1),
]);
