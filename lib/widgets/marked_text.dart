import 'package:material_ui/material_ui.dart';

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
    final colors = Theme.of(context).colorScheme;
    final marked = TextStyle(
      backgroundColor: colors.tertiaryContainer,
      color: colors.onTertiaryContainer,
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
    parts.add(TextSpan(text: text.substring(end)));
    return Text.rich(
      TextSpan(children: parts),
      style: style,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}
