import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

import '../data/columns.dart';
import '../data/day.dart';
import '../data/imported.dart';
import '../data/records.dart' show keyOfName;
import 'csv.dart';
import 'mood_words.dart';
import 'texts.dart';

/// Reads a CSV file of Diaro's.
///
/// Its first row says what the columns are: Date and Text (or Content), and
/// maybe Title, Folder, Tag, Mood, Location and Weather. What another column has
/// is kept in the extras of its entry.
///
/// Throws an [ImportException] if it is some other file.
ImportedJournal readDiaroCsv(String text) {
  final rows = parseCsv(text);
  final top = rows.indexWhere(_hasWords);
  final names = [
    for (final name in top < 0 ? const <String>[] : rows[top])
      _otherNames[name.trim().toLowerCase()] ?? name.trim().toLowerCase(),
  ];
  if (!names.contains('date') || !names.contains('text')) {
    throw const ImportException(
      "This isn't a CSV file from Diaro. Its first row needs a Date column, and "
      'one called Text or Content.',
    );
  }

  final entries = <ImportedEntry>[];
  final leftOut = <LeftOutRow>[];
  for (final (at, cells) in rows.indexed.skip(top + 1)) {
    if (!_hasWords(cells)) continue;
    // Counted like a spreadsheet does.
    void leaveOut(String reason) =>
        leftOut.add(LeftOutRow('Row ${at + 1}', reason));

    if (_hasWords(cells.skip(names.length))) {
      leaveOut('It has more cells than the first row has names.');
      continue;
    }
    String cell(String name) => switch (names.indexOf(name)) {
      final column when column >= 0 && column < cells.length => cells[column],
      _ => '',
    };
    final date = cell('date');
    final moment = momentIn(date);
    if (moment == null) {
      leaveOut(
        date.trim().isEmpty ? 'It has no date.' : "Its date can't be read.",
      );
      continue;
    }

    final (day, time) = moment;
    final title = oneLine(cell('title'));
    final text = cleanText(cell('text'));
    final folder = oneLine(cell('folder'));
    final mood = oneLine(cell('mood'));
    final location = oneLine(cell('location'));
    final weather = oneLine(cell('weather'));
    final others = {
      for (final (column, name) in names.indexed)
        if (!_known.contains(name) && column < cells.length)
          if (cleanText(cells[column]) case final words when words.isNotEmpty)
            name: words,
    };
    final tags = [
      for (final tag in cell('tag').split(','))
        if (oneLine(tag) case final name when name.isNotEmpty) name,
    ];
    entries.add(
      ImportedEntry(
        ref: _refOf(day, time, title, text, cells),
        fullRef: _hashOf([
          '$day',
          time?.toString(),
          title,
          text,
          // As names count in the journal, and in no order.
          keyOfName(folder),
          {for (final tag in tags) keyOfName(tag)}.toList()..sort(),
          mood.toLowerCase(),
          location,
          weather,
          for (final name in others.keys.toList()..sort()) [name, others[name]],
        ]),
        place: 'Row ${at + 1}',
        day: day,
        time: time,
        title: title,
        text: text,
        mood: moodCalled(mood),
        folder: folder.isEmpty ? null : folder,
        tags: tags,
        extras: {
          if (mood.isNotEmpty) 'mood': mood,
          if (location.isNotEmpty) 'location': {'title': location},
          if (weather.isNotEmpty) 'weather': {'description': weather},
          if (others.isNotEmpty) 'other': others,
        },
      ),
    );
  }
  return ImportedJournal(
    source: EntrySource.diaro,
    entries: entries,
    leftOut: leftOut,
  );
}

const _otherNames = {'content': 'text', 'tags': 'tag'};
const _known = {
  'date',
  'title',
  'text',
  'folder',
  'tag',
  'mood',
  'location',
  'weather',
};

bool _hasWords(Iterable<String> cells) =>
    cells.any((cell) => cell.trim().isNotEmpty);

/// A row has no id, so it is known by what it says. It is another entry once
/// that has been changed in Diaro, but not if it was only put in another folder.
/// If more rows of a file say the same, [ImportedEntry.fullRef] tells them apart.
///
/// Without a title and a text, that is what is in all of its [cells]. Two such
/// rows of a day can be about different things, such as a mood and a place.
String _refOf(
  Day day,
  ClockTime? time,
  String title,
  String text,
  List<String> cells,
) => _hashOf([
  '$day',
  time?.toString(),
  title,
  text,
  if (title.isEmpty && text.isEmpty) ...cells.map(oneLine),
]);

String _hashOf(List<Object?> parts) =>
    'csv:${sha256.convert(utf8.encode(jsonEncode(parts)))}';

/// The day and maybe the time in [text], written like "8 JUNE 2025, 09:00 PM" or
/// "2025-06-08 21:00". Null if it says anything else.
///
/// They are kept as they are written. Turning them into a moment, and that into
/// UTC, is how the old Privatium came to the day before.
(Day, ClockTime?)? momentIn(String text) {
  final words = text.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  try {
    if (_inWords.firstMatch(words) case final match?) {
      final month = _months.indexWhere((name) => name.startsWith(match[2]!));
      if (month < 0) return null;
      final day = Day(int.parse(match[3]!), month + 1, int.parse(match[1]!));
      return (
        Day.parse('$day'),
        match[4] == null
            ? null
            : _clockTime(int.parse(match[4]!), match[5]!, match[6]),
      );
    }
    if (_inNumbers.firstMatch(words) case final match?) {
      final time = match[2];
      return (
        Day.parse(match[1]!),
        time == null ? null : ClockTime.parse(time),
      );
    }
  } on FormatException {
    // No such day or time.
  }
  return null;
}

final _inWords = RegExp(
  r'^(\d{1,2}) ([a-z]{3,})\.? (\d{4})'
  r'(?:,? (\d{1,2}):(\d\d)(?::\d\d)?(?: ?([ap])\.?m\.?)?)?$',
);
final _inNumbers = RegExp(
  r'^(\d{4}-\d\d-\d\d)'
  r'(?:[t ](\d\d:\d\d)(?::\d\d(?:\.\d+)?)?(?:z|[+-]\d\d:?\d\d)?)?$',
);
const _months = [
  'january',
  'february',
  'march',
  'april',
  'may',
  'june',
  'july',
  'august',
  'september',
  'october',
  'november',
  'december',
];

/// Throws a [FormatException] if there is no such time.
ClockTime _clockTime(int hour, String minute, String? half) {
  if (half != null) {
    if (hour < 1 || hour > 12) throw const FormatException('Not a time');
    hour = hour % 12 + (half == 'p' ? 12 : 0);
  }
  return ClockTime.parse('${'$hour'.padLeft(2, '0')}:$minute');
}
