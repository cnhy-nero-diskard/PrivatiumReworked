import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

/// Puts [count] made-up entries in [database], going back some twenty years for
/// 5,000 of them. They are as long as what people write, some of it very long,
/// and have a few words very often and most words hardly ever. It writes them
/// without the app's code, which takes a second instead of a minute. That also
/// works for the tables of M2.
///
/// There are 8 folders called "folder0" and so on, and 60 tags called "tag0",
/// with those names for ids as well.
Future<void> fillJournal(
  GeneratedDatabase database, {
  required int count,
}) async {
  final random = Random(1);
  final words = _madeUpWords(random);
  String text(int length) => [
    for (var at = 0; at < length; at++)
      '${words[_mostlyLow(random, words.length)]}'
          '${at % 80 == 79
              ? '.\n'
              : at % 12 == 11
              ? '.'
              : ''}',
  ].join(' ');
  String twoDigits(int number) => '$number'.padLeft(2, '0');

  await database.transaction(() async {
    for (var at = 0; at < 8; at++) {
      await database.customStatement(
        'INSERT INTO folders (id, name, color, sort_order, created_at, '
        "updated_hlc) VALUES (?1, ?1, '#1e88e5', ?2, 0, '')",
        ['folder$at', at],
      );
    }
    for (var at = 0; at < 60; at++) {
      await database.customStatement(
        'INSERT INTO tags (id, name, name_key, created_at, updated_hlc) '
        "VALUES (?1, ?1, ?1, 0, '')",
        ['tag$at'],
      );
    }
    var day = DateTime.utc(2026, 12, 26);
    for (var at = 0; at < count; at++) {
      day = day.subtract(Duration(days: random.nextInt(4)));
      final isNote = random.nextInt(5) == 0;
      final body = isNote
          ? ''
          : text(random.nextInt(50) == 0 ? 2000 : 50 + random.nextInt(400));
      await database.customStatement(
        'INSERT INTO entries (id, kind, entry_date, entry_time, title, '
        'body_delta, body_text, mood, folder_id, tag_ids, created_at, '
        'updated_hlc, source, extras) '
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, '', 'diaro', '{}')",
        [
          'entry$at',
          isNote ? 'quick_note' : 'entry',
          day.toIso8601String().substring(0, 10),
          random.nextInt(4) == 0
              ? null
              : '${twoDigits(random.nextInt(24))}:'
                    '${twoDigits(random.nextInt(60))}',
          text(1 + random.nextInt(isNote ? 15 : 6)),
          jsonEncode([
            {'insert': '$body\n'},
          ]),
          body,
          random.nextInt(3) == 0 ? null : 1 + random.nextInt(5),
          random.nextInt(3) == 0 ? null : 'folder${random.nextInt(8)}',
          jsonEncode([
            for (var tags = random.nextInt(4); tags > 0; tags--)
              'tag${random.nextInt(60)}',
          ]),
          at,
        ],
      );
    }
  });
}

/// 20,000 of them, the common ones first.
List<String> _madeUpWords(Random random) {
  const starts = 'b c d f g h k l m n p r s t v w y st tr ch sh br pl cl';
  const middles = 'a e o ai ea ou oo';
  const ends = 'n r s t l ng nd st m rn';
  String one(String choices) {
    final all = choices.split(' ');
    return all[random.nextInt(all.length)];
  }

  final words = {
    ...'the and i to a was it of in my we that for with on but me at so'.split(
      ' ',
    ),
  };
  while (words.length < 20000) {
    words.add(
      [
        for (var parts = 1 + random.nextInt(3); parts > 0; parts--)
          '${one(starts)}${one(middles)}${one(ends)}',
      ].join(),
    );
  }
  return [...words];
}

/// A number below [end]. The second is half as likely as the first, the third a
/// third as likely, and so on, as it is with the words of a language.
int _mostlyLow(Random random, int end) =>
    exp(random.nextDouble() * log(end)).floor() - 1;
