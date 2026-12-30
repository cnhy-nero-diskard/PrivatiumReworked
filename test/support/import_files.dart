import 'dart:convert';
import 'dart:io' show ZLibEncoder;
import 'dart:typed_data';

import 'package:privatium/data/columns.dart';
import 'package:privatium/data/file_bytes.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/data/journal.dart';
import 'package:privatium/imports/zip.dart';

/// A file that is only in memory.
base class FakeFile implements FileBytes {
  FakeFile(this.bytes);

  FakeFile.text(String text) : this(utf8.encode(text));

  final Uint8List bytes;

  /// How much of it has been read.
  int bytesRead = 0;

  @override
  int get length => bytes.length;

  @override
  Future<Uint8List> read(int start, int count) async {
    bytesRead += count;
    return Uint8List.sublistView(bytes, start, start + count);
  }
}

/// A ZIP archive with [files] by their names, packed the way Diaro does it: how
/// long each file is comes after it, and in the list at the end.
Uint8List zipOf(Map<String, List<int>> files, {bool packed = true}) {
  final archive = BytesBuilder();
  final list = BytesBuilder();
  List<int> numbers(List<(int, int)> numbers) => [
    for (final (bytes, number) in numbers)
      for (var at = 0; at < bytes; at++) number >> 8 * at & 0xff,
  ];
  for (final MapEntry(key: name, value: content) in files.entries) {
    final data = packed ? ZLibEncoder(raw: true).convert(content) : content;
    final checksum = crc32(content);
    final method = packed ? 8 : 0;
    final start = archive.length;
    final nameBytes = utf8.encode(name);
    archive
      ..add(numbers([(4, 0x04034b50), (2, 20), (2, 0x0808), (2, method)]))
      ..add(numbers([(4, 0), (4, 0), (4, 0), (4, 0)]))
      ..add(numbers([(2, nameBytes.length), (2, 3)]))
      ..add(nameBytes)
      ..add([1, 2, 3]) // Something extra that the list doesn't mention.
      ..add(data)
      ..add(numbers([(4, 0x08074b50), (4, checksum)]))
      ..add(numbers([(4, data.length), (4, content.length)]));
    list
      ..add(numbers([(4, 0x02014b50), (2, 20), (2, 20), (2, 0x0808)]))
      ..add(numbers([(2, method), (4, 0), (4, checksum)]))
      ..add(numbers([(4, data.length), (4, content.length)]))
      ..add(numbers([(2, nameBytes.length), (2, 0), (2, 0), (2, 0), (2, 0)]))
      ..add(numbers([(4, 0), (4, start)]))
      ..add(nameBytes);
  }
  final listAt = archive.length;
  final listed = list.takeBytes();
  archive
    ..add(listed)
    ..add(numbers([(4, 0x06054b50), (2, 0), (2, 0)]))
    ..add(numbers([(2, files.length), (2, files.length)]))
    ..add(numbers([(4, listed.length), (4, listAt), (2, 0)]));
  return archive.takeBytes();
}

/// A DiaroBackup.xml with [tables] by their names, whose rows are the columns.
String diaroXml(
  Map<String, List<Map<String, String>>> tables, {
  String version = '2',
}) {
  String escaped(String text) =>
      const HtmlEscape(HtmlEscapeMode.element).convert(text);
  return [
    '<data version="$version">',
    for (final MapEntry(key: name, value: rows) in tables.entries) ...[
      '<table name="$name">',
      for (final row in rows) ...[
        '<r>',
        for (final MapEntry(:key, :value) in row.entries)
          '<$key>${escaped(value)}</$key>',
        '</r>',
      ],
      '</table>',
    ],
    '</data>',
  ].join('\n');
}

/// Everything in [entry] that isn't as usual, to compare it in one go.
Map<String, Object?> told(ImportedEntry entry) => {
  if (entry.kind == EntryKind.quickNote) 'kind': 'note',
  'when': [entry.day, ?entry.time].join(' '),
  if (entry.title.isNotEmpty) 'title': entry.title,
  if (entry.text.isNotEmpty) 'text': entry.text,
  'mood': ?entry.mood?.name,
  'folder': ?entry.folder,
  if (entry.tags.isNotEmpty) 'tags': entry.tags,
  if (entry.extras.isNotEmpty) 'extras': entry.extras,
};

List<String> toldLeftOut(ImportedJournal imported) => [
  for (final row in imported.leftOut) '${row.place}: ${row.reason}',
];

/// Adds what is new in [imported], as someone who agrees to it at once. Returns
/// how many entries that were.
Future<int> addNew(Journal journal, ImportedJournal imported) async {
  final result = await journal.addImported(
    imported,
    agreed: await journal.planImport(imported),
    colors: const [1, 2],
  );
  return result.added!.length;
}
