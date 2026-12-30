import 'dart:async';

import 'package:privatium/sync/storage.dart';
import 'package:privatium/sync/sync_account.dart';

import 'memory_storage.dart';

/// An account that has a [MemoryFolder] in it.
final class FakeAccount implements SyncAccount {
  FakeAccount(this.folder);

  MemoryFolder folder;

  /// Another way to the folder than [MemoryStorage], if it is set.
  SyncStorage Function(MemoryFolder folder)? service;

  @override
  bool isAvailable = true;

  /// What someone does when they are asked to sign in.
  Future<String?> Function() answer = () async => secret;

  /// What [signIn] returns, which nobody else may ever see.
  static const secret = 'the secret of the account';

  /// How often someone was asked.
  int asked = 0;
  bool wasCancelled = false;

  /// Every way to the folder that was opened.
  final opened = <MemoryStorage>[];

  /// All that was asked of the folder, such as "list" or "write keyring.enc".
  final requests = <String>[];

  /// See [MemoryStorage].
  Future<void> Function()? wait;
  void Function(String request)? before;
  void Function(String request)? after;
  FutureOr<void> Function(String name, int at)? beforePart;

  bool _isOffline = false;
  set isOffline(bool isOffline) {
    _isOffline = isOffline;
    for (final storage in opened) {
      storage.isOffline = isOffline;
    }
  }

  @override
  Future<String?> signIn() {
    asked++;
    return answer();
  }

  @override
  void cancel() => wasCancelled = true;

  @override
  SyncStorage open(String signIn) {
    if (signIn != secret) {
      throw const StorageException(StorageProblem.signedOut);
    }
    if (service case final service?) return service(folder);
    final storage = MemoryStorage(folder)
      ..isOffline = _isOffline
      ..wait = (() async => await wait?.call())
      ..before = (request) {
        requests.add(request);
        before?.call(request);
      }
      ..after = ((request) => after?.call(request))
      ..beforePart = (name, at) => beforePart?.call(name, at);
    opened.add(storage);
    return storage;
  }
}
