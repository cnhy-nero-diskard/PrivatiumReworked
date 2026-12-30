import 'package:flutter/foundation.dart';

import 'columns.dart';
import 'day.dart';

/// Which entries to show. An entry has to get through all that is set here.
@immutable
final class EntryFilter {
  const EntryFilter({
    this.words = '',
    this.kind,
    this.folderId,
    this.tagIds = const {},
    this.moods = const {},
    this.firstDay,
    this.lastDay,
  });

  /// What someone typed to search for, in titles and texts.
  final String words;

  /// Only entries or only quick notes. Null shows both.
  final EntryKind? kind;
  final String? folderId;

  /// An entry needs all of these.
  final Set<String> tagIds;

  /// For an entry, one of these is enough.
  final Set<Mood> moods;

  /// The days themselves are included.
  final Day? firstDay;
  final Day? lastDay;

  /// How many things are set, apart from the [words].
  int get count =>
      [?kind, ?folderId, ...tagIds, ...moods, ?firstDay, ?lastDay].length;

  /// Whether everything gets through.
  bool get isEmpty => count == 0 && query == null;

  /// The search on its own.
  EntryFilter get onlyWords => EntryFilter(words: words);

  /// What of this is on [day]. That is nothing, if the day isn't between the ones
  /// that are set.
  EntryFilter onDay(Day day) {
    final EntryFilter(:firstDay, :lastDay) = this;
    return copyWith(
      firstDay: () =>
          firstDay != null && firstDay.compareTo(day) > 0 ? firstDay : day,
      lastDay: () =>
          lastDay != null && lastDay.compareTo(day) < 0 ? lastDay : day,
    );
  }

  /// The [words] as a question to the search index: every one of them has to be
  /// there, or a longer word that starts with it. Null if there is nothing to
  /// ask, as the index only knows letters and numbers.
  String? get query {
    final asked = [
      for (final word in words.split(_space))
        if (_known.hasMatch(word)) '"${word.replaceAll('"', '""')}"*',
    ];
    return asked.isEmpty ? null : asked.join(' ');
  }

  // The character 0 would end the question halfway.
  static final _space = RegExp(r'[\s\x00]+');
  static final _known = RegExp(r'[\p{L}\p{N}]', unicode: true);

  /// With some of it changed. What can be nothing is given as a function, which
  /// may return null.
  EntryFilter copyWith({
    String? words,
    EntryKind? Function()? kind,
    String? Function()? folderId,
    Set<String>? tagIds,
    Set<Mood>? moods,
    Day? Function()? firstDay,
    Day? Function()? lastDay,
  }) => EntryFilter(
    words: words ?? this.words,
    kind: kind == null ? this.kind : kind(),
    folderId: folderId == null ? this.folderId : folderId(),
    tagIds: tagIds ?? this.tagIds,
    moods: moods ?? this.moods,
    firstDay: firstDay == null ? this.firstDay : firstDay(),
    lastDay: lastDay == null ? this.lastDay : lastDay(),
  );

  /// The same if the same entries get through, whatever is between the [words].
  @override
  bool operator ==(Object other) =>
      other is EntryFilter &&
      other.query == query &&
      other.kind == kind &&
      other.folderId == folderId &&
      setEquals(other.tagIds, tagIds) &&
      setEquals(other.moods, moods) &&
      other.firstDay == firstDay &&
      other.lastDay == lastDay;

  @override
  int get hashCode => Object.hash(
    query,
    kind,
    folderId,
    Object.hashAllUnordered(tagIds),
    Object.hashAllUnordered(moods),
    firstDay,
    lastDay,
  );
}
