import '../data/imported.dart';

/// The rows of a CSV file, each with its cells.
///
/// Empty lines are rows too, so that the first one is row 1 of a spreadsheet and
/// so on. A cell in quotes can have commas, line breaks and doubled quotes.
///
/// Throws an [ImportException] if a quote is never closed. All that comes after
/// it would be in one cell.
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var cells = <String>[];
  final cell = StringBuffer();
  // The number of the row in which the quote starts that is open now.
  int? quoted;

  void endCell() {
    cells.add('$cell');
    cell.clear();
  }

  void endRow() {
    endCell();
    rows.add(cells);
    cells = [];
  }

  for (var at = 0; at < text.length; at++) {
    final character = text[at];
    final next = at + 1 < text.length ? text[at + 1] : null;
    if (quoted != null) {
      if (character != '"') {
        cell.write(character);
      } else if (next == '"') {
        cell.write('"');
        at++;
      } else {
        quoted = null;
      }
      continue;
    }
    switch (character) {
      case '"' when cell.isEmpty:
        quoted = rows.length + 1;
      case ',':
        endCell();
      case '\r' when next == '\n':
        break; // The line ends with the other one.
      case '\r' || '\n':
        endRow();
      default:
        cell.write(character);
    }
  }
  if (quoted != null) {
    throw ImportException(
      'This file is damaged. A quote that starts in row $quoted never ends, so '
      'nothing after it can be read.',
    );
  }
  if (cells.isNotEmpty || cell.isNotEmpty) endRow();
  return rows;
}
