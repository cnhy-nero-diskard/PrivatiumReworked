import 'package:material_ui/material_ui.dart';

/// The only kind of text field in the app. It asks the keyboard not to learn
/// from what is typed, and is closed to autofill, so that no password manager
/// or keyboard maker is offered a copy.
///
/// Everything typed so far is a password or a recovery code, so suggestions and
/// corrections are off as well.
class PrivateTextField extends StatelessWidget {
  const PrivateTextField({
    super.key,
    required this.controller,
    required this.label,
    this.helper,
    this.obscure = false,
    this.suffix,
    this.lines = 1,
    this.autofocus = false,
    this.onDone,
  });

  final TextEditingController controller;
  final String label;
  final String? helper;
  final bool obscure;
  final Widget? suffix;
  final int lines;
  final bool autofocus;

  /// Called on Enter. Without it, Enter moves on to the next field.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enableIMEPersonalizedLearning: false,
    autofillHints: null,
    enableSuggestions: false,
    autocorrect: false,
    obscureText: obscure,
    minLines: lines,
    maxLines: lines,
    autofocus: autofocus,
    // Without this, Enter in a field of several lines would start a new line.
    keyboardType: TextInputType.text,
    textInputAction: onDone == null
        ? TextInputAction.next
        : TextInputAction.done,
    // Not onSubmitted, which takes the cursor out of the field. Whoever
    // mistyped a password wants to go on typing.
    onEditingComplete: onDone,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 3,
      suffixIcon: suffix,
      alignLabelWithHint: lines > 1,
      border: const OutlineInputBorder(),
    ),
  );
}

/// A [PrivateTextField] that hides its text until the eye button is pressed.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.helper,
    this.autofocus = false,
    this.onDone,
  });

  final TextEditingController controller;
  final String label;
  final String? helper;
  final bool autofocus;
  final VoidCallback? onDone;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  /// Skipped by Tab and Enter, which should go on to the next field.
  final _eyeFocus = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _eyeFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PrivateTextField(
    controller: widget.controller,
    label: widget.label,
    helper: widget.helper,
    autofocus: widget.autofocus,
    onDone: widget.onDone,
    obscure: _hidden,
    suffix: IconButton(
      focusNode: _eyeFocus,
      tooltip: _hidden ? 'Show password' : 'Hide password',
      icon: Icon(
        _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      ),
      onPressed: () => setState(() => _hidden = !_hidden),
    ),
  );
}
