import 'package:material_ui/material_ui.dart';

/// The colors to choose from for a folder, all readable on light and dark.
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

/// A folder in its own color.
class FolderIcon extends StatelessWidget {
  const FolderIcon(this.color, {super.key, this.size});

  final int color;
  final double? size;

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.folder, color: Color(0xff000000 | color), size: size);
}

/// A choice from [folderColors], and the [color] there is now if it isn't one
/// of them.
class FolderColorPicker extends StatelessWidget {
  const FolderColorPicker({
    super.key,
    required this.color,
    required this.onChanged,
  });

  final int color;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    children: [
      for (final MapEntry(key: name, value: each) in {
        if (!folderColors.containsValue(color)) 'Now': color,
        ...folderColors,
      }.entries)
        IconButton(
          tooltip: name,
          isSelected: each == color,
          icon: Icon(Icons.circle, color: Color(0xff000000 | each)),
          selectedIcon: Icon(
            Icons.check_circle,
            color: Color(0xff000000 | each),
          ),
          onPressed: () => onChanged(each),
        ),
    ],
  );
}
