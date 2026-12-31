import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'page_keys.dart';

/// Something to do with the keyboard, and the [keys] for it. Each of them is
/// enough.
typedef Shortcut = ({String name, List<SingleActivator> keys});

const _escape = SingleActivator(LogicalKeyboardKey.escape);

/// All the shortcuts, by what they are for. The app gets its own from the same
/// place as these. Those for the format of a text are the editor's.
Map<String, List<Shortcut>> get shortcuts => {
  'Write': [
    (name: 'New entry', keys: [entryKeys]),
    (name: 'New quick note', keys: [noteKeys]),
    (
      name: 'Finish a quick note',
      keys: [doneKeys, const SingleActivator(LogicalKeyboardKey.enter)],
    ),
    (name: 'From the text to its details', keys: [leaveKeys]),
    (name: 'Focus mode, on and off', keys: [focusKeys]),
  ],
  'Find': [
    (name: 'Search', keys: [searchKeys]),
    (
      name: 'From the search to the list, and down in it',
      keys: [const SingleActivator(LogicalKeyboardKey.arrowDown)],
    ),
    (
      name: 'Up in the list',
      keys: [const SingleActivator(LogicalKeyboardKey.arrowUp)],
    ),
    (
      name: 'Open what is chosen in the list',
      keys: [const SingleActivator(LogicalKeyboardKey.enter)],
    ),
  ],
  'Go around': [
    (name: 'Close what is in front, or go back', keys: [_escape, backKeys]),
    (name: 'Settings', keys: [settingsKeys]),
    (name: 'Sync', keys: [syncKeys]),
    (name: 'Lock', keys: [lockKeys]),
    (name: 'Keyboard shortcuts', keys: [shortcutsKeys]),
  ],
  'Format the text of an entry': [
    (name: 'Bold', keys: [command(LogicalKeyboardKey.keyB)]),
    (name: 'Italic', keys: [command(LogicalKeyboardKey.keyI)]),
    (name: 'Underline', keys: [command(LogicalKeyboardKey.keyU)]),
    (
      name: 'Strikethrough',
      keys: [command(LogicalKeyboardKey.keyS, shift: true)],
    ),
    (name: 'Heading', keys: [command(LogicalKeyboardKey.digit2)]),
    (name: 'Smaller heading', keys: [command(LogicalKeyboardKey.digit3)]),
    (
      name: 'Bulleted list',
      keys: [command(LogicalKeyboardKey.keyL, shift: true)],
    ),
    (
      name: 'Numbered list',
      keys: [command(LogicalKeyboardKey.keyO, shift: true)],
    ),
    (name: 'Checklist', keys: [command(LogicalKeyboardKey.keyC, shift: true)]),
    (name: 'Quote', keys: [command(LogicalKeyboardKey.keyB, shift: true)]),
    (name: 'Undo', keys: [command(LogicalKeyboardKey.keyZ)]),
    (name: 'Redo', keys: [command(LogicalKeyboardKey.keyZ, shift: true)]),
  ],
};
