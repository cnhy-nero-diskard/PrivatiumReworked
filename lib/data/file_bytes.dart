import 'dart:typed_data';

/// A file whose parts can be read without the rest of it.
abstract interface class FileBytes {
  int get length;

  /// The [count] bytes from [start] on, which are all there.
  Future<Uint8List> read(int start, int count);
}
