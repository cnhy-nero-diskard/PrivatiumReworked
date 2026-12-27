import 'package:material_ui/material_ui.dart';

import 'page_keys.dart';

/// Takes the place of the whole app from the moment that someone presses the
/// keys to lock it. What is open is saved behind it. If that fails, this asks
/// what to do, and still shows nothing of the journal.
class LockCover extends StatefulWidget {
  const LockCover({
    super.key,
    required this.problem,
    required this.onStay,
    required this.onLock,
  });

  /// Why it couldn't all be saved, once that is known.
  final String? problem;
  final VoidCallback onStay;
  final VoidCallback onLock;

  @override
  State<LockCover> createState() => _LockCoverState();
}

class _LockCoverState extends State<LockCover> {
  final _focus = FocusScopeNode();

  @override
  void initState() {
    super.initState();
    // Or what is typed would still go to the page behind this. It gets the focus
    // back when this is gone.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final problem = widget.problem;
    return PageKeys(
      keys: const {},
      onEscape: problem == null ? () {} : widget.onStay,
      focus: _focus,
      child: Material(
        child: problem == null
            ? null
            : AlertDialog(
                title: const Text('Lock without saving?'),
                content: Text(
                  '$problem\n\nIf you lock now, your last changes are lost.',
                ),
                actions: [
                  TextButton(
                    onPressed: widget.onStay,
                    child: const Text('Stay'),
                  ),
                  TextButton(
                    onPressed: widget.onLock,
                    child: const Text('Lock'),
                  ),
                ],
              ),
      ),
    );
  }
}
