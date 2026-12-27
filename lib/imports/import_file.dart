import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../data/imported.dart';
import 'zip.dart';

/// A file that someone has chosen to import.
///
/// It is read where it is. A copy in the app's own folder would be a journal that
/// isn't encrypted. The native halves are ImportFile.kt and ImportFile.swift.
final class ImportFile implements FileBytes {
  ImportFile._(this.length);

  static const _channel = MethodChannel('privatium/import_file');

  /// How much of a file is passed on in one go.
  static const _atOnce = 1 << 20;

  /// Lets someone choose a file, and opens it. Null if they don't choose any.
  /// The one from before is closed then.
  static Future<ImportFile?> choose() async {
    final length = await _ask<int>('choose');
    return length == null ? null : ImportFile._(length);
  }

  /// Takes away what [choose] shows, for when nobody waits for it any more.
  static Future<void> cancel() => _ask('cancel');

  @override
  final int length;

  @override
  Future<Uint8List> read(int start, int count) async {
    final bytes = BytesBuilder(copy: false);
    while (bytes.length < count) {
      final some = await _ask<Uint8List>('read', {
        'start': start + bytes.length,
        'count': min(count - bytes.length, _atOnce),
      });
      bytes.add(some!);
    }
    return bytes.takeBytes();
  }

  Future<void> close() => _ask('close');

  static Future<T?> _ask<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw ImportException(
        error.code == 'elsewhere'
            ? "Privatium can't read that file where it is. Save it on this "
                  'device first, and choose it there.'
            : "That file can't be read. It may have been moved or deleted, or "
                  "it isn't on this device and couldn't be downloaded.",
      );
    }
  }
}
