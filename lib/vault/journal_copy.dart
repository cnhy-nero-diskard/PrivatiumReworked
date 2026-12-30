import 'dart:io';

import '../data/day.dart';

/// Keeps the journal as it was before a new version of the app changes its
/// tables. If that version has a mistake in it, this can take the journal's
/// place.
///
/// It is a copy of the encrypted file, so it opens with the same key. It is next
/// to the journal, and is never sent anywhere. Its name says which tables it has
/// and on which day it was made, as in journal.v4.2026-12-29.db.
///
/// There is one at most, and not for long, as entries that someone deletes live
/// on in it.
final class JournalCopy {
  JournalCopy(this._folder, {this._now = DateTime.now});

  /// Long enough to notice a mistake and to get a version without it.
  static const _daysKept = 30;

  /// With the day that it was made, and those that [dropOld] has added.
  static final _name = RegExp(r'^journal\.v\d+((?:\.\d{4}-\d\d-\d\d)+)\.db$');

  /// Where the vault has its files.
  final Directory _folder;
  final DateTime Function() _now;

  /// What isn't complete yet. If the app is stopped, this stays behind, and the
  /// next one is written over it.
  File get _copying => File('${_folder.path}/copying');

  /// Copies [journal], which has version [tables] of its tables. Nobody may write
  /// in it meanwhile. Throws a [JournalNotCopied] if that doesn't work. If there
  /// was a copy before, this one takes its place.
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
    for (final (file, _) in _all()) {
      if (file.uri.pathSegments.last != name) await _drop(file);
    }
  }

  /// Deletes the copy if it is older than 30 days.
  ///
  /// If the day that it was made is still to come, the clock was ahead then or is
  /// behind now, and nobody can tell which. So its name gets the day of today as
  /// well, and the 30 days count from that one until the other one has come.
  Future<void> dropOld() async {
    final today = Day.of(_now());
    for (final (file, days) in _all()) {
      final past = days.where((day) => _count(day) <= _count(today));
      if (past.isEmpty) {
        await _add(today, file);
      } else if (_count(today) - _count(past.first) > _daysKept) {
        await _drop(file);
      }
    }
  }

  static Future<void> _add(Day day, File file) async {
    final path = file.path;
    try {
      await file.rename('${path.substring(0, path.length - 3)}.$day.db');
    } on FileSystemException {
      // The next unlock tries again.
    }
  }

  /// Deletes the copy, whatever its age. That is for when the journal gets
  /// another key, as nobody could open it any more.
  Future<void> drop() async {
    for (final (file, _) in _all()) {
      await _drop(file);
    }
  }

  /// The copies that are complete, and the days in the name of each.
  List<(File, List<Day>)> _all() {
    try {
      return [
        for (final file in _folder.listSync().whereType<File>())
          if (_daysIn(file.uri.pathSegments.last) case final days?)
            (file, days),
      ];
    } on FileSystemException {
      // They can go another time. Nothing has to wait for that.
      return const [];
    }
  }

  /// The days in the [name] of a copy. Null for any other file.
  static List<Day>? _daysIn(String name) {
    final match = _name.firstMatch(name);
    if (match == null) return null;
    try {
      return [...match[1]!.split('.').skip(1).map(Day.parse)];
    } on FormatException {
      return null;
    }
  }

  /// A number for each day, one higher than for the day before.
  static int _count(Day day) =>
      DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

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
