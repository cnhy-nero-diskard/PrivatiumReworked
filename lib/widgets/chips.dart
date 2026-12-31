import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// Chips next to each other, as many as fit. The words of each are in [ChipText].
class Chips extends StatelessWidget {
  const Chips({super.key, this.runSpacing = 0, required this.children});

  final double runSpacing;
  final List<Widget> children;

  /// How wide and high an icon in a chip is, however large its words are.
  static const iconBox = BoxConstraints.tightFor(width: 20, height: 20);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) => _Room(
      space.maxWidth,
      child: Wrap(spacing: 8, runSpacing: runSpacing, children: children),
    ),
  );
}

/// The words of a chip in [Chips]. Those that don't fit go on below, as the name
/// of a folder or a tag can be long, and even a date is in large text. A chip
/// would just cut them off.
class ChipText extends StatelessWidget {
  const ChipText(this.words, {super.key, this.icons = 0});

  final String words;

  /// How many icons there are next to the words, with the one to remove it.
  final int icons;

  /// Two times 16, and the edge, which is 2 wide on a chip with the focus.
  static const _around = 36.0;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    // A chip asks how high this is before it takes off the room for its edges and
    // icons, and then keeps to that. So it has to be as wide both times.
    constraints: BoxConstraints(
      maxWidth: max(
        0,
        _Room.of(context) - _around - icons * Chips.iconBox.maxWidth,
      ),
    ),
    child: Text(
      words,
      softWrap: true,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

/// How wide a chip can be.
class _Room extends InheritedWidget {
  const _Room(this.width, {required super.child});

  final double width;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Room>()!.width;

  @override
  bool updateShouldNotify(_Room old) => width != old.width;
}
