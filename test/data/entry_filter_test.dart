import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/entry_filter.dart';

void main() {
  const everything = EntryFilter();
  const full = EntryFilter(
    words: 'tea',
    kind: EntryKind.entry,
    folderId: 'a folder',
    tagIds: {'a tag', 'another'},
    moods: {Mood.happy},
    firstDay: Day(2026, 1, 1),
    lastDay: Day(2026, 12, 31),
  );

  test('counts what is set, and not the words', () {
    expect(everything.count, 0);
    expect(const EntryFilter(words: 'tea').count, 0);
    expect(full.count, 7);
  });

  test('is empty when everything gets through', () {
    expect(everything.isEmpty, isTrue);
    expect(const EntryFilter(words: ' "').isEmpty, isTrue);
    expect(const EntryFilter(words: 'tea').isEmpty, isFalse);
    expect(const EntryFilter(moods: {Mood.sad}).isEmpty, isFalse);
  });

  test('is the same as another that lets the same through', () {
    const other = EntryFilter(
      words: ' tea ',
      kind: EntryKind.entry,
      folderId: 'a folder',
      // In another order.
      tagIds: {'another', 'a tag'},
      moods: {Mood.happy},
      firstDay: Day(2026, 1, 1),
      lastDay: Day(2026, 12, 31),
    );
    expect(other, full);
    expect(other.hashCode, full.hashCode);
  });

  test('can have any part of it changed, or taken away', () {
    final changes = {
      'words': (full.copyWith(words: ''), everything.copyWith(words: 'tea')),
      'kind': (
        full.copyWith(kind: () => null),
        everything.copyWith(kind: () => EntryKind.entry),
      ),
      'folder': (
        full.copyWith(folderId: () => null),
        everything.copyWith(folderId: () => 'a folder'),
      ),
      'tags': (
        full.copyWith(tagIds: const {}),
        everything.copyWith(tagIds: const {'a tag', 'another'}),
      ),
      'moods': (
        full.copyWith(moods: const {}),
        everything.copyWith(moods: const {Mood.happy}),
      ),
      'first day': (
        full.copyWith(firstDay: () => null),
        everything.copyWith(firstDay: () => const Day(2026, 1, 1)),
      ),
      'last day': (
        full.copyWith(lastDay: () => null),
        everything.copyWith(lastDay: () => const Day(2026, 12, 31)),
      ),
    };
    for (final MapEntry(key: what, value: (without, only)) in changes.entries) {
      expect(without, isNot(full), reason: what);
      expect(only, isNot(everything), reason: what);
      final words = what == 'words' ? 0 : 1;
      final part = what == 'tags' ? 2 : words;
      expect(without.count, full.count - part, reason: what);
      expect(only.count, part, reason: what);
      expect(only.words, words == 0 ? 'tea' : '', reason: what);
    }
    expect(full.copyWith(), full);
  });

  test('asks for every word, each as the start of one', () {
    const asked = {
      'tea': '"tea"*',
      'green  tea': '"green"* "tea"*',
      ' \tgreen\ntea\u00a0': '"green"* "tea"*',
      "don't": '"don\'t"*',
      'Piña ở': '"Piña"* "ở"*',
      '2026-12': '"2026-12"*',
      // What means something to the search index is only a word here.
      'say "hi"': '"say"* """hi"""*',
      'tea AND rum': '"tea"* "AND"* "rum"*',
      'title:tea*': '"title:tea*"*',
      'NEAR(tea': '"NEAR(tea"*',
      'te\x00a': '"te"* "a"*',
    };
    for (final MapEntry(key: words, value: query) in asked.entries) {
      expect(EntryFilter(words: words).query, query, reason: words);
    }
  });

  test('asks for nothing that the index has no letters or numbers of', () {
    for (final words in ['', '  ', '"', '*', '- ? !', '…', '🌊', '\x00']) {
      expect(EntryFilter(words: words).query, isNull, reason: words);
    }
    expect(const EntryFilter(words: 'tea & 🌊 rum').query, '"tea"* "rum"*');
  });

  test('one day of it is only that day, if its dates have it', () {
    const day = Day(2026, 9, 15);
    const filter = EntryFilter(words: 'sea', folderId: 'a');
    expect(
      filter.onDay(day),
      filter.copyWith(firstDay: () => day, lastDay: () => day),
    );
    final month = filter.copyWith(
      firstDay: () => const Day(2026, 9, 1),
      lastDay: () => const Day(2026, 9, 30),
    );
    expect(month.onDay(day), filter.onDay(day));

    // Nothing is after the first of these, and before the last.
    for (final outside in [const Day(2026, 8, 31), const Day(2026, 10, 1)]) {
      final EntryFilter(:firstDay, :lastDay) = month.onDay(outside);
      expect(firstDay!.compareTo(lastDay!), isPositive);
    }
  });
}
