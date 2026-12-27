import 'package:material_ui/material_ui.dart';

import 'page_keys.dart';

/// What the journal has to be saved and hidden for.
enum Goal { lock, quit }

/// Someone wants to lock or quit. There is a new one each time they press the
/// keys for it.
class Leaving {
  Leaving(this.goal, {this.problem});

  final Goal goal;

  /// Why something couldn't be saved. If this is set, it is up to them.
  final String? problem;
}

/// Goes around every page, and takes their place from the moment that someone
/// presses the keys to lock or quit. What is open is saved behind it. If that
/// fails, this asks what to do, and still shows nothing of the journal.
class LockCover extends StatefulWidget {
  const LockCover({
    super.key,
    required this.leaving,
    required this.onStay,
    required this.onLeave,
    required this.child,
  });

  /// Null while the pages can be seen.
  final Leaving? leaving;
  final VoidCallback onStay;
  final ValueChanged<Goal> onLeave;
  final Widget child;

  @override
  State<LockCover> createState() => _LockCoverState();
}

class _LockCoverState extends State<LockCover> {
  final _focus = FocusScopeNode();

  @override
  void didUpdateWidget(LockCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.leaving != null) return;
    // Once it is there. When it is gone, the pages get the focus back.
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeFocus());
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// While the pages are hidden, or what is typed would still go there.
  void _takeFocus() {
    if (mounted && widget.leaving != null) _focus.requestFocus();
  }

  Widget? _question(Leaving leaving) {
    final problem = leaving.problem;
    if (problem == null) return null;
    final (title, now, button) = switch (leaving.goal) {
      Goal.lock => ('Lock without saving?', 'lock', 'Lock'),
      Goal.quit => ('Quit without saving?', 'quit', 'Quit'),
    };
    return AlertDialog(
      title: Text(title),
      content: Text('$problem\n\nIf you $now now, your last changes are lost.'),
      actions: [
        TextButton(onPressed: widget.onStay, child: const Text('Stay')),
        TextButton(
          onPressed: () => widget.onLeave(leaving.goal),
          child: Text(button),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final leaving = widget.leaving;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: leaving != null,
          child: FocusScope(
            // Something may still open there, and want it.
            onFocusChange: (hasFocus) {
              if (hasFocus) _takeFocus();
            },
            child: widget.child,
          ),
        ),
        if (leaving != null)
          PageKeys(
            keys: const {},
            onEscape: leaving.problem == null ? () {} : widget.onStay,
            focus: _focus,
            child: Material(child: _question(leaving)),
          ),
      ],
    );
  }
}
