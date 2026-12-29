import 'package:xml/xml.dart' show XmlException;
import 'package:xml/xml_events.dart';

import '../data/columns.dart';
import '../data/day.dart';
import '../data/imported.dart';
import 'texts.dart';

/// Reads the DiaroBackup.xml of a backup that Diaro has made.
///
/// Throws an [ImportException] if it is some other file, or from a version of
/// Diaro that writes it in another way.
ImportedJournal readDiaroBackup(String xml) {
  final (:version, :tables) = _read(xml);
  final rows = tables['diaro_entries'];
  if (rows == null) throw _otherFile;
  if (version != '2') {
    throw ImportException(
      "Privatium can read version 2 of Diaro's backups, and this is version "
      "${int.tryParse(version ?? '') ?? 'unknown'}.",
    );
  }

  Map<String, _Row> byId(String table) => {
    for (final row in tables[table] ?? const <_Row>[]) row.value('uid'): row,
  };
  final folders = byId('diaro_folders');
  final tags = byId('diaro_tags');
  final moods = byId('diaro_moods');
  final locations = byId('diaro_locations');
  final files = <String, List<String>>{};
  for (final row in tables['diaro_attachments'] ?? const <_Row>[]) {
    (files[row.value('entry_uid')] ??= []).add(row.value('filename'));
  }

  final entries = <ImportedEntry>[];
  final leftOut = <LeftOutRow>[];
  for (final (at, row) in rows.indexed) {
    final place = 'Entry ${at + 1} in the file';
    void leaveOut(String reason) => leftOut.add(LeftOutRow(place, reason));

    final id = row.value('uid');
    if (id.isEmpty) {
      leaveOut('It has no id.');
      continue;
    }
    if (row.value('archived') == '1') {
      leaveOut('It was archived or deleted in Diaro.');
      continue;
    }
    final zone = row.value('tz_offset');
    final moment = _momentIn(row.value('date'), zone);
    if (moment == null) {
      leaveOut("Its date can't be read.");
      continue;
    }

    final folder = folders[row.value('folder_uid')]?.name ?? '';
    final mood = moods[row.value('mood')];
    final location = locations[row.value('location_uid')];
    entries.add(
      ImportedEntry(
        ref: id,
        place: place,
        day: Day.of(moment),
        time: ClockTime.of(moment),
        title: oneLine(row['title'] ?? ''),
        text: cleanText(row['text'] ?? ''),
        mood: _moodNumbered(
          // From before Diaro had a table for them, the best one is number 1.
          moods.isEmpty
              ? 6 - (int.tryParse(row.value('mood')) ?? 0)
              : int.tryParse(mood?.value('weight') ?? ''),
        ),
        folder: folder.isEmpty ? null : folder,
        tags: [
          for (final id in row.value('tags').split(','))
            if (tags[id]?.name case final name? when name.isNotEmpty) name,
        ],
        extras: {
          if (mood != null && mood.name.isNotEmpty) 'mood': mood.name,
          'location': ?location?.having({
            'title': 'title',
            'address': 'address',
            'lat': 'lat',
            'lng': 'lng',
          }),
          'weather': ?_weatherOf(row),
          if (zone.isNotEmpty) 'time_zone': zone,
          'files': ?files[id],
        },
      ),
    );
  }
  return ImportedJournal(
    source: EntrySource.diaro,
    entries: entries,
    folderColors: {
      for (final folder in folders.values)
        folder.name: ?colorIn(folder.value('color')),
    },
    leftOut: leftOut,
    fileCount: files.values.fold(0, (count, names) => count + names.length),
  );
}

const _otherFile = ImportException("This isn't a backup from Diaro.");

/// The text in each column, by its name.
extension type _Row(Map<String, String> _columns) {
  /// Nothing if there is no such column.
  String? operator [](String column) => _columns[column];

  /// For what isn't written by hand. Diaro can say "null" for nothing there.
  String value(String column) => switch (_columns[column]?.trim()) {
    null || 'null' => '',
    final value => value,
  };

  /// Of a folder, a tag, a mood or a place.
  String get name => oneLine(_columns['title'] ?? '');

  /// What the [columns] say, each by a name for it here. Null if that is
  /// nothing.
  Map<String, String>? having(Map<String, String> columns) {
    final found = {
      for (final MapEntry(key: name, value: column) in columns.entries)
        if (value(column) case final value when value.isNotEmpty) name: value,
    };
    return found.isEmpty ? null : found;
  }
}

/// A backup is a `data` with a `table` for each kind of thing, in which every
/// `r` is a row and what is in there is a column.
({String? version, Map<String, List<_Row>> tables}) _read(String xml) {
  String? version;
  final tables = <String, List<_Row>>{};
  var table = <_Row>[];
  var row = <String, String>{};
  var column = '';
  final text = StringBuffer();
  var depth = 0;
  try {
    for (final event in parseEvents(xml, validateNesting: true)) {
      switch (event) {
        case XmlStartElementEvent(:final name, :final isSelfClosing):
          switch (depth) {
            case 0 when name != 'data':
              throw _otherFile;
            case 0:
              version = event.getAttribute('version');
            case 1:
              table = tables[event.getAttribute('name') ?? ''] ??= [];
            case 2:
              table.add(_Row(row = {}));
            case 3:
              row[column = name] = '';
              text.clear();
          }
          if (!isSelfClosing) depth++;
        case XmlEndElementEvent():
          depth--;
          if (depth == 3) row[column] = '$text';
        case XmlTextEvent(:final value) || XmlCDATAEvent(:final value):
          if (depth == 4) text.write(value);
        default:
      }
    }
  } on XmlException {
    // Without its message, which can quote the file.
    throw const ImportException(
      'This file is damaged, or a part of it is missing.',
    );
  }
  return (version: version, tables: tables);
}

/// What the clock showed at [date], which is in milliseconds since 1970, where
/// the zone was [zone]. Null if it isn't a date, or not one with a normal year.
DateTime? _momentIn(String date, String zone) {
  final milliseconds = int.tryParse(date);
  if (milliseconds == null ||
      milliseconds < DateTime.utc(1, 2).millisecondsSinceEpoch ||
      milliseconds > DateTime.utc(9999, 12).millisecondsSinceEpoch) {
    return null;
  }
  final match = RegExp(r'^([+-])([01]\d):?([0-5]\d)$').firstMatch(zone);
  // Without a zone it can only be the one here, which is what Diaro goes by.
  if (match == null) return DateTime.fromMillisecondsSinceEpoch(milliseconds);
  final offset = Duration(
    hours: int.parse(match[2]!),
    minutes: int.parse(match[3]!),
  );
  final utc = DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
  return match[1] == '-' ? utc.subtract(offset) : utc.add(offset);
}

Mood? _moodNumbered(int? number) =>
    Mood.values.where((mood) => mood.number == number).firstOrNull;

/// Diaro writes 0 degrees and nothing else when it doesn't know the weather.
Map<String, String>? _weatherOf(_Row row) => switch (row.having({
  'temperature': 'weather_temperature',
  'icon': 'weather_icon',
  'description': 'weather_description',
})) {
  Map(length: 1, values: Iterable(first: final only))
      when double.tryParse(only) == 0 =>
    null,
  final weather => weather,
};
