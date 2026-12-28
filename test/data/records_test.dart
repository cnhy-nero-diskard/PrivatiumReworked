import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/journal_database.dart';
import 'package:privatium/data/records.dart';

const _device = '11111111-1111-4111-8111-111111111111';
const _older = '001798362000000-0000-$_device';
const _newer = '001798362000000-0001-$_device';

final _madeAt = DateTime.fromMillisecondsSinceEpoch(1798362000000, isUtc: true);

final _entry = EntryRow(
  localId: 7,
  id: 'entry1',
  kind: EntryKind.entry,
  entryDate: const Day(2026, 12, 28),
  entryTime: const ClockTime(9, 5),
  title: 'Tiếng Việt',
  bodyDelta:
      '[{"insert":"Hi"},{"insert":"\\n","attributes":{"list":"bullet"}}]',
  bodyText: 'Hi',
  mood: Mood.values.last,
  folderId: 'folder1',
  tagIds: const ['tag1', 'tag2'],
  createdAt: _madeAt,
  updatedHlc: _newer,
  source: EntrySource.diaro,
  sourceRef: 'ref',
  extras: '{"weather":{"degrees":21.5}}',
  madeFrom: const [_older],
);

final _folder = FolderRow(
  id: 'folder1',
  name: 'Home',
  color: 0x1e88e5,
  sortOrder: 3,
  createdAt: _madeAt,
  updatedHlc: _older,
);

final _tag = TagRow(
  id: 'tag1',
  name: 'Work',
  nameKey: 'work',
  createdAt: _madeAt,
  updatedHlc: _older,
);

/// As it is after a trip through a file.
Map<String, Object?> _sent(String type, Map<String, Object?> record) =>
    jsonDecode(jsonEncode(SyncRecord.toJson(type, record)))
        as Map<String, Object?>;

void main() {
  test('an entry stays as it was', () {
    final sent = _sent(RecordType.entry, entryRecord(_entry));
    expect(sent, {
      'type': 'entry',
      'id': 'entry1',
      'hlc': _newer,
      'deleted': false,
      'record': {
        'id': 'entry1',
        'kind': 'entry',
        'entry_date': '2026-12-28',
        'entry_time': '09:05',
        'title': 'Tiếng Việt',
        'body_delta': [
          {'insert': 'Hi'},
          {
            'insert': '\n',
            'attributes': {'list': 'bullet'},
          },
        ],
        'body_text': 'Hi',
        'mood': 5,
        'folder_id': 'folder1',
        'tag_ids': ['tag1', 'tag2'],
        'created_at': 1798362000000,
        'updated_hlc': _newer,
        'deleted_hlc': null,
        'source': 'diaro',
        'source_ref': 'ref',
        'extras': {
          'weather': {'degrees': 21.5},
        },
        'made_from': [_older],
      },
    });

    final record = SyncRecord.fromJson(sent) as EntryRecord;
    expect(record.id, 'entry1');
    expect(record.hlc, _newer);
    expect(record.isDeleted, isFalse);
    // Each device has numbers of its own for its search index.
    expect('${record.row}', '${_entry.copyWith(localId: 0)}');
  });

  test('so does a folder, and a tag', () {
    final folder = SyncRecord.fromJson(
      _sent(RecordType.folder, folderRecord(_folder)),
    );
    expect((folder as FolderRecord).row, _folder);
    expect(folder.nameKey, 'home');

    final tag = SyncRecord.fromJson(_sent(RecordType.tag, tagRecord(_tag)));
    expect((tag as TagRecord).row, _tag);
    expect(tag.nameKey, 'work');
  });

  test('the one that another took the place of points to it', () {
    final gone = TagRecord(_tag).replacedBy('tag0', hlc: _newer);
    final sent = _sent(RecordType.tag, gone.record);
    expect(sent['deleted'], isTrue);
    expect((SyncRecord.fromJson(sent) as TagRecord).row, gone.row);
    expect(gone.mergedInto, 'tag0');
    // Nothing is left of the name.
    expect(jsonEncode(sent).toLowerCase(), isNot(contains('work')));
  });

  test('what was waiting before there was sync can still be read', () {
    Map<String, Object?> before(Map<String, Object?> record) => {...record}
      ..remove('made_from')
      ..remove('merged_into');
    final entry = SyncRecord.fromJson(
      _sent(RecordType.entry, before(entryRecord(_entry))),
    );
    expect((entry as EntryRecord).row.madeFrom, isEmpty);
    final tag = SyncRecord.fromJson(
      _sent(RecordType.tag, before(tagRecord(_tag))),
    );
    expect((tag as TagRecord).row, _tag);
  });

  group('what no version of the app writes is refused:', () {
    void refuses(
      String what,
      Object? Function(Map<String, Object?> sent, Map<String, Object?> record)
      change,
    ) => test(what, () {
      final sent = _sent(RecordType.entry, entryRecord(_entry));
      final changed = change(sent, sent['record']! as Map<String, Object?>);
      expect(
        () => SyncRecord.fromJson(changed),
        throwsA(
          isFormatException.having(
            (error) => '$error',
            'which says nothing about the entry',
            isNot(contains('Tiếng')),
          ),
        ),
      );
    });

    refuses('no object', (sent, record) => ['entry']);
    refuses('no record', (sent, record) => sent..remove('record'));
    refuses('another type', (sent, record) => sent..['type'] = 'photo');
    refuses('another id', (sent, record) => sent..['id'] = 'entry2');
    refuses('another stamp', (sent, record) => sent..['hlc'] = _older);
    refuses('deleted, or not', (sent, record) => sent..['deleted'] = true);
    for (final MapEntry(key: name, :value) in <String, Object?>{
      'id': '',
      'kind': 'poem',
      'entry_date': '2026-02-30',
      'entry_time': '25:00',
      'title': null,
      'body_delta': '[]',
      'body_text': 5,
      'mood': 6,
      'folder_id': '',
      'tag_ids': [1],
      'created_at': '1',
      'updated_hlc': 'yesterday',
      'deleted_hlc': 'yesterday',
      'source': 'somewhere',
      'extras': '{}',
      'made_from': ['yesterday'],
    }.entries) {
      refuses('$name: $value', (sent, record) {
        record[name] = value;
        return sent;
      });
    }
  });
}
