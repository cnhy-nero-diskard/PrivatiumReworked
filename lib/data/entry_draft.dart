import 'columns.dart';
import 'day.dart';
import 'entry.dart';
import 'journal.dart';

/// What someone was writing in an entry when it couldn't be saved.
final class EntryDraft {
  const EntryDraft({
    required this.id,
    required this.content,
    this.newTags = const {},
    this.madeFrom,
  });

  /// Reads what [toJson] writes. Throws a [FormatException] for anything else.
  factory EntryDraft.fromJson(Map<String, Object?> json) {
    try {
      final content = json['content'] as Map<String, Object?>?;
      return EntryDraft(
        id: json['id']! as String,
        content: content == null ? null : _contentFrom(content),
        newTags: (json['new_tags']! as Map<String, Object?>).cast(),
        madeFrom: json['made_from'] as String?,
      );
    } on TypeError {
      throw const FormatException('Not a draft');
    }
  }

  final String id;

  /// Null if the entry was emptied, and has to go.
  final EntryContent? content;

  /// See [Journal.saveEntry].
  final Map<String, String> newTags;
  final String? madeFrom;

  Map<String, Object?> toJson() => {
    'id': id,
    'content': switch (content) {
      null => null,
      final content => {
        'kind': content.kind.id,
        'day': '${content.day}',
        'time': content.time?.toString(),
        'title': content.title,
        'body_delta': content.body.delta,
        'body_text': content.body.text,
        'mood': content.mood?.number,
        'folder_id': content.folderId,
        'tag_ids': content.tagIds,
      },
    },
    'new_tags': newTags,
    'made_from': madeFrom,
  };

  static EntryContent _contentFrom(Map<String, Object?> json) => EntryContent(
    kind: const EntryKindColumn().fromSql(json['kind']! as String),
    day: Day.parse(json['day']! as String),
    time: switch (json['time'] as String?) {
      null => null,
      final time => ClockTime.parse(time),
    },
    title: json['title']! as String,
    body: EntryBody(
      delta: json['body_delta']! as String,
      text: json['body_text']! as String,
    ),
    mood: switch (json['mood'] as int?) {
      null => null,
      final number => const MoodColumn().fromSql(number),
    },
    folderId: json['folder_id'] as String?,
    tagIds: (json['tag_ids']! as List<Object?>).cast<String>().toList(),
  );

  /// Writes it in [journal], as the page would have. If the entry has changed
  /// since, what it says now is kept as a copy.
  Future<void> saveIn(Journal journal) async {
    final content = this.content;
    // The page may have managed to save it after all.
    if (content == (await journal.readEntry(id))?.content) return;
    content == null
        ? await journal.deleteEntry(id, madeFrom: madeFrom)
        : await journal.saveEntry(
            id,
            content,
            newTags: newTags,
            madeFrom: madeFrom,
          );
  }
}
