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
  final _moments = <(_Words, ClockTime?)>{};
  final _days = <_Words>{};

  /// Those that the old Privatium had from Diaro.
  final _fromOldApp = <_Words>{};

  void addRef(String ref) => _refs.add(ref);

  void addWords({
    required EntrySource source,
    required Day day,
    required ClockTime? time,
    required String title,
    required String text,
    required DateTime createdAt,
  }) {
    final words = (day, _visible(title), _visible(text));
    _moments.add((words, time));
    _days.add(words);
    if (source == EntrySource.privatium && isFromDiaro(day, createdAt)) {
      _fromOldApp.add(words);
    }
  }

  /// Whether [entry] isn't there yet. After this it is known by its ref, as a
  /// file can have the same row twice.
  bool isNew(ImportedEntry entry) => _refs.add(entry.ref) && !_isSaid(entry);

  /// Whether an entry says the same, on the same day and at the same time.
  bool _isSaid(ImportedEntry entry) {
    final title = _visible(entry.title);
    final text = _visible(entry.text);
    _Words on(Day day) => (day, title, text);

    // What the old Privatium had from Diaro is without its time, and on that day
    // or the one before.
    if (entry.wasFromDiaro) {
      return _days.contains(on(entry.day)) ||
          _days.contains(on(entry.day.next));
    }
    // Without any words, two entries of a day can still be about different
    // things, such as a mood and a place.
    if (title.isEmpty && text.isEmpty) return false;
    return _moments.contains((on(entry.day), entry.time)) ||
        _source == EntrySource.diaro &&
            (_fromOldApp.contains(on(entry.day)) ||
                _fromOldApp.contains(on(entry.day.previous)));
  }
}

typedef _Words = (Day day, String title, String text);

/// [text] without its spaces and line breaks. The same entry can have others
/// there, as the old Privatium took away those around a text.
String _visible(String text) =>
    String.fromCharCodes(text.trim().codeUnits.where((unit) => unit > 0x20));

/// Whether the old Privatium had an entry of [day] from a file of Diaro's. Those
/// are the ones it said were written down as the day began, in UTC.
bool isFromDiaro(Day day, DateTime? createdAt) =>
    createdAt == DateTime.utc(day.year, day.month, day.day);
