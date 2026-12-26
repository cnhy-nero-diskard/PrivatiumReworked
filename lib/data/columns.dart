import 'dart:convert';

import 'package:drift/drift.dart';

import 'day.dart';

/// What an entry is. A quick note is one because it says so, not because it has
/// no text, which is how the old app told them apart.
enum EntryKind {
  entry('entry'),
  quickNote('quick_note');

  const EntryKind(this.id);

  final String id;
}

/// How someone felt. Only the number is stored, so that names and icons can
/// change without touching the journal.
enum Mood {
  verySad(1),
  sad(2),
  neutral(3),
  happy(4),
  veryHappy(5);

  const Mood(this.number);

  final int number;
}

/// Where an entry was first written.
enum EntrySource {
  app('app'),
  diaro('diaro'),
  privatium('privatium');

  const EntrySource(this.id);

  final String id;
}

// How the columns of journal.drift are read and written. A value that none of
// this app's versions would write is an error, and is never shown as if it were
// fine. The errors leave the value out, as they may end up in a log.

class EntryKindColumn extends TypeConverter<EntryKind, String> {
  const EntryKindColumn();

  @override
  EntryKind fromSql(String fromDb) => EntryKind.values.firstWhere(
    (kind) => kind.id == fromDb,
    orElse: () => throw const FormatException('Not a kind of entry'),
  );

  @override
  String toSql(EntryKind value) => value.id;
}

class MoodColumn extends TypeConverter<Mood, int> {
  const MoodColumn();

  @override
  Mood fromSql(int fromDb) => Mood.values.firstWhere(
    (mood) => mood.number == fromDb,
    orElse: () => throw const FormatException('Not a mood'),
  );

  @override
  int toSql(Mood value) => value.number;
}

class EntrySourceColumn extends TypeConverter<EntrySource, String> {
  const EntrySourceColumn();

  @override
  EntrySource fromSql(String fromDb) => EntrySource.values.firstWhere(
    (source) => source.id == fromDb,
    orElse: () => throw const FormatException('Not a source of entries'),
  );

  @override
  String toSql(EntrySource value) => value.id;
}

class DayColumn extends TypeConverter<Day, String> {
  const DayColumn();

  @override
  Day fromSql(String fromDb) => Day.parse(fromDb);

  @override
  String toSql(Day value) => '$value';
}

class ClockTimeColumn extends TypeConverter<ClockTime, String> {
  const ClockTimeColumn();

  @override
  ClockTime fromSql(String fromDb) => ClockTime.parse(fromDb);

  @override
  String toSql(ClockTime value) => '$value';
}

/// A colour as `#rrggbb`, and as the same number in code.
class ColorColumn extends TypeConverter<int, String> {
  const ColorColumn();

  static final _written = RegExp(r'^#([0-9a-f]{6})$');

  @override
  int fromSql(String fromDb) {
    final match = _written.firstMatch(fromDb);
    if (match == null) throw const FormatException('Not a colour');
    return int.parse(match[1]!, radix: 16);
  }

  @override
  String toSql(int value) => '#${value.toRadixString(16).padLeft(6, '0')}';
}

/// A list of texts, as JSON.
class TextListColumn extends TypeConverter<List<String>, String> {
  const TextListColumn();

  @override
  List<String> fromSql(String fromDb) {
    if (_decoded(fromDb) case final List<Object?> list
        when list.every((item) => item is String)) {
      return List.unmodifiable(list.cast<String>());
    }
    throw const FormatException('Not a list of texts');
  }

  @override
  String toSql(List<String> value) => jsonEncode(value);

  Object? _decoded(String json) {
    try {
      return jsonDecode(json);
    } on FormatException {
      return null; // Its message quotes the text.
    }
  }
}

/// A moment, as milliseconds since 1970 in UTC.
class MomentColumn extends TypeConverter<DateTime, int> {
  const MomentColumn();

  @override
  DateTime fromSql(int fromDb) =>
      DateTime.fromMillisecondsSinceEpoch(fromDb, isUtc: true);

  @override
  int toSql(DateTime value) => value.millisecondsSinceEpoch;
}
