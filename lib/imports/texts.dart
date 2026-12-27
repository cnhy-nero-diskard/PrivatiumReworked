/// [text] as the journal keeps it: every line break the same, no empty end, and
/// none of the characters that can't be seen. Search has a use of its own for
/// two of those.
String cleanText(String text) => text
    .replaceAll(RegExp(r'\r\n?|[\v\f]'), '\n')
    .replaceAll(RegExp(r'[\x00-\x08\x0e-\x1f\x7f]'), '')
    .trimRight();

/// [text] as a title or a name, which are one line.
String oneLine(String text) =>
    cleanText(text).replaceAll(RegExp(r'\n+'), ' ').trim();

/// The color in [text], such as `#673AB7`, or null if there is none.
int? colorIn(String text) => RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(text.trim())
    ? int.parse(text.trim().substring(1), radix: 16)
    : null;
