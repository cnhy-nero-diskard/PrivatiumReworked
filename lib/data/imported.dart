import 'columns.dart';
import 'day.dart';

/// What an import has read from another app. None of it is in the journal yet.
final class ImportedJournal {
  const ImportedJournal({
    required this.source,
    required this.entries,
    this.folderColors = const {},
    this.leftOut = const [],
    this.fileCount = 0,
  });

  final EntrySource source;
  final List<ImportedEntry> entries;

  /// The colors that folders have there, by name.
  final Map<String, int> folderColors;

  /// What is not in [entries], mostly because it couldn't be read.
  final List<LeftOutRow> leftOut;

  /// How many photos and other files there are. They stay behind.
  final int fileCount;
}

/// An entry as an import has read it. Its folder and tags are still names.
final class ImportedEntry {
  const ImportedEntry({
    required this.ref,
    this.fullRef,
    this.place = '',
    this.kind = EntryKind.entry,
    required this.day,
    this.time,
    this.title = '',
    this.text = '',
    this.mood,
    this.folder,
    this.tags = const [],
    this.createdAt,
    this.extras = const {},
    this.wasFromDiaro = false,
  });

  /// What it is called where it comes from, which is always the same.
  final String ref;

  /// Another name for it, if there can be others with the same [ref] that aren't
  /// the same: a row of a CSV file has no name but what it says. This one goes by
  /// all of that.
  final String? fullRef;

  /// Where to look for it, such as "Row 12".
  final String place;
  final EntryKind kind;
  final Day day;
  final ClockTime? time;

  /// One line.
  final String title;
  final String text;
  final Mood? mood;
  final String? folder;
  final List<String> tags;

  /// When it was written down, if that is known.
  final DateTime? createdAt;

  /// What this app has no place for, by a name of its own.
  final Map<String, Object?> extras;

  /// Whether the old Privatium seems to have had it from a file of Diaro's. That
  /// took its time away, and could move it to the day before.
  final bool wasFromDiaro;
}

/// What an import would do to a journal, as that is now.
final class ImportPlan {
  const ImportPlan({
    required this.missing,
    this.same = const [],
    this.unsure = const [],
    this._byFullRef = const {},
  });

  /// Those that aren't there yet.
  final List<ImportedEntry> missing;

  /// Those that are only there as another entry that says the same.
  final List<ImportedEntry> same;

  /// Those that may be there already. Whoever imports them can tell.
  final List<UnsureEntry> unsure;

  /// Those that share their [ImportedEntry.ref] with others.
  final Set<ImportedEntry> _byFullRef;

  /// What [entry] goes by in the journal.
  String refOf(ImportedEntry entry) =>
      _byFullRef.contains(entry) ? entry.fullRef! : entry.ref;

  /// Whether someone who was shown the [other] one has agreed to this one too.
  bool asksLike(ImportPlan other) {
    bool areSame(List<ImportedEntry> these, List<ImportedEntry> those) =>
        these.length == those.length && {...these}.containsAll(those);
    return areSame(missing, other.missing) &&
        areSame(
          [for (final each in unsure) each.entry],
          [for (final each in other.unsure) each.entry],
        );
  }
}

/// See [ImportPlan.unsure].
typedef UnsureEntry = ({ImportedEntry entry, String reason});

/// What an import has done.
typedef ImportResult = ({
  /// As the journal was right before it.
  ImportPlan plan,

  /// What is in the journal now. Null if nothing was done, as the [plan] isn't
  /// the one any more that someone has agreed to.
  List<ImportedEntry>? added,
});

/// Something that an import doesn't add.
final class LeftOutRow {
  const LeftOutRow(this.place, this.reason);

  /// Where to look for it, such as "Row 12".
  final String place;

  /// Why it is left out. This never says what is in it.
  final String reason;
}

/// Why nothing could be imported at all.
final class ImportException implements Exception {
  const ImportException(this.message);

  /// For whoever is importing. Like [LeftOutRow.reason], it quotes nothing.
  final String message;

  @override
  String toString() => 'ImportException: $message';
}
