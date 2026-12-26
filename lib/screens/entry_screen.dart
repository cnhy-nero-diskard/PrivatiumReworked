import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/day.dart';
import '../data/entry.dart';
import '../data/ids.dart';
import '../data/journal.dart';
import '../data/journal_database.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/dates.dart';
import '../widgets/dialogs.dart';
import '../widgets/folder_colors.dart';
import '../widgets/moods.dart';
import '../widgets/private_text_field.dart';
import '../widgets/quit_guard.dart';
import '../widgets/rich_text.dart';
import '../widgets/tag_field.dart';
import 'folders_screen.dart';

/// An entry or a quick note, to read and to write.
class EntryScreen extends StatefulWidget {
  /// For one that is in the journal.
  const EntryScreen.open({
    super.key,
    required this.vault,
    required this.journal,
    required String this.id,
  }) : kind = null;

  /// For a new one. It is in the journal once it says something.
  const EntryScreen.create({
    super.key,
    required this.vault,
    required this.journal,
    required EntryKind this.kind,
  }) : id = null;

  final Vault vault;
  final Journal journal;
  final String? id;
  final EntryKind? kind;

  @override
  State<EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends State<EntryScreen> {
  // Made here and not by the widget, which may be built again at any time.
  late final String _id = widget.id ?? newRecordId();
  late final List<StreamSubscription<Object?>> _lists;
  EntryContent? _content;
  RichTextController? _body;
  List<FolderRow>? _folders;
  List<TagRow>? _tags;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _lists = [
      widget.journal.watchFolders().listen(
        (all) =>
            setState(() => _folders = [for (final item in all) item.folder]),
        onError: _fail,
      ),
      widget.journal.watchTags().listen(
        (all) => setState(() => _tags = [for (final item in all) item.tag]),
        onError: _fail,
      ),
    ];
    if (widget.id == null) {
      final now = DateTime.now();
      _content = EntryContent(
        kind: widget.kind!,
        day: Day.of(now),
        time: ClockTime.of(now),
      );
      _body = RichTextController(EntryBody.empty);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    for (final list in _lists) {
      list.cancel();
    }
    _body?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final content = await widget.journal.readEntry(_id);
      if (!mounted) return;
      setState(() {
        if (content == null) {
          _problem = 'This has been deleted.';
          return;
        }
        // If the text can't be shown, this fails, and there never is a page
        // that could save something else over it.
        _body = RichTextController(content.body);
        _content = content;
      });
    } catch (error, stack) {
      _fail(error, stack);
    }
  }

  void _fail(Object error, StackTrace stack) {
    if (mounted) setState(() => _problem = explain(error, stack));
  }

  @override
  Widget build(BuildContext context) => switch ((
    _content,
    _body,
    _folders,
    _tags,
  )) {
    (final content?, final body?, final folders?, final tags?) => _EntryEditor(
      vault: widget.vault,
      journal: widget.journal,
      id: _id,
      isNew: widget.id == null,
      content: content,
      body: body,
      folders: folders,
      tags: tags,
    ),
    // Empty only for the few milliseconds that reading it all takes.
    _ => Scaffold(
      appBar: AppBar(),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ProblemText(_problem ?? ''),
      ),
    ),
  };
}

/// Where the entry is written.
///
/// There is no button to save. Changes are saved by themselves a moment later,
/// and at once when the page is left, when the app goes to the background and
/// when the journal locks.
class _EntryEditor extends StatefulWidget {
  const _EntryEditor({
    required this.vault,
    required this.journal,
    required this.id,
    required this.isNew,
    required this.content,
    required this.body,
    required this.folders,
    required this.tags,
  });

  final Vault vault;
  final Journal journal;
  final String id;

  /// Whether the journal doesn't have it yet.
  final bool isNew;

  /// What it said when the page was opened.
  final EntryContent content;

  /// The text of [content], as it is being edited.
  final RichTextController body;

