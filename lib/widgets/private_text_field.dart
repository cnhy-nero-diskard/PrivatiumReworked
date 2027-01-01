import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'one_line.dart';
import 'page_keys.dart';

/// The only kind of text field in the app, next to the RichTextEditor. It asks
/// the keyboard not to learn from what is typed, and is closed to autofill, so
/// that no password manager or keyboard maker is offered a copy.
///
/// It is made for a password or a recovery code, so suggestions and corrections
/// are off as well, unless what is typed are [words].
class PrivateTextField extends StatelessWidget {
  const PrivateTextField({
    super.key,
    required this.controller,
    required this.label,
    this.focusNode,
    this.helper,
    this.problem,
    this.obscure = false,
    this.suffix,
    this.lines = 1,
    this.words = false,
    this.capitals = true,
    this.plain = false,
    this.room = 12,
    this.style,
    this.autofocus = false,
    this.onDone,
  }) : search = false;

  /// To search with. The keyboard suggests words, but corrects nothing: names
  /// and the first letters of a word are fine as they are.
  const PrivateTextField.search({
    super.key,
    required this.controller,
    required this.label,
    this.focusNode,
    this.suffix,
    this.autofocus = false,
    this.onDone,
  }) : search = true,
       helper = null,
       problem = null,
       obscure = false,
       lines = 1,
       words = true,
       capitals = false,
       plain = false,
       room = 0,
       style = null;

  final bool search;
  final TextEditingController controller;
  final String label;
  final FocusNode? focusNode;
  final String? helper;

  /// What is wrong with the text, in place of the [helper].
  final String? problem;
  final bool obscure;
  final Widget? suffix;
  final int lines;

  /// Whether this is for ordinary writing, such as a title. It is one line of
  /// text, which goes on below when it doesn't fit.
  final bool words;

  /// Whether the keyboard starts [words] with a capital letter.
  final bool capitals;

  /// Whether to leave out the border, and show the label only while empty.
  final bool plain;

  /// How much there is above and below the words if this is [plain]. A tap there
  /// counts too, so with a line of 24 this is large enough for a finger.
  final double room;
  final TextStyle? style;
  final bool autofocus;

  /// Called on Enter. Without it, Enter moves on to the next field.
  final VoidCallback? onDone;

  bool _endLetter() {
    final TextRange(:isValid, :isCollapsed) = controller.value.composing;
    if (!isValid || isCollapsed) return false;
    controller.clearComposing();
    return true;
  }

  @override
  Widget build(BuildContext context) => EscapeToPage(
    endLetter: _endLetter,
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      enableIMEPersonalizedLearning: false,
      autofillHints: null,
      enableSuggestions: words,
      autocorrect: words && !search,
      textCapitalization: words && capitals
          ? TextCapitalization.sentences
          : TextCapitalization.none,
      inputFormatters: [
        if (words)
          // From pasted text.
          FilteringTextInputFormatter.deny(
            RegExp(r'[\r\n]+'),
            replacementString: ' ',
          ),
      ],
      obscureText: obscure,
      minLines: lines,
      // Never just one for words: Flutter would then take out the end of every
      // pasted line, before it can become a space.
      maxLines: search
          ? 2
          : words
          ? null
          : lines,
      style: style,
      autofocus: autofocus,
      // Without this, Enter in a field of several lines would start a new line.
      keyboardType: TextInputType.text,
      textInputAction: search
          ? TextInputAction.search
          : onDone == null
          ? TextInputAction.next
          : TextInputAction.done,
      // Not onSubmitted, which takes the cursor out of the field. Whoever
      // mistyped a password wants to go on typing.
      onEditingComplete: onDone,
      decoration: search
          ? InputDecoration(
              hintText: label,
              // Large text in a small window would make it twice as high.
              hintMaxLines: 1,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: suffix,
              isDense: true,
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: BorderSide.none,
              ),
            )
          : plain
          ? InputDecoration(
              hintText: label,
              isCollapsed: true,
              contentPadding: EdgeInsets.symmetric(vertical: room),
              border: InputBorder.none,
            )
          : InputDecoration(
              label: OneLine(label),
              helperText: helper,
              helperMaxLines: 3,
              errorText: problem,
              errorMaxLines: 3,
              suffixIcon: suffix,
              alignLabelWithHint: lines > 1,
              border: const OutlineInputBorder(),
            ),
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
