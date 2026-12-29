import 'dart:io';
import 'dart:typed_data';

import '../data/ids.dart';

/// A page on which something is being written.
///
/// When the journal locks by itself, nobody is there to be told that it couldn't
/// be saved. So the vault asks each page for what is left, and keeps that.
abstract interface class DraftPage {
  /// What isn't in the journal yet, as JSON. Null if all of it is.
  Map<String, Object?>? get draft;

  /// Done when the page has tried to save that, which it does as soon as the
  /// vault locks. Says whether it has worked.
  Future<bool> get lastSave;
}

/// How it went with what was kept when the journal locked.
typedef RecoveredDrafts = ({
  /// How many are in the journal now.
  int saved,

  /// How many can't be read any more.
  int lost,

  /// Why the others still can't be saved. Null if there are none.
  Object? failure,

  /// Whether some of those couldn't even be written in a file, so that they are
  /// gone once the app is.
  bool isOnlyInMemory,
});

/// What wasn't saved yet when the journal locked. It is sealed with the journal's
/// key, so nobody can read it until the journal is open again.
///
/// The files are next to the journal, and are never uploaded. When the storage is
/// full there may be no room for them either, and then they are only in memory.
final class DraftFiles {
  DraftFiles(this._folder);

  final Directory _folder;
  final _inMemory = <String, Uint8List>{};

  static final _name = RegExp(r'^draft\.[0-9a-f-]{36}\.enc$');

  /// A name for the next one. Those of a later lock sort after it.
  static String newName() => 'draft.${newRecordId()}.enc';

  bool get hasOnlyInMemory => _inMemory.isNotEmpty;

  File _file(String name) => File('${_folder.path}/$name');

  Future<void> keep(String name, Uint8List sealed) async {
    _inMemory[name] = sealed;
    // Under another name first, so that there never is half of one.
    final next = _file('$name.new');
    try {
      await next.writeAsBytes(sealed, flush: true);
      await next.rename(_file(name).path);
      _inMemory.remove(name);
    } on FileSystemException {
      try {
        if (next.existsSync()) await next.delete();
      } on FileSystemException {
        // Nothing reads it.
      }
    }
  }

  /// All there are, the oldest first.
  Future<List<(String, Uint8List)>> all() async {
    final files = {..._inMemory};
    for (final file in _folder.listSync().whereType<File>()) {
      final name = file.uri.pathSegments.last;
      if (_name.hasMatch(name)) files[name] = await file.readAsBytes();
    }
    final names = [...files.keys]..sort();
    return [for (final name in names) (name, files[name]!)];
  }

  Future<void> drop(String name) async {
    _inMemory.remove(name);
    final file = _file(name);
    if (file.existsSync()) await file.delete();
  }
}