  /// All there are to choose from.
  final List<FolderRow> folders;
  final List<TagRow> tags;

  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor>
    with ActionState, QuitGuard {
  /// How long a change may wait, so that writing isn't one save per letter.
  static const _pause = Duration(seconds: 2);

  /// What is on the page, except for the title and the text.
  late EntryContent _rest = widget.content;

  /// The names of the tags that were made here, by their id. The journal gets
  /// them together with the entry, so that leaving can't come in between.
  final _newTags = <String, String>{};
  late final _title = TextEditingController(text: widget.content.title);
  late String _lastTitle = _title.text;
  final _bodyFocus = FocusNode();
  final _scroll = ScrollController();
  final _bodyKey = GlobalKey();

  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<Object?> _bodyChanges;

  /// What the journal has, the way this page writes it.
  EntryContent? _stored;
  Timer? _saveSoon;
  int _writes = 0;
  bool _unsaved = false;
  bool _deleted = false;

  /// Whether it is being asked if the last changes may be lost.
  bool _asking = false;

  bool get _isNote => _rest.kind == EntryKind.quickNote;

  /// Whether this is a device to tap on.
  bool get _touch => switch (Theme.of(context).platform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  /// What the journal should have: what is on the page now, or nothing. A new
  /// entry is only in there while it says something.
  EntryContent? get _wanted {
    final content = _rest.copyWith(title: _title.text, body: widget.body.body);
    return _deleted || widget.isNew && content.isBlank ? null : content;
  }

  @override
  void initState() {
    super.initState();
    if (!widget.isNew) _stored = _wanted;
    _title.addListener(() {
      // It also calls when only the cursor moves.
      if (_title.text == _lastTitle) return;
      _lastTitle = _title.text;
      _changed();
    });
    _bodyChanges = widget.body.changes.listen((_) => _changed());
    _lifecycle = AppLifecycleListener(onInactive: _save);
    widget.vault.addListener(_onVaultChange);
  }

  @override
  void dispose() {
    widget.vault.removeListener(_onVaultChange);
    _lifecycle.dispose();
    _saveSoon?.cancel();
    _bodyChanges.cancel();
    _title.dispose();
    _bodyFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The vault tells this before it closes the file, which then waits for what
  /// is being saved.
  void _onVaultChange() {
    if (widget.vault.status != VaultStatus.unlocked) _save();
  }

  void _change(EntryContent content) {
    setState(() => _rest = content);
    _changed();
  }

  void _changed() {
    _saveSoon ??= Timer(_pause, _save);
    if (!_unsaved) setState(() => _unsaved = true);
  }

  /// Saves what is on the page. It starts right away, before anything else gets
  /// a turn.
  Future<void> _save() async {
    _saveSoon?.cancel();
    _saveSoon = null;
    final wanted = _wanted;
    // During another write, what the journal has is about to change.
    if (_writes > 0 || wanted != _stored) {
      await attempt(() => _write(wanted).timeout(patience));
    }
    // More may have been typed in the meantime. That has a timer of its own.
    if (mounted) setState(() => _unsaved = _wanted != _stored);
  }

  Future<void> _write(EntryContent? content) async {
    _writes++;
    try {
      await (content == null
          ? widget.journal.deleteEntry(widget.id)
          : widget.journal.saveEntry(widget.id, content, newTags: _newTags));
      _stored = content;
    } finally {
      _writes--;
    }
  }

  /// Saves everything. If that fails, asks whether to give up on it. Returns
  /// whether the page can go.
  Future<bool> _finish() async {
    // Again if more was typed while it was being saved.
    do {
      await _save();
    } while (mounted && _unsaved && problem == null);
    if (!mounted || !_unsaved) return true;
    if (_asking) return false;
    _asking = true;
    final sure = await confirm(
      context,
      title: 'Leave without saving?',
      text: '$problem\n\nIf you leave now, your last changes are lost.',
      yes: 'Leave',
      no: 'Stay',
    );
    _asking = false;
    return sure;
  }

  @override
  Future<bool> canQuit() => _finish();

  Future<void> _leave() async {
    if (await _finish()) _close();
  }

  void _close() {
    if (mounted && isOnTop(context)) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final sure = await confirm(
      context,
      title: _isNote ? 'Delete this note?' : 'Delete this entry?',
      text: "It can't be brought back.",
      yes: 'Delete',
    );
    if (!sure) return;
    await run(() async {
      _deleted = true;
      try {
        await _write(null);
      } catch (_) {
        _deleted = false;
        rethrow;
      }
      _close();
    });
  }

  Future<void> _pickDay() async {
    final now = _rest.day.toDateTime();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now.isBefore(DateTime(1900)) ? now : DateTime(1900),
      lastDate: now.isAfter(DateTime(2200)) ? now : DateTime(2200),
    );
    if (picked == null || !mounted) return;
    _change(_rest.copyWith(day: Day.of(picked)));
  }

  Future<void> _pickTime() async {
    final now = _rest.time ?? ClockTime.of(DateTime.now());
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now.hour, minute: now.minute),
      initialEntryMode: _touch
          ? TimePickerEntryMode.dial
          : TimePickerEntryMode.input,
    );
    if (picked == null || !mounted) return;
    final time = ClockTime(picked.hour, picked.minute);
    _change(_rest.copyWith(time: () => time));
  }

  Future<void> _newFolder() async {
    final id = await askForFolder(context, widget.journal);
    if (id == null || !mounted) return;
    _change(_rest.copyWith(folderId: () => id));
  }

  /// The name of every tag, by its id.
  Map<String, String> get _tagNames => {
    ..._newTags,
    for (final tag in widget.tags) tag.id: tag.name,
  };

  void _addTag(String name) {
    final known = _tagNames.entries.where((tag) => tag.value == name);
    final id = known.firstOrNull?.key ?? newRecordId();
    if (known.isEmpty) _newTags[id] = name;
    _change(_rest.copyWith(tagIds: [..._rest.tagIds, id]));
  }

  void _removeTag(String id) => _change(
    _rest.copyWith(tagIds: [..._rest.tagIds.where((each) => each != id)]),
  );

