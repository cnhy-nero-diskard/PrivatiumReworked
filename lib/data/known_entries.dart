import 'dart:convert';

import 'columns.dart';
import 'day.dart';
import 'imported.dart';
import 'records.dart';

/// What the journal has already, to find out what an import would add to it.
///
/// An entry that was imported before is known by its [ImportedEntry.ref], also
/// when it has been changed or deleted since. One that came some other way, such
/// as from the other kind of file that Diaro makes, is known by its words.
final class KnownEntries {
  KnownEntries(this._source);

  /// Where the import is from, which is what the refs are from too.
  final EntrySource _source;

  /// Those from the same place, by their ref.
  final _byRef = <String, KnownEntry>{};

  /// Those that are still there, by what they say.
  final _said = <_Said, List<KnownEntry>>{};

  /// Those that an entry of the import can be the same as although its time or
  /// its day is another one, by their day and title.
  final _others = <(Day, String), List<_Other>>{};

  void add(KnownEntry known) {
    if (known.source == _source) {
      if (known.ref case final ref?) _byRef[ref] = known;
    }
    if (known.isDeleted) return;
    final KnownEntry(:source, :day, :time) = known;
    final said = _saidOn(day, time, known.title, known.text);
    // Without any words, two entries of a day can be about different things, such
    // as a mood and a place. Two from the same minute in Diaro are the same.
    if (said.title.isNotEmpty ||
        said.text.isNotEmpty ||
        source == EntrySource.diaro && time != null) {
      (_said[said] ??= []).add(known);
    }
    final wasFromDiaro =
        source == EntrySource.privatium && isFromDiaro(day, known.createdAt);
    if (wasFromDiaro || _source == EntrySource.privatium) {
      (_others[(day, said.title)] ??= []).add(
        _Other(
          said.text,
          isFromDiaro: wasFromDiaro || source == EntrySource.diaro,
        ),
      );
    }
  }

  final _missing = <ImportedEntry>{};
  final _same = <ImportedEntry>{};
  final _unsure = <ImportedEntry, String>{};

  /// What adding [entries] would do. This can only be asked once.
  ImportPlan compare(List<ImportedEntry> entries) {
    final rows = <String, List<ImportedEntry>>{};
    final refs = <String>{};
    for (final entry in entries) {
      // A file can have the same row twice.
      if (refs.add(entry.fullRef ?? entry.ref)) {
        (rows[entry.ref] ??= []).add(entry);
      }
    }
    final several = <ImportedEntry>{};
    for (final rows in rows.values) {
      if (rows.length == 1) {
        _compareOne(rows.single);
      } else {
        several.addAll(rows);
        _compareRows(rows);
      }
    }
    _compareLoosely(several);
    return ImportPlan(
      missing: [
        ...{...entries}.where(_missing.contains),
      ],
      same: [
        ...{...entries}.where(_same.contains),
      ],
      unsure: [
        for (final entry in {...entries})
          if (_unsure[entry] case final reason?) (entry: entry, reason: reason),
      ],
      byFullRef: several,
    );
  }

  void _compareOne(ImportedEntry entry) {
    final found = [?_byRef[entry.ref], ?_byRef[entry.fullRef]];
    if (found.any((known) => !known.wasSkipped)) return;
    final isSaid = _said.containsKey(_saidBy(entry));
    if (found.isEmpty) {
      (isSaid ? _same : _missing).add(entry);
    } else if (!isSaid && !_isSaidLoosely(entry)) {
      _unsure[entry] = _wasSkipped;
    }
  }

