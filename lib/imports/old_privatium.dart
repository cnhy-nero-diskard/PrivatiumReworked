import 'dart:convert';

import '../data/columns.dart';
import '../data/day.dart';
import '../data/imported.dart';
import '../data/known_entries.dart';
import 'mood_words.dart';
import 'old_cipher.dart';
import 'supabase.dart';
import 'texts.dart';

/// The journal of the old Privatium, in its Supabase project.
final class OldPrivatium {
  /// The [password] is what the old app called its encryption key.
  OldPrivatium(this._tables, {required this._password});

  final SupabaseReader _tables;
  final String _password;
  bool _isStopped = false;

  /// For when nobody is waiting for [read] any more.
  void stop() {
    _isStopped = true;
    _tables.close();
  }

  /// Reads and opens all of it. Calls [onProgress] with how many texts have been
  /// opened, and how many there are.
  ///
  /// A row with anything in it that the password doesn't open is left out, and
  /// listed as unread. Throws an [ImportException] if that is every row.
  Future<ImportedJournal> read({
    void Function(int done, int all)? onProgress,
  }) async {
    final journals = await _tables.rows(
      'journals',
      columns: const [
        'id',
        'date',
        'title',
        'content',
        'folder',
        'mood',
        'created_at',
        'updated_at',
      ],
    );
    if (journals.isEmpty) {
      throw const ImportException(
        "This project has no entries, or the key isn't allowed to see them.",
      );
    }
    final folders = await _tables.rows(
      'folders',
      columns: const ['id', 'name', 'color'],
    );
    final tags = await _tables.rows(
      'tags',
      columns: const ['id', 'name'],
      isOptional: true,
    );
    final links = await _tables.rows(
      'journal_tags',
      columns: const ['journal_id', 'tag_id'],
      order: const ['journal_id', 'tag_id'],
      isOptional: true,
    );

    final opened = await _opened({
      for (final row in [...folders, ...tags, ...journals])
        for (final column in _encrypted)
          if (row[column] case final String text) text,
    }, onProgress);

    final unread = <UnreadRow>[];
    // What the row has in [columns], or null if any of that can't be opened.
    Map<String, String>? texts(
      String kind,
      Map<String, Object?> row,
      Map<String, String> columns,
    ) {
      final texts = <String, String>{};
      for (final MapEntry(key: column, value: name) in columns.entries) {
        final stored = '${row[column] ?? ''}';
        final text = opened.containsKey(stored) ? opened[stored] : stored;
        if (text == null) {
          unread.add(
            UnreadRow(
              '$kind ${row['id']}',
              "Its $name doesn't open with this encryption key.",
            ),
          );
          return null;
        }
        texts[column] = text;
      }
      return texts;
    }

    final folderColors = <String, int>{};
    for (final row in folders) {
      final folder = texts('Folder', row, {'name': 'name', 'color': 'color'});
      if (folder == null) continue;
      if (colorIn(folder['color']!) case final color?) {
        folderColors[oneLine(folder['name']!)] = color;
      }
    }
    final tagNames = <Object?, String>{};
    for (final row in tags) {
      final name = oneLine(texts('Tag', row, {'name': 'name'})?['name'] ?? '');
      if (name.isNotEmpty) tagNames[row['id']] = name;
    }
    final tagsOf = <Object?, List<String>>{};
    for (final link in links) {
      if (tagNames[link['tag_id']] case final name?) {
        (tagsOf[link['journal_id']] ??= []).add(name);
      }
    }

    final entries = <ImportedEntry>[];
    for (final row in journals) {
      final entry = texts('Entry', row, {
        'title': 'title',
        'content': 'text',
        'folder': 'folder',
        'mood': 'mood',
      });
      if (entry == null) continue;
      void leaveOut(String problem) =>
          unread.add(UnreadRow('Entry ${row['id']}', problem));

      final day = _dayIn(row['date']);
      if (day == null) {
        leaveOut("Its date can't be read.");
        continue;
      }
      final createdAt = DateTime.tryParse(row['created_at'] as String? ?? '')
          ?.toUtc();
      final wasFromDiaro = isFromDiaro(day, createdAt);
      final title = oneLine(_unquoted(entry['title']!, row['title']));
      final text = cleanText(_unquoted(entry['content']!, row['content']));
      if (_lost.contains(title) || _lost.contains(text)) {
        leaveOut(
          'The old Privatium had lost its words already, and has an error '
          'message in their place.',
        );
        continue;
      }
      final folder = oneLine(entry['folder']!);
      final mood = oneLine(entry['mood']!);
      entries.add(
        ImportedEntry(
          ref: '${row['id']}',
          // The old app had no other way to tell them apart.
          kind: text.isEmpty ? EntryKind.quickNote : EntryKind.entry,
          day: day,
          // That is what it called one without a title in a file of Diaro's.
          title: wasFromDiaro && title == 'Untitled' ? '' : title,
          text: text,
          mood: moodCalled(mood),
          folder: folder.isEmpty || _lost.contains(folder) ? null : folder,
          tags: tagsOf[row['id']] ?? const [],
          createdAt: createdAt,
          extras: {
            if (mood.isNotEmpty) 'mood': mood,
            'updated_at': ?row['updated_at'],
          },
          wasFromDiaro: wasFromDiaro,
        ),
      );
    }
    return ImportedJournal(
      source: EntrySource.privatium,
      entries: entries,
      folderColors: folderColors,
      unread: unread,
    );
  }

  static const _encrypted = [
    'name',
    'color',
    'title',
    'content',
    'folder',
    'mood',
  ];

  /// What the old app showed, and could save, instead of what it couldn't open.
  static const _lost = {
    '[Encryption Error] Unable to decrypt title',
    '[Encryption Error] Unable to decrypt content',
    '[Decryption Error]',
  };

  /// What is in those of the [stored] texts that are encrypted, or null in one
  /// that doesn't open.
  Future<Map<String, String?>> _opened(
    Set<String> stored,
    void Function(int done, int all)? onProgress,
  ) async {
    final sealed = {for (final text in stored) text: ?SealedText.of(text)};
    final texts = [...sealed.values];

    Future<List<String?>> open(
      List<SealedText> texts, [
      void Function(int done)? onProgress,
    ]) async {
      final opened = await OldCipher.openAll(
        texts,
        password: _password,
        onProgress: onProgress,
        isStopped: () => _isStopped,
      );
      if (_isStopped) throw const ImportException('This was stopped.');
      if (texts.isNotEmpty && opened.nonNulls.isEmpty) {
        throw const ImportException(
          "That encryption key doesn't open this journal. Check that it's the "
          'one the old Privatium had.',
        );
      }
      return opened;
    }

    // All of them can take minutes, so a few come first to find out whether the
    // password is right. The last are the newest, as it may have been another
    // one before.
    final last = texts.length - 16;
    if (last > 48) {
      await open([
        for (var at = 0; at < last; at += last ~/ 48) texts[at],
        ...texts.skip(last),
      ]);
    }
    onProgress?.call(0, texts.length);
    final opened = await open(
      texts,
      (done) => onProgress?.call(done, texts.length),
    );
    return Map.fromIterables(sealed.keys, opened);
  }

  /// The old app wrote some of its first texts as JSON, with quotes around them.
  /// Only one that isn't encrypted can be like that.
  static String _unquoted(String text, Object? stored) {
    if (text != stored || !text.startsWith('"')) return text;
    try {
      return jsonDecode(text) as String;
    } on FormatException {
      return text;
    }
  }

  static Day? _dayIn(Object? date) {
    try {
      return Day.parse('$date');
    } on FormatException {
      return null;
    }
  }
}
