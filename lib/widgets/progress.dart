import 'package:material_ui/material_ui.dart';

/// Says that something is going on, in as much room as an icon has. It turns,
/// unless the device asks for less motion.
class WorkingIcon extends StatelessWidget {
  const WorkingIcon({super.key, required this.label, this.size = 20});

  /// What is going on, for screen readers.
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? Icon(
          Icons.hourglass_empty,
          size: size,
          color: Theme.of(context).colorScheme.primary,
          semanticLabel: label,
        )
      : SizedBox.square(
          dimension: size,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            semanticsLabel: label,
          ),
        );
}

/// How far something is, across the page. Without a [value], nobody knows yet.
class WorkingBar extends StatelessWidget {
  const WorkingBar({super.key, required this.label, this.value});

  /// What is going on, for screen readers. They say the [value] too.
  final String label;

  /// From 0 to 1.
  final double? value;

  @override
  Widget build(BuildContext context) =>
      value == null && MediaQuery.disableAnimationsOf(context)
      // A bar would go back and forth all the time.
      ? Align(
          alignment: AlignmentDirectional.centerStart,
          child: WorkingIcon(label: label),
        )
      : LinearProgressIndicator(value: value, semanticsLabel: label);
}