  /// For [rows] that have the same words, day and time, and differ in the rest.
  /// Until version 1.0.0 only the first of them was imported, under the ref that
  /// all of them have.
  void _compareRows(List<ImportedEntry> rows) {
    final fullRefs = {for (final row in rows) row.fullRef!};
    final left = <ImportedEntry>[];
    for (final row in rows) {
      final known = _byRef[row.fullRef];
      if (known == null) {
        left.add(row);
      } else if (known.wasSkipped &&
          !_said.containsKey(_saidBy(row)) &&
          !_isSaidLoosely(row)) {
        _unsure[row] = _wasSkipped;
      }
    }
    // Each of these can be one of the rows, but only one.
    final first = _byRef[rows.first.ref];
    final others = {
      if (first != null && !first.wasSkipped) first,
      for (final known in _said[_saidBy(rows.first)] ?? const <KnownEntry>[])
        if (known.source != _source || !fullRefs.contains(known.ref)) known,
    };
    for (final known in [...others]) {
      final row = left
          .where((row) => _detailsOf(row) == known.details)
          .firstOrNull;
      if (row == null) continue;
      left.remove(row);
      others.remove(known);
      if (known != first) _same.add(row);
    }
    if (left.isEmpty) return;
    if (others.length >= left.length) {
      _same.addAll(left);
    } else if (others.isNotEmpty) {
      final places = [for (final row in rows) row.place].join(', ');
      for (final row in left) {
        _unsure[row] =
            'These have the same words, but not the same folder, tags or other '
            'details: $places. Some of them are in your journal already.';
      }
    } else if (first != null && first.wasSkipped) {
      for (final row in left) {
        _unsure[row] = _wasSkipped;
      }
    } else {
      _missing.addAll(left);
    }
  }

  /// Looks for those that are [_missing] so far among [_others].
  ///
  /// What the old Privatium had from Diaro is without its time, and on its day or
  /// the one before. Each of the others is the same as one entry at most, or a
  /// note like "Gym" would hide the one of the next day.
  void _compareLoosely(Set<ImportedEntry> several) {
    final finds = [_findOnItsDay, _find, _hasTitle];
    final loose = [
      for (final entry in _missing)
        if (_isLoose(entry) && !several.contains(entry)) entry,
    ];
    final same = <_Said>{};
    for (final find in finds) {
      for (final entry in loose) {
        final said = _saidBy(entry);
        if (!same.contains(said) && find(said)) same.add(said);
      }
    }
    for (final entry in loose) {
      if (same.contains(_saidBy(entry))) _move(entry);
    }
    // Two that say the same can't be told apart by that. So these are only the
    // same if there is one for each of them.
    final rows = <String, List<ImportedEntry>>{};
    for (final entry in several) {
      if (_missing.contains(entry) && _isLoose(entry)) {
        (rows[entry.ref] ??= []).add(entry);
      }
    }
    for (final rows in rows.values) {
      var found = 0;
      for (final row in rows) {
        if (finds.any((find) => find(_saidBy(row)))) found++;
      }
      if (found == 0) continue;
      final places = [for (final row in rows) row.place].join(', ');
      for (final row in rows) {
        found == rows.length
            ? _move(row)
            : _unsure[row] =
                  'These have the same words, and not all of them are in your '
                  'journal: $places.';
      }
      _missing.removeAll(rows);
    }
  }

  void _move(ImportedEntry entry) {
    _missing.remove(entry);
    _same.add(entry);
  }

  bool _isLoose(ImportedEntry entry) =>
      _source == EntrySource.diaro || entry.wasFromDiaro;

  /// Whether one of [_others] still says what [entry] does. That one can be the
  /// same as others of the import too.
  bool _isSaidLoosely(ImportedEntry entry) {
    if (!_isLoose(entry)) return false;
    final said = _saidBy(entry);
    return _hasTitle(said) ||
        [
          said.day,
          _otherDay(said.day),
        ].any((day) => _othersOn(day, said).isNotEmpty);
  }

  static const _wasSkipped =
      'It was skipped before, as another entry said the same. Now there is none '
      'that does.';

  bool _findOnItsDay(_Said said) {
    for (final other in _othersOn(said.day, said)) {
      if (other.isTaken) continue;
      other.takenBy = said;
      return true;
    }
    return false;
  }

