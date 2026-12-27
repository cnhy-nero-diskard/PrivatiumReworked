import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/imports/zip.dart';

import '../support/import_files.dart';

const _limit = 1 << 20;

/// An archive with the places for numbers that are only that large if there are
/// more than 4 GB or 65,535 files.
///
/// Made by Python's zipfile, which uses them if zipfile.ZIP64_LIMIT is small.
Uint8List _withLargeNumbers() {
  final archive = base64Decode(
    'UEsDBC0AAAAAAAAAIVzqJXGL//////////8RABQAbWVkaWEvcGhvdG8vYS5qcGcBABAAQQAA'
    'AAAAAABBAAAAAAAAAG5vdCBhIHBob3RvLCBub3QgYSBwaG90bywgbm90IGEgcGhvdG8sIG5v'
    'dCBhIHBob3RvLCBub3QgYSBwaG90bywgUEsDBC0AAAAIAAAAIVwFMGfP//////////8PABQA'
    'RGlhcm9CYWNrdXAueG1sAQAQAD0AAAAAAAAANwAAAAAAAACzSUksSVQoSy0qzszPs1UyUrKz'
    'KUlMyklVyEvMTbVVSslMLMqPT80rKcpMLQbK6YMlgTRImx0AUEsBAi0DLQAAAAAAAAAhXOol'
    'cYv//////////xEAFAAAAAAAAAAAAIABAAAAAG1lZGlhL3Bob3RvL2EuanBnAQAQAEEAAAAA'
    'AAAAQQAAAAAAAABQSwECLQMtAAAACAAAACFcBTBnz///////////DwAcAAAAAAAAAAAAgAH/'
    '////RGlhcm9CYWNrdXAueG1sAQAYAD0AAAAAAAAANwAAAAAAAACEAAAAAAAAAFBLBgYsAAAA'
    'AAAAAC0ALQAAAAAAAAAAAAIAAAAAAAAAAgAAAAAAAACsAAAAAAAAAPwAAAAAAAAAUEsGBwAA'
    'AACoAQAAAAAAAAEAAABQSwUGAAAAAAIAAgCsAAAA/AAAAAAA',
  );
  // Where the list of files is did fit, so nothing would look further.
  ByteData.sublistView(archive)
      .setUint32(archive.length - 6, 0xffffffff, Endian.little);
  return archive;
}

Future<String> _read(Uint8List archive, String name, {int limit = _limit}) =>
    _open(archive).then(
      (opened) async =>
          utf8.decode((await opened.read(name, limit: limit)).unpack()),
    );

Future<ZipArchive> _open(Uint8List archive) =>
    ZipArchive.open(FakeFile(archive));

void main() {
  final words = 'All work and no play. ' * 200;
  final files = {
    'media/photo/a.jpg': List.generate(5000, (at) => at * 7 % 256),
    'DiaroBackup.xml': utf8.encode(words),
    'empty': <int>[],
  };

  for (final packed in [true, false]) {
    test('files come out as they were, packed: $packed', () async {
      final archive = zipOf(files, packed: packed);
      expect((await _open(archive)).names, files.keys);
      expect(await _read(archive, 'DiaroBackup.xml'), words);
      expect(await _read(archive, 'empty'), '');
    });
  }

  test('only what is needed is read', () async {
    final random = Random(1);
    final photo = List.generate(1 << 20, (_) => random.nextInt(256));
    final file = FakeFile(zipOf({'a.jpg': photo, 'b': utf8.encode(words)}));
    final archive = await ZipArchive.open(file);
    await archive.read('b', limit: _limit);
    expect(file.length, greaterThan(1 << 20));
    expect(file.bytesRead, lessThan(80000));
  });

  test('a comment at the end is fine', () async {
    final archive = zipOf(files);
    final comment = utf8.encode('made on a Monday');
    archive[archive.length - 2] = comment.length;
    expect(
      await _read(Uint8List.fromList([...archive, ...comment]), 'empty'),
      '',
    );
  });

  test('so are the larger numbers of an archive of many gigabytes', () async {
    final archive = _withLargeNumbers();
    expect(
      await _read(archive, 'DiaroBackup.xml'),
      '<data version="2"><table name="diaro_entries"></table></data>',
    );
  });

  test('a place far behind the end of the file is refused', () async {
    final archive = _withLargeNumbers();
    final text = latin1.decode(archive);
    final end = text.indexOf('PK\x06\x06');
    final pointer = text.indexOf('PK\x06\x07');
    // Of the last file, of the list of files, and of the end that says where
    // that is.
    for (final at in [end - 8, end + 48, pointer + 8]) {
      final damaged = Uint8List.fromList(archive);
      ByteData.sublistView(damaged)
          .setInt64(at, 0x7fffffffffffffff, Endian.little);
      await expectLater(
        _read(damaged, 'DiaroBackup.xml'),
        throwsA(isA<ImportException>()),
        reason: '$at',
      );
    }
  });

  test('a file that is too large is refused before it is read', () async {
    final archive = zipOf(files);
    await expectLater(
      _read(archive, 'DiaroBackup.xml', limit: words.length - 1),
      throwsA(isA<ImportException>()),
    );
    expect(await _read(archive, 'DiaroBackup.xml', limit: words.length), words);
  });

  test('one that unpacks to more than it says is stopped', () async {
    final archive = zipOf({'bomb': Uint8List(50 << 20)});
    // How long it is, in the list at the end.
    final list = archive.length - 22 - 46 - 'bomb'.length;
    ByteData.sublistView(archive).setUint32(list + 24, 1000, Endian.little);
    final packed = await (await _open(archive)).read('bomb', limit: _limit);
    expect(packed.unpack, throwsA(isA<ImportException>()));
  });

  test('one with a password is refused', () async {
    final archive = zipOf({'a': utf8.encode(words)});
    final list = archive.length - 22 - 46 - 1;
    archive[list + 8] |= 1;
    await expectLater(
      _read(archive, 'a'),
      throwsA(
        isA<ImportException>().having(
          (error) => error.message,
          'message',
          contains('password'),
        ),
      ),
    );
  });

  test('damage is noticed, wherever it is', () async {
    final archive = zipOf({'a': utf8.encode(words), 'b': utf8.encode('b')});
    Future<void> tryOut(Uint8List damaged, String how) async {
      try {
        // What it says is right, or it isn't read at all.
        expect(await _read(damaged, 'a'), words, reason: how);
      } on ImportException {
        // As it should be.
      } on StateError {
        // The name is another one now.
      }
    }

    for (var length = 0; length < archive.length; length++) {
      await tryOut(Uint8List.sublistView(archive, 0, length), 'cut: $length');
    }
    for (var at = 0; at < archive.length; at++) {
      for (final flip in [0x01, 0x80, 0xff]) {
        final damaged = Uint8List.fromList(archive)..[at] ^= flip;
        await tryOut(damaged, 'byte $at ^ $flip');
      }
    }
  });

  test('the checksum is the one everyone uses', () {
    expect(crc32(ascii.encode('123456789')), 0xcbf43926);
    expect(crc32([]), 0);
  });
}
