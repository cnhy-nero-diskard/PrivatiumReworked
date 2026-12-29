import 'dart:io';

import '../data/day.dart';

/// Keeps the journal as it was before a new version of the app changes its
/// tables. If that version has a mistake in it, this can take the journal's
/// place.
///
/// It is a copy of the encrypted file, so it opens with the same key. It is next
/// to the journal, and is never sent anywhere. Its name says which tables it has
/// and on which day it was made, as in journal.v4.2026-12-29.db.
final class JournalCopy {
  JournalCopy(this._folder, {this._now = DateTime.now});

  /// Where the vault has its files.
  final Directory _folder;
  final DateTime Function() _now;

  /// What isn't complete yet. If the app is stopped, this stays behind, and the
  /// next one is written over it.
  File get _copying => File('${_folder.path}/copying');

  /// Copies [journal], which has version [tables] of its tables. Nobody may write
  /// in it meanwhile. Throws a [JournalNotCopied] if that doesn't work.
  Future<void> make(File journal, {required int tables}) async {
    final name = 'journal.v$tables.${Day.of(_now())}.db';
    try {
      await journal.copy(_copying.path);
      final copy = await _copying.open(mode: FileMode.append);
      try {
        await copy.flush();
      } finally {
        await copy.close();
      }
      // Only what is complete gets the name.
      await _copying.rename('${_folder.path}/$name');
    } on FileSystemException catch (error) {
      await _drop(_copying);
      throw JournalNotCopied(isFull: error.osError?.errorCode == _noSpace);
    }
  }

  /// What macOS and Android call it when the storage is full (ENOSPC).
  static const _noSpace = 28;

  static Future<void> _drop(File file) async {
    try {
      if (file.existsSync()) await file.delete();
    } on FileSystemException {
      // Nothing reads it.
    }
  }
}

/// The journal couldn't be copied before its tables change. So they haven't.
final class JournalNotCopied implements Exception {
  const JournalNotCopied({required this.isFull});

  /// Whether that is because there is no room for it.
  final bool isFull;

  @override
  String toString() => 'JournalNotCopied';
}
