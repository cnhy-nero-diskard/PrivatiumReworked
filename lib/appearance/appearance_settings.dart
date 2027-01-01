import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'appearance.dart';

/// The [Appearance] that was chosen on this device.
///
/// It is in a file of its own next to the vault, and not in the journal: the page
/// that unlocks it has to look right too, and nobody can read the journal by
/// then. So the file only has these three choices, and nothing about anyone or
/// what they write.
class AppearanceSettings extends ChangeNotifier {
  AppearanceSettings._(this._file, this._saved) : _value = _saved;

  /// Reads what was chosen before from [file]. What can't be read is as if it had
  /// never been chosen, so that the app always starts.
  static Future<AppearanceSettings> load(File file) async {
    Object? json;
    try {
      json = jsonDecode(await file.readAsString());
    } on FileSystemException {
      // Nothing was chosen yet, or it can't be read.
    } on FormatException {
      // It isn't what this has written.
    }
    return AppearanceSettings._(file, Appearance.fromJson(json));
  }

  final File _file;

  /// What the file says.
  Appearance _saved;

  /// What is on screen: the last choice, also while it is being written.
  Appearance get value => _value;
  Appearance _value;

  /// Done when every choice so far is written, or has failed.
  Future<void> _written = Future.value();
  int _choices = 0;

  /// Shows [next] at once, and writes it down. If that fails, this goes back to
  /// what was saved last, and throws a [FileSystemException].
  Future<void> change(Appearance next) {
    final choice = ++_choices;
    _value = next;
    notifyListeners();
    final writing = _written.then((_) => _write(next, choice));
    _written = writing.then((_) {}, onError: (_) {});
    return writing;
  }

  Future<void> _write(Appearance next, int choice) async {
    try {
      // Under another name first, so that there never is half of one.
      final file = File('${_file.path}.new');
      await file.writeAsString(jsonEncode(next), flush: true);
      await file.rename(_file.path);
      _saved = next;
    } on FileSystemException {
      // A later choice is still to be written, and has this one in it.
      if (choice == _choices) {
        _value = _saved;
        notifyListeners();
      }
      rethrow;
    }
  }
}
