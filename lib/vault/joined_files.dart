import 'dart:io';

import 'journal_copy.dart';
import 'keyring.dart';

/// Puts other files in the place of the journal's own, for when it becomes part
/// of another journal. Either both of them are replaced or none.
///
/// The new files are made in a folder next to the old ones. When they are ready,
/// that folder gets another name, which happens in one step. From then on they
/// count, and [finish] can move them where they belong, also after a restart.
final class JoinedFiles {
  JoinedFiles(this._folder)
    : _joining = Directory('${_folder.path}/joining'),
      _joined = Directory('${_folder.path}/joined');

  static const _journalName = 'journal.db';

  /// Where the vault has its files.
  final Directory _folder;
  final Directory _joining;
  final Directory _joined;

  /// The new journal, before [use].
  File get journal => File('${_joining.path}/$_journalName');

  /// Starts with a copy of the journal, which has to be closed.
  Future<void> prepare(Keyring keyring) async {
    await drop();
    await _joining.create();
    await _oldJournal.copy(journal.path);
    await KeyringFile(_joining).write(keyring);
  }

  File get _oldJournal => File('${_folder.path}/$_journalName');

  /// Makes the new files the ones that count.
  Future<void> use() async => await _joining.rename(_joined.path);

  /// Gives up on what [prepare] has made, if anything.
  Future<void> drop() async {
    if (_joining.existsSync()) await _joining.delete(recursive: true);
  }

  /// Moves the new files into place, if there are any that count.
  Future<void> finish() async {
    if (!_joined.existsSync()) return;
    // This one belongs to the old journal. SQLite would take what it says and
    // write it into the new one.
    final rest = File('${_oldJournal.path}-journal');
    if (rest.existsSync()) await rest.delete();
    // It may have been stopped after the first of them.
    for (final file in _joined.listSync().whereType<File>()) {
      await file.rename('${_folder.path}/${file.uri.pathSegments.last}');
    }
    // This one has the key of the old journal.
    await JournalCopy(_folder).drop();
    await _joined.delete();
  }
}
