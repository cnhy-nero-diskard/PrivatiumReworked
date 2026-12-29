import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import '../data/file_bytes.dart';
import '../data/imported.dart';
import 'diaro_backup.dart';
import 'diaro_csv.dart';
import 'zip.dart';

/// Reads the file that someone has from Diaro, which is a backup or a CSV file.
/// Which one it is shows in what is in it, as its name can be anything.
///
/// Throws an [ImportException] if it can't be read.
Future<ImportedJournal> readDiaroFile(FileBytes file) async {
  final start = await file.read(0, min(2, file.length));
  if (ascii.decode(start, allowInvalid: true) == 'PK') {
    final archive = await ZipArchive.open(file);
    final name = archive.names.where(_isCalled('DiaroBackup.xml')).firstOrNull;
    if (name == null) {
      throw ImportException(
        archive.names.any(_isCalled('DiaroBackup.denc'))
            ? 'This backup is encrypted, and only Diaro can open it. In Diaro, '
                  'choose “Create backup file” instead of “Create encrypted '
                  'backup file”, and use that one.'
            : "This isn't a backup from Diaro.",
      );
    }
    final packed = await archive.read(name, limit: _limit);
    return Isolate.run(() => _readText(packed.unpack()));
  }
  if (file.length > _limit) {
    throw const ImportException('This file is too large to read.');
  }
  final bytes = await file.read(0, file.length);
  return Isolate.run(() => _readText(bytes));
}

/// Far more than anyone writes, and little enough to have in memory.
const _limit = 100 << 20;

/// The archive may have been packed again, with a folder around everything.
bool Function(String) _isCalled(String name) =>
    (path) => path.split('/').last == name;

ImportedJournal _readText(Uint8List bytes) {
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw const ImportException(
      "This isn't a file from Diaro, or another program has saved it with "
      'other characters. If that was a spreadsheet, save it as CSV UTF-8.',
    );
  }
  return text.trimLeft().startsWith('<')
      ? readDiaroBackup(text)
      : readDiaroCsv(text);
}
