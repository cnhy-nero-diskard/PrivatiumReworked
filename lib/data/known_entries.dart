import 'columns.dart';
import 'day.dart';
import 'imported.dart';

/// What the journal has already, to find out what an import would add to it.
///
/// An entry that was imported before is known by its [ImportedEntry.ref], also
/// when it has been changed or deleted since. One that came some other way, such
/// as from the other kind of file that Diaro makes, is known by its words.
final class KnownEntries {
  KnownEntries(this._source);

  /// Where the import is from, which is what the refs are from too.
  final EntrySource _source;

  final _refs = <String>{};
  final _said = <_Said>{};

  /// Those that an entry of the import can be the same as although its time or
  /// its day is another one, by their day and title.
  final _others = <(Day, String), List<_Other>>{};

  void addRef(String ref) => _refs.add(ref);

  void addWords({
    required EntrySource source,
    required Day day,
    required ClockTime? time,
    required String title,
    required String text,
    required DateTime createdAt,
  }) {
    final said = _saidOn(day, time, title, text);
    // Without any words, two entries of a day can be about different things, such
    // as a mood and a place. Two from the same minute in Diaro are the same.
    if (said.title.isNotEmpty ||
        said.text.isNotEmpty ||
        source == EntrySource.diaro && time != null) {
      _said.add(said);
    }
    final wasFromDiaro =
        source == EntrySource.privatium && isFromDiaro(day, createdAt);
    if (wasFromDiaro || _source == EntrySource.privatium) {
      (_others[(day, said.title)] ??= []).add(
        _Other(
          said.text,
          isFromDiaro: wasFromDiaro || source == EntrySource.diaro,
        ),
      );
    }
  }

  /// Which of [entries] aren't there yet, and which only are as another entry
  /// that says the same. Those that were imported before are in neither.
  ({List<ImportedEntry> missing, List<ImportedEntry> same}) compare(
    List<ImportedEntry> entries,
  ) {
    final said = {
      for (final entry in entries)
        // A file can have the same row twice.
        if (_refs.add(entry.ref))
          entry: _saidOn(entry.day, entry.time, entry.title, entry.text),
    };
    final same = said.values.where(_said.contains).toSet();
    // What the old Privatium had from Diaro is without its time, and on its day
    // or the one before. Each of the others is the same as one entry at most, or
    // a note like "Gym" would hide the one of the next day.
    final loose = [
      for (final MapEntry(key: entry, value: said) in said.entries)
        if (_source == EntrySource.diaro || entry.wasFromDiaro) said,
    ];
    for (final find in [_findOnItsDay, _find, _hasTitle]) {
      for (final said in loose) {
        if (!same.contains(said) && find(said)) same.add(said);
      }
    }
    return (
      missing: [
        for (final entry in said.keys)
          if (!same.contains(said[entry])) entry,
      ],
      same: [
        for (final entry in said.keys)
          if (same.contains(said[entry])) entry,
      ],
    );
  }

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

typedef _Said = ({Day day, ClockTime? time, String title, String text});

/// Spaces and line breaks are left out. The same entry can have others, as the
/// old Privatium took away those around a text.
_Said _saidOn(Day day, ClockTime? time, String title, String text) {
  String visible(String text) =>
      String.fromCharCodes(text.trim().codeUnits.where((unit) => unit > 0x20));
  return (day: day, time: time, title: visible(title), text: visible(text));
}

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
