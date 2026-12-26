import 'package:material_ui/material_ui.dart';

import 'action_state.dart';
import 'private_text_field.dart';

/// Asks for a new password twice, and first for the current one if [change] is
/// set.
class NewPasswordForm extends StatefulWidget {
  const NewPasswordForm({
    super.key,
    required this.button,
    this.choose,
    this.change,
  }) : assert((choose == null) != (change == null));

  final String button;
  final Future<void> Function(String next)? choose;
  final Future<void> Function({required String current, required String next})?
  change;

  static const minimumLength = 10;

  @override
  State<NewPasswordForm> createState() => _NewPasswordFormState();
}

class _NewPasswordFormState extends State<NewPasswordForm> with ActionState {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeated = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeated.dispose();
    super.dispose();
  }

  void _submit() {
    final next = _next.text;
    if (next.length < NewPasswordForm.minimumLength) {
      setState(
        () => problem =
            'Use at least ${NewPasswordForm.minimumLength} characters.',
      );
    } else if (next != _repeated.text) {
      setState(() => problem = "The two passwords aren't the same.");
    } else {
      run(
        () =>
            widget.choose?.call(next) ??
            widget.change!(current: _current.text, next: next),
      );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Going back wouldn't stop the change, only hide that it was made.
    canPop: !busy,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (widget.change != null)
          PasswordField(
            controller: _current,
            label: 'Current password',
            autofocus: true,
          ),
        PasswordField(
          controller: _next,
          label: 'New password',
          helper:
              'At least ${NewPasswordForm.minimumLength} characters. A few '
              'random words work well.',
          autofocus: widget.change == null,
        ),
        PasswordField(
          controller: _repeated,
          label: 'Repeat new password',
          onDone: _submit,
        ),
        if (problem case final problem?) ProblemText(problem),
        ActionButton(label: widget.button, busy: busy, onPressed: _submit),
      ],
    ),
  );
}
