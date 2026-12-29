import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import '../sync/hlc.dart';
import 'columns.dart';
import 'day.dart';
import 'journal_database.dart';

/// The kinds of record that sync, as outbox.record_type has them.
abstract final class RecordType {
  static const entry = 'entry';
  static const folder = 'folder';
  static const tag = 'tag';
}

/// What makes two names the same, however they are typed.
String keyOfName(String name) => name.trim().toLowerCase();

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
  'made_from': row.madeFrom,
};

Map<String, Object?> folderRecord(FolderRow row) => {
  'id': row.id,
  'name': row.name,
  'color': Folders.$convertercolor.toSql(row.color),
  'sort_order': row.sortOrder,
  'created_at': row.createdAt.millisecondsSinceEpoch,
  'updated_hlc': row.updatedHlc,
  'deleted_hlc': row.deletedHlc,
  'merged_into': row.mergedInto,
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

/// A version of a record, as the devices send it to each other.
sealed class SyncRecord {
  const SyncRecord();

  /// Reads what [toJson] writes. Throws a [FormatException] for anything that no
  /// version of the app would write, which says nothing of what is in it.
  factory SyncRecord.fromJson(Object? json) {
    final fields = _Fields(json);
    final row = _Fields(fields.any('record'));
    final record = switch (fields.text('type')) {
      RecordType.entry => EntryRecord(_entryRow(row)),
      RecordType.folder => FolderRecord(_folderRow(row)),
      RecordType.tag => TagRecord(_tagRow(row)),
      _ => throw const FormatException('Not a type of record'),
    };
    if (record.id != fields.text('id') ||
        record.hlc != fields.text('hlc') ||
        record.isDeleted != fields.any('deleted')) {
      throw const FormatException('Not the record that it says');
    }
    return record;
  }

  /// [record] is what one of the functions above has made.
  static Map<String, Object?> toJson(
    String type,
    Map<String, Object?> record,
  ) => {
    'type': type,
    'id': record['id'],
    'hlc': record['updated_hlc'],
    'deleted': record['deleted_hlc'] != null,
    'record': record,
  };

  String get type;
  String get id;
  String get hlc;
  bool get isDeleted;
}

final class EntryRecord extends SyncRecord {
  const EntryRecord(this.row);

  final EntryRow row;

  @override
  String get type => RecordType.entry;
  @override
  String get id => row.id;
  @override
  String get hlc => row.updatedHlc;
  @override
  bool get isDeleted => row.deletedHlc != null;
}

/// A folder or a tag. There can only be one by each name.
sealed class NameRecord extends SyncRecord {
  const NameRecord();

  /// What makes it the same as another one.
  String get nameKey;

  /// The one that took its place, if it did.
  String? get mergedInto;

  /// The whole record as JSON.
  Map<String, Object?> get record;

  /// The tombstone that it leaves when [other] takes its place. It is the same
  /// whichever version of this one a device has.
  NameRecord replacedBy(String other, {required String hlc});

  /// Whether this version takes the place of [here].
  bool replaces(NameRecord here) => switch (hlc.compareTo(here.hlc)) {
    // When three devices have made the same name, two of them can replace it by
    // different ones at the same time.
    0 when mergedInto != here.mergedInto =>
      (mergedInto ?? '').compareTo(here.mergedInto ?? '') < 0,
    // Two copies of a device could give a name the same stamp: see Merge. Any
    // order will do, if it is the same everywhere.
    0 => jsonEncode(record).compareTo(jsonEncode(here.record)) > 0,
    final order => order > 0,
  };

  /// Whether both are the same version.
  bool isSameAs(NameRecord other) =>
      hlc == other.hlc && jsonEncode(record) == jsonEncode(other.record);
}

final class FolderRecord extends NameRecord {
  const FolderRecord(this.row);

  final FolderRow row;

  @override
  String get type => RecordType.folder;
  @override
  String get id => row.id;
  @override
  String get hlc => row.updatedHlc;
  @override
  bool get isDeleted => row.deletedHlc != null;
  @override
  String get nameKey => keyOfName(row.name);
  @override
  String? get mergedInto => row.mergedInto;
  @override
  Map<String, Object?> get record => folderRecord(row);

  @override
  FolderRecord replacedBy(String other, {required String hlc}) => FolderRecord(
    row.copyWith(
      name: '',
      color: 0,
      sortOrder: 0,
      updatedHlc: hlc,
      deletedHlc: Value(hlc),
      mergedInto: Value(other),
    ),
  );
}

final class TagRecord extends NameRecord {
  const TagRecord(this.row);

  final TagRow row;

  @override
  String get type => RecordType.tag;
  @override
  String get id => row.id;
  @override
  String get hlc => row.updatedHlc;
  @override
  bool get isDeleted => row.deletedHlc != null;
  @override
  String get nameKey => row.nameKey;
  @override
  String? get mergedInto => row.mergedInto;
  @override
  Map<String, Object?> get record => tagRecord(row);

  @override
  TagRecord replacedBy(String other, {required String hlc}) => TagRecord(
    row.copyWith(
      name: '',
      nameKey: '',
      updatedHlc: hlc,
      deletedHlc: Value(hlc),
      mergedInto: Value(other),
    ),
  );
}

EntryRow _entryRow(_Fields fields) => EntryRow(
  localId: 0, // The table gives it one.
  id: fields.id('id'),
  kind: const EntryKindColumn().fromSql(fields.text('kind')),
  entryDate: Day.parse(fields.text('entry_date')),
  entryTime: switch (fields.textOrNull('entry_time')) {
    final time? => ClockTime.parse(time),
    null => null,
  },
  title: fields.text('title'),
  bodyDelta: jsonEncode(fields.list('body_delta')),
  bodyText: fields.text('body_text'),
  mood: switch (fields.wholeOrNull('mood')) {
    final number? => const MoodColumn().fromSql(number),
    null => null,
  },
  folderId: fields.idOrNull('folder_id'),
  tagIds: [
    for (final id in fields.list('tag_ids'))
      id is String ? id : throw const FormatException('Not a tag'),
  ],
  createdAt: fields.moment('created_at'),
  updatedHlc: fields.stamp('updated_hlc'),
  deletedHlc: fields.stampOrNull('deleted_hlc'),
  source: const EntrySourceColumn().fromSql(fields.text('source')),
  sourceRef: fields.textOrNull('source_ref'),
  extras: jsonEncode(fields.object('extras')),
  madeFrom: [
    for (final stamp in fields.listOrNull('made_from') ?? const [])
      stamp is String
          ? '${Hlc.parse(stamp)}'
          : throw const FormatException('Not a stamp'),
  ],
);

FolderRow _folderRow(_Fields fields) => FolderRow(
  id: fields.id('id'),
  name: fields.text('name'),
  color: const ColorColumn().fromSql(fields.text('color')),
  sortOrder: fields.whole('sort_order'),
  createdAt: fields.moment('created_at'),
  updatedHlc: fields.stamp('updated_hlc'),
  deletedHlc: fields.stampOrNull('deleted_hlc'),
  mergedInto: fields.idOrNull('merged_into'),
);

TagRow _tagRow(_Fields fields) => TagRow(
  id: fields.id('id'),
  name: fields.text('name'),
  nameKey: fields.text('name_key'),
  createdAt: fields.moment('created_at'),
  updatedHlc: fields.stamp('updated_hlc'),
  deletedHlc: fields.stampOrNull('deleted_hlc'),
  mergedInto: fields.idOrNull('merged_into'),
);

/// Reads values out of decoded JSON. One that is missing is the same as null,
/// since what was in the outbox before there was sync lacks a few.
final class _Fields {
  _Fields(Object? json)
    : _json = json is Map<String, Object?>
          ? json
          : throw const FormatException('Not a JSON object');

  final Map<String, Object?> _json;

  Object? any(String name) => _json[name];

  String text(String name) => _get(name);
  String? textOrNull(String name) => _get(name);
  int whole(String name) => _get(name);
  int? wholeOrNull(String name) => _get(name);
  List<Object?> list(String name) => _get(name);
  List<Object?>? listOrNull(String name) => _get(name);
  Map<String, Object?> object(String name) => _get(name);

  String id(String name) => idOrNull(name) ?? (throw _wrong(name));
  String? idOrNull(String name) {
    final id = textOrNull(name);
    return id == '' ? throw _wrong(name) : id;
  }

  String stamp(String name) => stampOrNull(name) ?? (throw _wrong(name));
  String? stampOrNull(String name) => switch (textOrNull(name)) {
    final stamp? => '${Hlc.parse(stamp)}',
    null => null,
  };

  DateTime moment(String name) => const MomentColumn().fromSql(whole(name));

  T _get<T>(String name) {
    final value = _json[name];
    return value is T ? value : throw _wrong(name);
  }

  FormatException _wrong(String name) =>
      FormatException('$name is missing or wrong');
}
