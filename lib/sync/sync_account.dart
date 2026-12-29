import 'storage.dart';

/// Someone's account at the service that has the shared folder.
abstract interface class SyncAccount {
  /// Whether this copy of the app knows how to sign in.
  bool get isAvailable;

  /// Asks someone to sign in, and returns what [open] needs to get in again from
  /// then on. Null if they decide not to. Throws a [StorageException] if it
  /// doesn't work out.
  ///
  /// What it returns is a secret, so it goes into the encrypted journal.
  Future<String?> signIn();

  /// Takes the question of [signIn] back, if there is one.
  void cancel();

  /// The shared folder of whoever has signed in.
  SyncStorage open(String signIn);
}
