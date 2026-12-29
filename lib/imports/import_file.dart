import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../data/file_bytes.dart';
import '../data/imported.dart';

/// A file that someone has chosen, to import it or to send it.
///
/// It is read where it is. A copy in the app's own folder would be a journal that
/// isn't encrypted. The native halves are ImportFile.kt and ImportFile.swift.
final class ImportFile implements FileBytes {
  ImportFile._(this.length);

  static const _channel = MethodChannel('privatium/import_file');

  /// How much of a file is passed on in one go.
  static const _atOnce = 1 << 20;

  /// The one that is open. The native halves only keep the last one.
  static ImportFile? _open;

  /// Lets someone choose a file, and opens it. Null if they don't choose any.
  /// The one from before is closed first.
  static Future<ImportFile?> choose() async {
    await _open?.close();
    final length = await _ask<int>('choose');
    return length == null ? null : _open = ImportFile._(length);
  }

  /// Takes away what [choose] shows and closes the file, for when nobody waits
  /// for them any more.
  static Future<void> cancel() async {
    await _ask('cancel');
    await _open?.close();
  }

  @override
  final int length;

  @override
  Future<Uint8List> read(int start, int count) async {
    final bytes = BytesBuilder(copy: false);
    while (bytes.length < count) {
      // It would be a part of another file by now.
      if (_open != this) throw const ImportException('That file was closed.');
      final some = await _ask<Uint8List>('read', {
        'start': start + bytes.length,
        'count': min(count - bytes.length, _atOnce),
      });
      bytes.add(some!);
    }
    return bytes.takeBytes();
  }

  /// Does nothing if it is closed already, such as because another one was
  /// chosen.
  Future<void> close() async {
    if (_open != this) return;
    _open = null;
    await _ask('close');
  }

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
