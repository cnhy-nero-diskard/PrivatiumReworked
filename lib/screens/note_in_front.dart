import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../widgets/dialogs.dart';
import '../widgets/journal_theme.dart';
import '../widgets/page_keys.dart';
import 'entry_screen.dart';

/// Opens a quick note in a sheet over the bottom of the page, on a phone.
/// [build] makes the note for its place, and later the entry that it becomes for
/// a page of its own.
Future<void> showNoteSheet(
  BuildContext context, {
  required OpenEntry note,
  required Widget Function(EntryPlace? place) build,
}) => showSheet(
  context,
  color: JournalStyle.of(context).note,
  builder: (_) => _NoteSheet(note: note, build: build),
);

class _NoteSheet extends StatefulWidget {
  const _NoteSheet({required this.note, required this.build});

  final OpenEntry note;
  final Widget Function(EntryPlace? place) build;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  /// How high this was when the note moved to a page of its own. That then covers
  /// what is left here.
  double? _left;

  /// The very same note goes on there, with all that isn't saved yet.
  void _turnIntoEntry() {
    if (_left != null || !isOnTop(context)) return;
    setState(() => _left = context.size!.height);
    openPage(context, widget.build(null), replaces: true);
    widget.note.page.currentState!.turnIntoEntry();
  }

  @override
  Widget build(BuildContext context) => Padding(
    // Above the keyboard.
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: _left == null
          ? widget.build(NoteInFront(onTurnIntoEntry: _turnIntoEntry))
          : SizedBox(height: _left),
    ),
  );
}

/// A quick note in a small window of its own, in front of everything else on a
/// computer. A click anywhere else closes it.
class NotePopover extends StatelessWidget {
  const NotePopover({
    super.key,
    required this.right,
    required this.onClose,
    required this.focus,
    required this.child,
  });

  /// Where its right edge goes, below the button that opens it. Null if that
  /// isn't there, and then it is in the middle.
  final double? right;
  final VoidCallback onClose;
  final FocusScopeNode focus;
  final Widget child;

  /// How far it is from the top, where the search and the buttons are.
  static const _top = 60.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, window) {
      final width = min(440.0, window.maxWidth - 2 * Gap.medium);
      final right = this.right;
      final left = right == null
          ? (window.maxWidth - width) / 2
          : (right - width).clamp(
              Gap.medium,
              window.maxWidth - width - Gap.medium,
            );
      // A small window has no room to spare.
      final top = window.maxHeight < 480 ? Gap.medium : _top;
      return Stack(
        children: [
          // Counts as part of the text, so that a click doesn't end the writing
          // if there is a reason to stay.
          TextFieldTapRegion(
            child: ModalBarrier(
              color: Theme.of(context).colorScheme.scrim
                  .withValues(alpha: 0.16),
              onDismiss: onClose,
              semanticsLabel: 'Close quick note',
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: width,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: window.maxHeight - top - Gap.medium,
              ),
              child: Semantics(
                container: true,
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: 'Quick note',
                child: _card(context),
              ),
            ),
          ),
        ],
      );
    },
  );

  /// Looks like a note in the list.
  Widget _card(BuildContext context) => Material(
    color: JournalStyle.of(context).note,
    elevation: 6,
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(color: JournalStyle.of(context).noteEdge, width: 4),
        ),
      ),
      child: PageKeys(
        keys: {doneKeys: onClose, backKeys: onClose},
        onEscape: onClose,
        focus: focus,
        child: FocusTraversalGroup(
          child: Padding(
            padding: const EdgeInsets.only(top: Gap.small),
            child: child,
          ),
        ),
      ),
    ),
  );
}
