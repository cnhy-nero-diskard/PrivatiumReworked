import 'package:material_ui/material_ui.dart';

import 'page_keys.dart';

/// What the journal has to be saved and hidden for.
enum Goal { lock, quit }

/// Someone pressed the keys to lock or quit, and what is open has to be saved
/// first.
class Leaving {
  Leaving(this.goal, {this.problem});

  /// What they pressed last.
  Goal goal;

  /// Why something couldn't be saved. If this is set, it is up to them.
  String? problem;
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
  final _pages = FocusScopeNode();
  final _cover = FocusScopeNode();

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_keepFocus);
  }

  @override
  void didUpdateWidget(LockCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leaving == null) return;
    // Once the cover is there. When it is gone, the pages get the focus back.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cover.requestFocus();
    });
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_keepFocus);
    _pages.dispose();
    _cover.dispose();
    super.dispose();
  }

  /// Something may still open or close on the pages, and get the focus. Then what
  /// is typed would go where nobody can see it.
  void _keepFocus() {
    if (widget.leaving != null && _pages.hasFocus) _cover.requestFocus();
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
          child: FocusScope(node: _pages, child: widget.child),
        ),
        if (leaving != null)
          PageKeys(
            keys: const {},
            onEscape: leaving.problem == null ? () {} : widget.onStay,
            focus: _cover,
            child: Material(child: _question(leaving)),
          ),
      ],
    );
  }
}
