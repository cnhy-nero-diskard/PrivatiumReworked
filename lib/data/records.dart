import 'dart:convert';

import 'journal_database.dart';

/// The kinds of record that sync, as outbox.record_type has them.
abstract final class RecordType {
  static const entry = 'entry';
  static const folder = 'folder';
  static const tag = 'tag';
}

// A whole record as JSON, under the names of its columns. What is JSON in a
// column stays JSON here, instead of a text with JSON in it.

Map<String, Object?> entryRecord(EntryRow row) => {
  'id': row.id,
  'kind': row.kind.id,
  'entry_date': '${row.entryDate}',
  'entry_time': row.entryTime?.toString(),
  'title': row.title,
  'body_delta': jsonDecode(row.bodyDelta),
  'body_text': row.bodyText,
  'mood': row.mood?.number,
  'folder_id': row.folderId,
  'tag_ids': row.tagIds,
  'created_at': row.createdAt.millisecondsSinceEpoch,
  'updated_hlc': row.updatedHlc,
  'deleted_hlc': row.deletedHlc,
  'source': row.source.id,
  'source_ref': row.sourceRef,
  'extras': jsonDecode(row.extras),
};

Map<String, Object?> folderRecord(FolderRow row) => {
  'id': row.id,
  'name': row.name,
  'color': Folders.$convertercolor.toSql(row.color),
  'sort_order': row.sortOrder,
  'created_at': row.createdAt.millisecondsSinceEpoch,
  'updated_hlc': row.updatedHlc,
  'deleted_hlc': row.deletedHlc,
};

Map<String, Object?> tagRecord(TagRow row) => {
  'id': row.id,
  'name': row.name,
  'name_key': row.nameKey,
  'created_at': row.createdAt.millisecondsSinceEpoch,
  'updated_hlc': row.updatedHlc,
  'deleted_hlc': row.deletedHlc,
  'merged_into': row.mergedInto,
};
