import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';
import 'touch_feedback.dart';

/// The colors to choose from for a folder. The journal keeps these, and
/// [folderColorOn] makes sure that they can be seen.
const folderColors = {
  'Green': 0x43a047,
  'Teal': 0x00897b,
  'Blue': 0x1e88e5,
  'Indigo': 0x5c6bc0,
  'Purple': 0x8e24aa,
  'Pink': 0xd81b60,
  'Red': 0xe53935,
  'Orange': 0xf4511e,
  'Yellow': 0xc99700,
  'Brown': 0x8d6e63,
  'Grey': 0x757575,
};

/// [color] on a page with these [colors]. It gets some of their ink if it would
/// be too close to the paper, also that of a dialog.
Color folderColorOn(ColorScheme colors, int color) {
  final chosen = Color(0xff000000 | color);
  var shown = chosen;
  // While light turns into dark, ink and paper are nearly the same for a moment.
  // Then even all of the ink isn't enough.
  for (var tenths = 1; tenths <= 10; tenths++) {
    if (_contrast(shown, colors.surfaceContainerHigh) >= 3) break;
    shown = Color.lerp(chosen, colors.onSurface, tenths / 10)!;
  }
  return shown;
}

double _contrast(Color one, Color other) {
  final lights = [one.computeLuminance(), other.computeLuminance()]..sort();
  return (lights.last + 0.05) / (lights.first + 0.05);
}

/// A folder in its own color.
class FolderIcon extends StatelessWidget {
  const FolderIcon(this.color, {super.key, this.size});

  final int color;
  final double? size;

  @override
  Widget build(BuildContext context) => Icon(
    Icons.folder,
    color: folderColorOn(Theme.of(context).colorScheme, color),
    size: size,
  );
}

/// A choice from [folderColors], and the [color] there is now if it isn't one
/// of them. It says which one is chosen, for whoever can't tell them apart.
class FolderColorPicker extends StatelessWidget {
  const FolderColorPicker({
    super.key,
    required this.color,
    required this.onChanged,
  });

  final int color;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final choices = {
      if (!folderColors.containsValue(color)) 'As it was': color,
      ...folderColors,
    };
    final name = choices.entries.firstWhere((each) => each.value == color).key;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Gap.tiny,
      children: [
        Text('Color: $name', style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          children: [
            for (final MapEntry(key: name, value: each) in choices.entries)
              IconButton(
                tooltip: name,
                isSelected: each == color,
                icon: Icon(Icons.circle, color: folderColorOn(colors, each)),
                selectedIcon: Icon(
                  Icons.check_circle,
                  color: folderColorOn(colors, each),
                ),
                onPressed: () {
                  selectionFeedback(context);
                  onChanged(each);
                },
              ),
          ],
        ),
      ],
    );
  }
}
