import 'columns.dart';
import 'day.dart';

/// What an import has read from another app. None of it is in the journal yet.
final class ImportedJournal {
  const ImportedJournal({
    required this.source,
    required this.entries,
    this.folderColors = const {},
    this.unread = const [],
    this.fileCount = 0,
  });

  final EntrySource source;
  final List<ImportedEntry> entries;

  /// The colors that folders have there, by name.
  final Map<String, int> folderColors;

  /// What couldn't be read, and so is not in [entries].
  final List<UnreadRow> unread;

  /// How many photos and other files there are. They stay behind.
  final int fileCount;
}

/// An entry as an import has read it. Its folder and tags are still names.
final class ImportedEntry {
  const ImportedEntry({
    required this.ref,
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

  /// Whether the old Privatium had it from a file of Diaro's. That took its time
  /// away, and could move it to the day before.
  final bool wasFromDiaro;
}

/// Something that an import couldn't read.
final class UnreadRow {
  const UnreadRow(this.place, this.problem);

  /// Where to look for it, such as "Row 12".
  final String place;

  /// What is wrong with it. This never says what is in it.
  final String problem;
}

/// Why nothing could be imported at all.
final class ImportException implements Exception {
  const ImportException(this.message);

  /// For whoever is importing. Like [UnreadRow.problem], it quotes nothing.
  final String message;

  @override
  String toString() => 'ImportException: $message';
}