  /// Finds one on either day, if need be by finding another one for what has it
  /// already. Most of what the old Privatium has is a day early, so a note like
  /// "Gym" that is there day after day has to move on by one each time.
  bool _find(_Said said, [Set<_Other>? seen]) {
    seen ??= {};
    for (final day in [said.day, _otherDay(said.day)]) {
      for (final other in _othersOn(day, said)) {
        if (!seen.add(other)) continue;
        if (other.takenBy case final last? when !_find(last, seen)) continue;
        other.takenBy = said;
        return true;
      }
    }
    return false;
  }

  /// The first version of the old Privatium lost the texts of what it had from
  /// Diaro, and the next one could add the same entries again. So one without a
  /// text is known by its title, whatever else is the same as that entry.
  bool _hasTitle(_Said said) =>
      _source == EntrySource.privatium &&
      said.text.isEmpty &&
      [said.day, _otherDay(said.day)].any(
        (day) => (_others[(day, said.title)] ?? const <_Other>[]).any(
          (other) => other.isFromDiaro,
        ),
      );

  /// Without a text, only what is from Diaro as well can be the same.
  Iterable<_Other> _othersOn(Day day, _Said said) =>
      (_others[(day, said.title)] ?? const <_Other>[]).where(
        (other) =>
            other.text == said.text &&
            (other.isFromDiaro || said.text.isNotEmpty),
      );

  Day _otherDay(Day day) =>
      _source == EntrySource.privatium ? day.next : day.previous;
}

/// An entry that is in the journal, or was.
final class KnownEntry {
  KnownEntry({
    required this.source,
    required this.ref,
    required this.day,
    required this.time,
    required this.title,
    required this.text,
    required this.createdAt,
    this.isDeleted = false,
    this.wasSkipped = false,
    required this._details,
  });

  final EntrySource source;

  /// See [ImportedEntry.ref].
  final String? ref;
  final Day day;
  final ClockTime? time;
  final String title;
  final String text;
  final DateTime createdAt;
  final bool isDeleted;

  /// Whether it never was there, as another entry said the same.
  final bool wasSkipped;

  /// Only few of them are asked for it.
  final ({String? folder, Iterable<String> tags, String extras}) Function()
  _details;

  late final String details = isDeleted ? '' : _detailsText(_details());
}

/// What else there is to know about an entry, in a way that can be compared.
String _detailsText(
  ({String? folder, Iterable<String> tags, String extras}) details,
) => jsonEncode([
  keyOfName(details.folder ?? ''),
  {for (final tag in details.tags) keyOfName(tag)}.toList()..sort(),
  details.extras,
]);

String _detailsOf(ImportedEntry entry) => _detailsText((
  folder: entry.folder,
  tags: entry.tags,
  extras: jsonEncode(entry.extras),
));

typedef _Said = ({Day day, ClockTime? time, String title, String text});

_Said _saidBy(ImportedEntry entry) =>
    _saidOn(entry.day, entry.time, entry.title, entry.text);

/// However many spaces and line breaks there are between two words, they count as
/// one. The same entry can have others, as the old Privatium took away those
/// around a text. With none at all, "now here" would be the same as "nowhere".
_Said _saidOn(Day day, ClockTime? time, String title, String text) {
  String words(String text) => text.trim().replaceAll(_spaces, ' ');
  return (day: day, time: time, title: words(title), text: words(text));
}

final _spaces = RegExp(r'\s+');

/// See [KnownEntries._others].
final class _Other {
  _Other(this.text, {required this.isFromDiaro});

  final String text;

  /// Also if that was by way of the old Privatium.
  final bool isFromDiaro;

  /// The entry of the import that is the same.
  _Said? takenBy;

  bool get isTaken => takenBy != null;
}

/// Whether the old Privatium seems to have had an entry of [day] from a file of
/// Diaro's. It said that those were written down as the day began, in UTC. In
/// its first version it was when it got them, which is days later.
///
/// What someone wrote there about an earlier day looks the same.
bool isFromDiaro(Day day, DateTime? createdAt) {
  if (createdAt == null) return false;
  final later = createdAt.difference(
    DateTime.utc(day.year, day.month, day.day),
  );
  // An entry can be begun on one day and be saved on the next.
  return later == Duration.zero || later >= const Duration(days: 2);
}
