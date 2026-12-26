import 'package:material_ui/material_ui.dart';

import 'action_state.dart';
import 'folder_colors.dart';
import 'private_text_field.dart';

/// Whether the page or dialog around [context] is the one on top. After it was
/// closed it is still there for a moment, moving out of sight, and closing it
/// again would close the one below it.
bool isOnTop(BuildContext context) => ModalRoute.of(context)!.isCurrent;

/// Asks whether to go ahead. Returns false if it is closed any other way.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? text,
  required String yes,
  String no = 'Cancel',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: text == null ? null : Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(no),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

/// Asks for the name of a folder or tag, and for a folder's [color] as well. It
/// stays open until [onSave] works out.
class NameDialog extends StatefulWidget {
  const NameDialog({
    super.key,
    required this.title,
    this.name = '',
    this.color,
    required this.onSave,
  });

  final String title;
  final String name;
  final int? color;
  final Future<void> Function(String name, int? color) onSave;

  @override
  State<NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<NameDialog> with ActionState {
  late final _name = TextEditingController(text: widget.name);
  late int? _color = widget.color;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() => run(() async {
    if (_name.text.trim().isEmpty) return;
    await widget.onSave(_name.text, _color);
    if (mounted && isOnTop(context)) Navigator.of(context).pop();
  });

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: SizedBox(
      width: 320,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          PrivateTextField(
            controller: _name,
            label: 'Name',
            words: true,
            // Tags are mostly written without one.
            capitals: widget.color != null,
            autofocus: true,
            problem: problem,
            onDone: _save,
          ),
          if (_color case final color?)
            FolderColorPicker(
              color: color,
              onChanged: (color) => setState(() => _color = color),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      ListenableBuilder(
        listenable: _name,
        builder: (context, _) => TextButton(
          onPressed: _name.text.trim().isEmpty ? null : _save,
          child: const Text('Save'),
        ),
      ),
    ],
  );
}
