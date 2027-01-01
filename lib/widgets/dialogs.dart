import 'package:material_ui/material_ui.dart';

import 'action_state.dart';
import 'folder_colors.dart';
import 'journal_theme.dart';
import 'page_keys.dart';
import 'private_text_field.dart';

/// Whether the page or dialog around [context] is the one on top. After it was
/// closed it is still there for a moment, moving out of sight, and closing it
/// again would close the one below it.
bool isOnTop(BuildContext context) => ModalRoute.of(context)!.isCurrent;

/// Opens a sheet over the bottom of the page. It can be as high as the screen, for
/// large text, and can be dragged away, unless what is in it says no.
Future<T?> showSheet<T>(
  BuildContext context, {
  Color? color,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: color,
  builder: builder,
);

/// A question with two answers. After [no], everything is as it was.
class Question extends StatelessWidget {
  const Question({
    super.key,
    required this.title,
    this.text,
    required this.yes,
    this.no = 'Cancel',
    this.isDestructive = false,
    required this.onYes,
    required this.onNo,
  });

  final String title;
  final String? text;
  final String yes;
  final String no;

  /// Whether [yes] loses something for good. It has another color then.
  final bool isDestructive;
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(title),
    content: switch (text) {
      null => null,
      final text => Text(text),
    },
    // Or large text would leave no room for the answers.
    scrollable: true,
    actions: [
      TextButton(onPressed: onNo, child: Text(no)),
      TextButton(
        style: isDestructive
            ? TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              )
            : null,
        onPressed: onYes,
        child: Text(yes),
      ),
    ],
  );
}

/// Asks whether to go ahead. Returns false if it is closed any other way.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? text,
  required String yes,
  String no = 'Cancel',
  bool isDestructive = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => Question(
        title: title,
        text: text,
        yes: yes,
        no: no,
        isDestructive: isDestructive,
        onYes: () => Navigator.of(context).pop(true),
        onNo: () => Navigator.of(context).pop(false),
      ),
    ) ??
    false;

/// Asks for the name of a folder or tag, and for a folder's [color] as well. It
/// stays open until [onSave] works out. That is a sheet on a phone, in reach of a
/// thumb, and a dialog on a computer.
Future<void> askForName(
  BuildContext context, {
  required String title,
  String name = '',
  int? color,
  required Future<void> Function(String name, int? color) onSave,
}) {
  final form = _NameForm(
    title: title,
    name: name,
    color: color,
    onSave: onSave,
  );
  return isTouch(context)
      ? showSheet(context, builder: (_) => form)
      : showDialog(context: context, builder: (_) => form);
}

class _NameForm extends StatefulWidget {
  const _NameForm({
    required this.title,
    required this.name,
    required this.color,
    required this.onSave,
  });

  final String title;
  final String name;
  final int? color;
  final Future<void> Function(String name, int? color) onSave;

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> with ActionState {
  late final _name = TextEditingController(text: widget.name);
  late int? _color = widget.color;
  final _field = GlobalKey();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await run(() async {
      if (_name.text.trim().isEmpty) return;
      await widget.onSave(_name.text, _color);
      if (mounted && isOnTop(context)) Navigator.of(context).pop();
    });
    if (!mounted || problem == null) return;
    // Whoever pressed Save may have scrolled past the field to reach it.
    // What went wrong is said there, so bring it back into view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final field = _field.currentContext;
      if (mounted && field != null) Scrollable.ensureVisible(field);
    });
  }

  /// What to fill in, the same everywhere.
  Widget get _fields => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Gap.medium,
    children: [
      PrivateTextField(
        key: _field,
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
  );

  List<Widget> _answers({required bool isSheet}) => [
    TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('Cancel'),
    ),
    ListenableBuilder(
      listenable: _name,
      builder: (context, _) {
        final onPressed = _name.text.trim().isEmpty ? null : _save;
        const label = Text('Save');
        return isSheet
            ? FilledButton(onPressed: onPressed, child: label)
            : TextButton(onPressed: onPressed, child: label);
      },
    ),
  ];

  @override
  Widget build(BuildContext context) =>
      isTouch(context) ? _sheet(context) : _dialog(context);

  Widget _dialog(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: SizedBox(width: 320, child: _fields),
    actions: _answers(isSheet: false),
  );

  Widget _sheet(BuildContext context) => Padding(
    // Above the keyboard.
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      // All of it scrolls, or large text would leave no room for the answers.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.large, 0, Gap.large, Gap.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Gap.medium,
          children: [
            Semantics(
              container: true,
              header: true,
              child: Text(
                widget.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            _fields,
            OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: Gap.small,
              overflowSpacing: Gap.small,
              children: _answers(isSheet: true),
            ),
          ],
        ),
      ),
    ),
  );
}
