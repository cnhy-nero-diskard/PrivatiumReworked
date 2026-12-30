import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

import '../vault/keyring.dart';
import '../vault/vault_crypto.dart';

/// What is in a file, as its header says.
enum SealedType {
  ops(1, version: 1),
  snapshot(2, version: 1),
  device(3, version: 1),

  /// One that stays on this device: see DraftFiles.
  draft(4, version: 1),

  /// This one keeps its version, whatever happens to the others. It is how an
  /// app that can't read those any more finds out that there is a newer one. See
  /// UpdateNote.
  update(5, version: 1);

  const SealedType(this.id, {required this.version});

  final int id;

  /// The version of its format. An app refuses a file with a higher one.
  final int version;
}

/// Seals what is synced, and opens what this journal's other devices have
/// sealed. Encrypted file layout in the plan has the format.
///
/// Each file is bound to its name and its header, so one that was renamed or
/// swapped with another doesn't open. Nor does it show how much is in it, as it
/// is filled up to one of a few sizes.
final class FileSealer {
  FileSealer(this._crypto, this._dataKey, this._keyId);

  /// PRVT.
  static const _magic = [0x50, 0x52, 0x56, 0x54];
  static const _nonceAt = 6 + Keyring.keyIdBytes;
  static const _headerBytes = _nonceAt + VaultCrypto.nonceBytes;
  static const _lengthBytes = 4;

  /// Files up to this size come in four sizes, and longer ones in multiples of
  /// it.
  static const largestBucket = 256 * 1024;
  static const _buckets = [4 * 1024, 16 * 1024, 64 * 1024, largestBucket];

  /// How much text fits into a file of [largestBucket].
  static const mostText = largestBucket - _lengthBytes;

  final VaultCrypto _crypto;
  final SecureKey _dataKey;
  final Uint8List _keyId;
  bool _closed = false;

  /// Whether [keyring] is the one of the journal that this seals for.
  bool isFor(Keyring keyring) => listEquals(keyring.keyId, _keyId);

  /// Has to be called before the data key is wiped. Using it after that would
  /// crash the app, so from now on this throws instead.
  void close() => _closed = true;

  /// Seals [content] as the file called [name].
  Uint8List seal(String name, SealedType type, Map<String, Object?> content) =>
      sealEncoded(name, type, utf8.encode(jsonEncode(content)));

  /// Like [seal], for what is JSON in UTF-8 already.
  Uint8List sealEncoded(String name, SealedType type, Uint8List json) {
    _checkOpen();
    final nonce = _crypto.randomBytes(VaultCrypto.nonceBytes);
    final header = Uint8List(_headerBytes)
      ..setAll(0, _magic)
      ..[4] = type.version
      ..[5] = type.id
      ..setAll(6, _keyId)
      ..setAll(_nonceAt, nonce);
    final encrypted = _crypto.encrypt(
      _padded(json),
      key: _dataKey,
      nonce: nonce,
      associatedData: _associatedData(header, name),
    );
    return (BytesBuilder(copy: false)
          ..add(header)
          ..add(encrypted))
        .takeBytes();
  }

  /// Opens a [file] that has the name [name]. Throws a [SealedFileException]
  /// unless it is exactly what one of the journal's devices has sealed under
  /// that name.
  Map<String, Object?> open(String name, SealedType type, Uint8List file) =>
      decoded(openEncoded(name, type, file));

  /// What [openEncoded] returns, as JSON. Throws a [SealedFileException] if it
  /// isn't that.
  static Map<String, Object?> decoded(Uint8List json) =>
      readSealed(() => jsonDecode(utf8.decode(json)) as Map<String, Object?>);

  /// Like [open], but leaves it at JSON in UTF-8.
  Uint8List openEncoded(String name, SealedType type, Uint8List file) {
    _checkOpen();
    if (file.length < _headerBytes + VaultCrypto.tagBytes ||
        !listEquals(file.sublist(0, _magic.length), _magic)) {
      throw const SealedFileException(SealedFileProblem.damaged);
    }
    if (file[4] > type.version) {
      throw const SealedFileException(SealedFileProblem.newerVersion);
    }
    final keyId = file.sublist(6, _nonceAt);
    if (!listEquals(keyId, _keyId)) {
      throw const SealedFileException(SealedFileProblem.otherKey);
    }
    final header = Uint8List.sublistView(file, 0, _headerBytes);
    final padded = _crypto.decrypt(
      Uint8List.sublistView(file, _headerBytes),
      key: _dataKey,
      nonce: Uint8List.sublistView(file, _nonceAt, _headerBytes),
      associatedData: _associatedData(header, name),
    );
    if (padded == null || file[4] != type.version || file[5] != type.id) {
      throw const SealedFileException(SealedFileProblem.damaged);
    }
    return _unpadded(padded);
  }

  void _checkOpen() {
    if (_closed) throw StateError('The journal is locked.');
  }

  static Uint8List _associatedData(Uint8List header, String name) =>
      Uint8List.fromList([...header, ...utf8.encode(name)]);

  /// The length, the text, and zeros up to one of the sizes.
  static Uint8List _padded(Uint8List text) {
    final padded = Uint8List(_bucketFor(_lengthBytes + text.length));
    ByteData.sublistView(padded).setUint32(0, text.length);
    return padded..setAll(_lengthBytes, text);
  }

  static Uint8List _unpadded(Uint8List padded) {
    if (padded.length >= _lengthBytes) {
      final end = _lengthBytes + ByteData.sublistView(padded).getUint32(0);
      if (end <= padded.length) {
        return Uint8List.sublistView(padded, _lengthBytes, end);
      }
    }
    throw const SealedFileException(SealedFileProblem.damaged);
  }

  static int _bucketFor(int length) => _buckets.firstWhere(
    (size) => length <= size,
    orElse: () => (length / largestBucket).ceil() * largestBucket,
  );
}

/// Does [read], which makes something out of what was in a sealed file. If that
/// isn't as it should be, this throws a [SealedFileException], and none of it is
/// used.
T readSealed<T>(T Function() read) {
  try {
    return read();
  } on FormatException {
    throw const SealedFileException(SealedFileProblem.damaged);
  } on TypeError {
    throw const SealedFileException(SealedFileProblem.damaged);
  }
}

enum SealedFileProblem {
  /// A newer version of the app has made it.
  newerVersion,

  /// It belongs to another journal.
  otherKey,

  /// It isn't what was sealed under this name, by accident or on purpose.
  damaged,
}

/// A file from another device can't be used. Nothing of it is.
final class SealedFileException implements Exception {
  const SealedFileException(this.problem);

  final SealedFileProblem problem;

  @override
  String toString() => 'SealedFileException: ${problem.name}';
}