  /// Puts the cursor at the end of the text, for a tap below it.
  void _writeOn(TapUpDetails tap) {
    final body = _bodyKey.currentContext!.findRenderObject()! as RenderBox;
    final end = body.size.height;
    if (body.globalToLocal(tap.globalPosition).dy < end) return;
    widget.body.moveCursorToEnd();
    _bodyFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    // A quick note only has the one line, unless it came with more.
    final showBody = !_isNote || widget.content.body != EntryBody.empty;
    final toolbar = RichTextToolbar(controller: widget.body);
    return PopScope(
      canPop: !_unsaved,
      onPopInvokedWithResult: (popped, _) {
        if (popped) {
          // For what was typed after canPop was last looked at.
          _save();
        } else {
          _leave();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNote ? 'Quick note' : 'Entry'),
          actions: [
            Text(switch ((_unsaved, problem, _stored)) {
              (true, null, _) => 'Saving…',
              (true, _, _) => 'Not saved',
              (false, _, _?) => 'Saved',
              (false, _, null) => '',
            }, style: Theme.of(context).textTheme.labelMedium),
            if (_isNote)
              IconButton(
                tooltip: 'Turn into an entry',
                icon: const Icon(Icons.article_outlined),
                onPressed: () => _change(_rest.copyWith(kind: EntryKind.entry)),
              ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              // A new entry that says nothing isn't there to delete.
              onPressed: busy || _stored == null && !_unsaved ? null : _delete,
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // Next to the keyboard, or where a computer has its toolbars.
              if (showBody && !_touch) toolbar,
              Expanded(child: _page(context, showBody: showBody)),
              if (showBody && _touch) toolbar,
            ],
          ),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, {required bool showBody}) => LayoutBuilder(
    builder: (context, space) => SingleChildScrollView(
      controller: _scroll,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: showBody ? _writeOn : null,
        child: Container(
          alignment: Alignment.topCenter,
          constraints: BoxConstraints(minHeight: space.maxHeight),
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (problem case final problem?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: ProblemText(problem),
                  ),
                PrivateTextField(
                  controller: _title,
                  label: _isNote ? "What's on your mind?" : 'Title',
                  words: true,
                  plain: true,
                  style: Theme.of(context).textTheme.headlineSmall,
                  // Opening an entry to read it shouldn't open the keyboard.
                  autofocus: widget.isNew,
                  onDone: showBody ? _bodyFocus.requestFocus : _leave,
                ),
                const SizedBox(height: 8),
                _details(context),
                MoodPicker(
                  mood: _rest.mood,
                  onChanged: (mood) =>
                      _change(_rest.copyWith(mood: () => mood)),
                ),
                _tags(),
                if (showBody)
                  RichTextEditor(
                    key: _bodyKey,
                    controller: widget.body,
                    focusNode: _bodyFocus,
                    scrollController: _scroll,
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _tags() {
    final names = _tagNames;
    final shown = [..._rest.tagIds.where(names.containsKey)];
    return TagField(
      names: [for (final id in shown) names[id]!],
      known: [...names.values],
      onAdd: _addTag,
      onRemove: (place) => _removeTag(shown[place]),
    );
  }

  /// The day, the time and the folder.
  Widget _details(BuildContext context) {
    final folder = widget.folders
        .where((folder) => folder.id == _rest.folderId)
        .firstOrNull;
    return Wrap(
      spacing: 8,
      children: [
        ActionChip(
          tooltip: 'Change the date',
          avatar: const Icon(Icons.calendar_today_outlined),
          label: Text(dayText(context, _rest.day)),
          onPressed: _pickDay,
        ),
        if (_rest.time case final time?)
          InputChip(
            tooltip: 'Change the time',
            avatar: const Icon(Icons.schedule),
            label: Text(timeText(context, time)),
            onPressed: _pickTime,
            deleteButtonTooltipMessage: 'Remove the time',
            onDeleted: () => _change(_rest.copyWith(time: () => null)),
          )
        else
          ActionChip(
            avatar: const Icon(Icons.schedule),
            label: const Text('Add a time'),
            onPressed: _pickTime,
          ),
        MenuAnchor(
          menuChildren: [
            MenuItemButton(
              leadingIcon: const Icon(Icons.folder_off_outlined),
              onPressed: () => _change(_rest.copyWith(folderId: () => null)),
              child: const Text('No folder'),
            ),
            for (final each in widget.folders)
              MenuItemButton(
                leadingIcon: FolderIcon(each.color),
                onPressed: () =>
                    _change(_rest.copyWith(folderId: () => each.id)),
                child: Text(each.name),
              ),
            MenuItemButton(
              leadingIcon: const Icon(Icons.create_new_folder_outlined),
              onPressed: _newFolder,
              child: const Text('New folder…'),
            ),
          ],
          builder: (context, menu, _) => ActionChip(
            tooltip: 'Change the folder',
            avatar: folder == null
                ? const Icon(Icons.folder_outlined)
                : FolderIcon(folder.color),
            label: Text(folder?.name ?? 'No folder'),
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          ),
        ),
      ],
    );
  }
}
