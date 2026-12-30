import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';

/// Text from the list of entries. What a search has found in it is marked, as
/// journal.drift says: it is between the characters 2 and 3.
class MarkedText extends StatelessWidget {
  const MarkedText(this.text, {super.key, required this.maxLines, this.style});

  final String text;
  final int maxLines;
  final TextStyle? style;

  // The end can be missing, when the text was cut off.
  static final _mark = RegExp('\x02([^\x03]*)\x03?');

  @override
  Widget build(BuildContext context) {
    final mark = _mark.firstMatch(text);
    if (mark == null) return _show(context, text);
    return LayoutBuilder(
      builder: (context, space) => _show(
        context,
        _fits(context, text.substring(0, mark.end), space.maxWidth)
            ? text
            : _startingNear(mark),
      ),
    );
  }

  Widget _show(BuildContext context, String text) => Text.rich(
    TextSpan(children: _parts(context, text)),
    style: style,
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
  );

  List<TextSpan> _parts(BuildContext context, String text) {
    final style = JournalStyle.of(context);
    final marked = TextStyle(
      backgroundColor: style.searchHit,
      color: style.onSearchHit,
      fontWeight: FontWeight.w600,
    );
    final parts = <TextSpan>[];
    var end = 0;
    for (final mark in _mark.allMatches(text)) {
      parts
        ..add(TextSpan(text: text.substring(end, mark.start)))
        ..add(TextSpan(text: mark[1], style: marked));
      end = mark.end;
    }
    return parts..add(TextSpan(text: text.substring(end)));
  }

  /// Whether there is room for all of [start], and for the dots after it.
  bool _fits(BuildContext context, String start, double width) {
    final painter = TextPainter(
      text: TextSpan(
        style: DefaultTextStyle.of(context).style.merge(style),
        children: _parts(context, '$start…'),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: maxLines,
    )..layout(maxWidth: width);
    final fits = !painter.didExceedMaxLines;
    painter.dispose();
    return fits;
  }

  /// The text from a few words before [mark]. What was found should be in
  /// sight, however far into a sentence it is.
  String _startingNear(Match mark) {
    const before = 20;
    if (mark.start <= before) return text;
    final start = text.lastIndexOf(RegExp(r'\s'), mark.start - before) + 1;
    return start == 0 ? text : '…${text.substring(start)}';
  }
}
