import 'package:material_ui/material_ui.dart';

/// [text] in one line. It gets smaller where that doesn't fit, such as large
/// text on a small phone, instead of losing its end. This is for the name of a
/// page or a field, which has no room for a second line.
class OneLine extends StatelessWidget {
  const OneLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(text, maxLines: 1),
  );
}
