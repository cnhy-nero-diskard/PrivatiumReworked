import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

extension RichTextTester on WidgetTester {
  /// Types at the cursor in the text of an entry, the way a keyboard does.
  Future<void> write(String text) async {
    final editor = state<QuillRawEditorState>(find.byType(QuillRawEditor));
    if (!editor.widget.config.focusNode.hasFocus) {
      await tap(find.byType(QuillEditor));
      await pump();
    }
    final TextEditingValue(text: before, :selection) = editor.textEditingValue;
    testTextInput.updateEditingValue(
      TextEditingValue(
        text: before.replaceRange(selection.start, selection.end, text),
        selection: TextSelection.collapsed(
          offset: selection.start + text.length,
        ),
      ),
    );
    await pump();
  }
}
