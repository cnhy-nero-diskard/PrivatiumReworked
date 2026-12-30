import 'dart:convert';
import 'dart:math' show max;
import 'dart:typed_data';

import '../data/file_bytes.dart';
import '../data/imported.dart' show ImportException;
import '../imports/zip.dart';
import 'changelog.dart';

/// What an APK says about the app in it. That is also what Android goes by.
final class Apk {
  const Apk({
    required this.appId,
    required this.version,
    required this.build,
    required this.android,
    required this.news,
  });

  /// Reads the few parts of [file] that this is in. Throws an [ImportException]
  /// if it isn't an APK, or if a part of it is missing.
  static Future<Apk> read(FileBytes file) async {
    final archive = await ZipArchive.open(file);
    Future<Uint8List?> find(String name) async => archive.names.contains(name)
        ? (await archive.read(name, limit: 1 << 20)).unpack()
        : null;
    final manifest = await find('AndroidManifest.xml');
    if (manifest == null) throw _notAnApk;
    final (:appId, :version, :build, :android) = _readManifest(manifest);
    final changelog = await find('assets/flutter_assets/${Changelog.asset}');
    return Apk(
      appId: appId,
      version: version,
      build: build,
      android: android,
      news: changelog == null
          ? ''
          : Changelog.parse(utf8.decode(changelog)).newsOf(version) ?? '',
    );
  }

  /// Which app it is. Android only lets it replace the one with the same id.
  final String appId;

  /// What people see, such as 1.2.0.
  final String version;

  final int build;

  /// The oldest Android that it runs on, by its API level, such as 28 for Android
  /// 9. Null if the app doesn't say.
  final int? android;

  /// What's new in this version, or nothing if the app doesn't say.
  final String news;
}

const _notAnApk = ImportException("This file isn't an app for Android.");

/// Reads the outermost element of a manifest, and the one that says which Android
/// it needs.
///
/// In an APK, XML is a row of blocks. Each starts with what it is, how long its
/// header is, and how long all of it is. The first ones have the texts, and the
/// numbers of the attributes that Android knows. See ResourceTypes.h in the
/// source of Android.
({String appId, String version, int build, int? android}) _readManifest(
  Uint8List manifest,
) {
  final bytes = ByteData.sublistView(manifest);
  int short(int at) => bytes.getUint16(at, Endian.little);
  int long(int at) => bytes.getUint32(at, Endian.little);
  try {
    if (short(0) != 0x0003) throw _notAnApk;
    var texts = 0;
    var numbers = 0;
    var numbersEnd = 0;
    int next(int at) => at + max(8, long(at + 4));
    var at = short(2);
    for (; short(at) != _element; at = next(at)) {
      if (short(at) == 0x0001) texts = at;
      if (short(at) == 0x0180) {
        numbers = at + short(at + 2);
        numbersEnd = at + long(at + 4);
      }
    }
    // They are in UTF-16. A manifest never has the other kind, which has a mark.
    if (long(texts + 16) & 0x0100 != 0) throw _notAnApk;

    String text(int index) {
      final start = long(texts + short(texts + 2) + 4 * index);
      final lengthAt = texts + long(texts + 20) + start;
      return String.fromCharCodes([
        for (var left = short(lengthAt), next = lengthAt + 2; left > 0; left--)
          short(next + 2 * (short(lengthAt) - left)),
      ]);
    }

    /// What the element at [at] says about itself.
    Iterable<({int name, int? number, int kind, int value})> attributes(
      int at,
    ) sync* {
      final first = at + 16 + short(at + 24);
      for (var index = 0; index < short(at + 28); index++) {
        final attribute = first + index * short(at + 26);
        final name = long(attribute + 4);
        final numberAt = numbers + 4 * name;
        yield (
          name: name,
          number: numberAt < numbersEnd ? long(numberAt) : null,
          kind: bytes.getUint8(attribute + 15),
          value: long(attribute + 16),
        );
      }
    }

    String? appId;
    String? version;
    int? build;
    for (final (:name, :number, :kind, :value) in attributes(at)) {
      switch ((number, kind)) {
        case (null, _text) when text(name) == 'package':
          appId = text(value);
        case (_versionCode, _decimal || _hexadecimal):
          build = value;
        case (_versionName, _text):
          version = text(value);
      }
    }
    if (appId == null || version == null || build == null) throw _notAnApk;

    int? android;
    final end = long(4);
    for (at = next(at); android == null && at < end; at = next(at)) {
      if (short(at) != _element || text(long(at + 20)) != 'uses-sdk') continue;
      for (final (name: _, :number, :kind, :value) in attributes(at)) {
        // It is a text for an Android that isn't finished yet.
        if (number == _minSdkVersion && kind != _text) android = value;
      }
    }
    return (appId: appId, version: version, build: build, android: android);
  } on RangeError {
    throw _notAnApk;
  }
}

/// The start of an element.
const _element = 0x0102;

// The attributes that Android knows, from android.R.attr
const _minSdkVersion = 0x0101020c;
const _versionCode = 0x0101021b;
const _versionName = 0x0101021c;

// The kinds of values
const _text = 0x03;
const _decimal = 0x10;
const _hexadecimal = 0x11;
