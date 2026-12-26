import 'dart:typed_data';

String toHex(List<int> bytes) =>
    [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();

Uint8List fromHex(String text) => Uint8List.fromList([
  for (var at = 0; at < text.length; at += 2)
    int.parse(text.substring(at, at + 2), radix: 16),
]);
