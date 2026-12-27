import 'dart:convert';
import 'dart:ffi';
import 'dart:io' show Platform;
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:sodium/sodium.ffi.dart' show LibSodiumFFI;

import '../data/imported.dart';

/// A text as the old Privatium encrypted it: with AES-256-GCM, and a key that is
/// made out of the password and a salt for this text alone.
final class SealedText {
  const SealedText._(this.bytes, this.nonce, this.salt);

  /// What is in [stored], or null if that isn't encrypted. Then it is a text from
  /// before the old app did that, or an empty one.
  static SealedText? of(String stored) {
    if (!stored.startsWith('{')) return null;
    final Object? json;
    try {
      json = jsonDecode(stored);
    } on FormatException {
      return null;
    }
    if (json case {'encrypted': final bytes}) {
      return SealedText._(
        _decoded(bytes),
        _decoded(json['iv']),
        _decoded(json['salt']),
      );
    }
    return null;
  }

  /// Nothing if it is missing or damaged, which no password opens.
  static Uint8List _decoded(Object? base64) {
    if (base64 is! String) return Uint8List(0);
    try {
      return base64Decode(base64);
    } on FormatException {
      return Uint8List(0);
    }
  }

  /// With 16 at the end that show if any of it was changed.
  final Uint8List bytes;
  final Uint8List nonce;
  final Uint8List salt;
}

/// Opens what the old Privatium has encrypted. This app never encrypts anything
/// this way.
///
/// Making the key for a text takes 100,000 rounds of SHA-256, and there are up to
/// four texts in each entry. So all but one of the processor's cores work on
/// them, and libsodium does the rounds.
abstract final class OldCipher {
  static const _rounds = 100000;
  static const _tagBytes = 16;

  /// How many texts are done in one go. It is also how often [openAll] says how
  /// far it is, and can be stopped.
  static const _atOnce = 8;

  /// What is in each of [texts], or null where [password] doesn't open it.
  ///
  /// [onProgress] is called with how many are done. As soon as [isStopped], the
  /// rest is left as null.
  static Future<List<String?>> openAll(
    List<SealedText> texts, {
    required String password,
    void Function(int done)? onProgress,
    bool Function()? isStopped,
  }) async {
    final passwordBytes = utf8.encode(password);
    final opened = List<String?>.filled(texts.length, null);
    var next = 0;
    var done = 0;

    Future<void> work() async {
      while (next < texts.length && !(isStopped?.call() ?? false)) {
        final start = next;
        next = min(start + _atOnce, texts.length);
        final some = texts.sublist(start, next);
        opened.setAll(start, await _elsewhere(some, passwordBytes));
        onProgress?.call(done += some.length);
      }
    }

    final workers = (Platform.numberOfProcessors - 1).clamp(1, 8);
    await Future.wait([for (var made = 0; made < workers; made++) work()]);
    return opened;
  }

  static Future<List<String?>> _elsewhere(
    List<SealedText> texts,
    Uint8List password,
  ) => Isolate.run(() {
    if (_sodium.sodium_init() < 0) throw StateError("libsodium can't start.");
    if (_sodium.crypto_aead_aes256gcm_is_available() == 0) {
      throw const ImportException(
        'The processor of this device is too old to open what the old '
        'Privatium encrypted. Another device can do it.',
      );
    }
    return [for (final text in texts) _open(text, password)];
  });

  static String? _open(SealedText text, Uint8List password) {
    final length = text.bytes.length - _tagBytes;
    final nonceBytes = _sodium.crypto_aead_aes256gcm_npubbytes();
    if (length < 0 || text.nonce.length != nonceBytes) return null;
    final keyBytes = oldKey(password, text.salt, rounds: _rounds);
    return using((arena) {
      final key = arena.copyOf(keyBytes);
      final opened = arena<Uint8>(max(length, 1));
      try {
        final result = _sodium.crypto_aead_aes256gcm_decrypt(
          opened.cast(),
          nullptr,
          nullptr,
          arena.copyOf(text.bytes).cast(),
          text.bytes.length,
          nullptr,
          0,
          arena.copyOf(text.nonce).cast(),
          key.cast(),
        );
        if (result != 0) return null;
        return utf8.decode(opened.asTypedList(length));
      } on FormatException {
        return null;
      } finally {
        _sodium.sodium_memzero(key.cast(), keyBytes.length);
        _sodium.sodium_memzero(opened.cast(), length);
      }
    });
  }
}

const _sodium = LibSodiumFFI();

/// PBKDF2 with HMAC-SHA256, for a key of 32 bytes. libsodium has no function for
/// it, but it has the HMAC, which is where all the time goes.
Uint8List oldKey(
  Uint8List password,
  Uint8List salt, {
  required int rounds,
}) => using((arena) {
  const hashBytes = 32;
  final stateBytes = _sodium.crypto_auth_hmacsha256_statebytes();
  // What the HMAC is after it has read the password, to start each round from.
  final fresh = arena<Uint8>(stateBytes);
  final state = arena<Uint8>(stateBytes);
  final hash = arena<Uint8>(hashBytes);
  final key = arena.copyOf(password);
  _sodium.crypto_auth_hmacsha256_init(
    fresh.cast(),
    key.cast(),
    password.length,
  );

  // Eight bytes at a time, which is faster.
  final freshWords = fresh.cast<Uint64>().asTypedList(stateBytes ~/ 8);
  final stateWords = state.cast<Uint64>().asTypedList(stateBytes ~/ 8);
  final hashWords = hash.cast<Uint64>().asTypedList(hashBytes ~/ 8);
  void hashOf(Pointer<Uint8> message, int length) {
    stateWords.setAll(0, freshWords);
    _sodium.crypto_auth_hmacsha256_update(state.cast(), message.cast(), length);
    _sodium.crypto_auth_hmacsha256_final(state.cast(), hash.cast());
  }

  // The first block of the key, which is all of it.
  final first = Uint8List.fromList([...salt, 0, 0, 0, 1]);
  hashOf(arena.copyOf(first), first.length);
  final sum = Uint64List.fromList(hashWords);
  for (var round = 1; round < rounds; round++) {
    hashOf(hash, hashBytes);
    for (var at = 0; at < sum.length; at++) {
      sum[at] ^= hashWords[at];
    }
  }
  _sodium
    ..sodium_memzero(key.cast(), password.length)
    ..sodium_memzero(fresh.cast(), stateBytes)
    ..sodium_memzero(state.cast(), stateBytes)
    ..sodium_memzero(hash.cast(), hashBytes);
  return Uint8List.sublistView(sum);
});

extension on Arena {
  /// [bytes] in memory that libsodium can read.
  Pointer<Uint8> copyOf(Uint8List bytes) {
    final copy = this<Uint8>(max(bytes.length, 1));
    copy.asTypedList(bytes.length).setAll(0, bytes);
    return copy;
  }
}
