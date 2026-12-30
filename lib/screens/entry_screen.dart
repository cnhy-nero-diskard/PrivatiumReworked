import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/day.dart';
import '../data/entry.dart';
import '../data/entry_draft.dart';
import '../data/ids.dart';
import '../data/journal.dart';
import '../data/journal_database.dart';
import '../vault/drafts.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/dates.dart';
import '../widgets/dialogs.dart';
import '../widgets/folder_colors.dart';
import '../widgets/journal_theme.dart';
import '../widgets/moods.dart';
import '../widgets/page_keys.dart';
import '../widgets/private_text_field.dart';
import '../widgets/quit_guard.dart';
import '../widgets/rich_text.dart';
import '../widgets/tag_field.dart';
import 'folders_screen.dart';

/// The place of an entry that is next to the list, or instead of it, and not on a
/// page of its own.
@immutable
class EntryPane {
  const EntryPane({required this.isAlone, required this.onClose});

  /// Whether the list has made way for it.
  final bool isAlone;

  /// Called for the button at its top, and once it is deleted. Whoever has the
  /// pane then takes it away, after [EntryScreenState.leave].
  final VoidCallback onClose;
}

/// An entry or a quick note, to read and to write.
class EntryScreen extends StatefulWidget {
  /// For one that is in the journal.
  const EntryScreen.open({
    super.key,
    required this.vault,
    required this.journal,
    required String this.id,
    this.pane,
  }) : kind = null;

  /// For a new one. It is in the journal once it says something.
  const EntryScreen.create({
    super.key,
    required this.vault,
    required this.journal,
    required EntryKind this.kind,
    this.id,
    this.pane,
  });

  final Vault vault;
  final Journal journal;

  /// For a new one, this is only there if someone has to know it before.
  final String? id;

  /// Only for a new one.
  final EntryKind? kind;
  final EntryPane? pane;

  @override
  State<EntryScreen> createState() => EntryScreenState();
}

class EntryScreenState extends State<EntryScreen> {
  // Made here and not by the widget, which may be built again at any time.
  late final String _id = widget.id ?? newRecordId();
  late final List<StreamSubscription<Object?>> _lists;
  EntryContent? _content;
  String? _stamp;
  RichTextController? _body;

  /// How often what is on the page has been put there from the journal.
  int _times = 0;
  List<FolderRow>? _folders;
  List<TagRow>? _tags;
  String? _problem;

  /// Another one each time, as another page takes the place of the one before.
  var _editor = GlobalKey<_EntryEditorState>();

  /// Saves everything, and says whether this may go. If something can't be saved,
  /// that is for the reader to say.
  Future<bool> leave() async => await _editor.currentState?.leave() ?? true;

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
    if (widget.kind case final kind?) {
      final now = DateTime.now();
      _content = EntryContent(
        kind: kind,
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
      final version = await widget.journal.readEntry(_id);
      if (mounted) _show(version);
    } catch (error, stack) {
      _fail(error, stack);
    }
  }

  /// Starts the page over with what the journal says.
  void _show(EntryVersion? version) {
    // If the text can't be shown, this fails, and there never is a page that
    // could save something else over it.
    final body = version == null
        ? null
        : RichTextController(version.content.body);
    if (_body case final old?) {
      // The page still uses it until it has been drawn again.
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    setState(() {
      _times++;
      _editor = GlobalKey();
      _body = body;
      _content = version?.content;
      _stamp = version?.stamp;
      _problem = version == null ? 'This has been deleted.' : null;
    });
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
      key: _editor,
      vault: widget.vault,
      journal: widget.journal,
      id: _id,
      // If this was drawn again, another device has changed it.
      isNew: widget.kind != null && _times == 0,
      pane: widget.pane,
      content: content,
      stamp: _stamp,
      body: body,
      folders: folders,
      tags: tags,
      onChangedElsewhere: (version) {
        try {
          _show(version);
        } catch (error, stack) {
          _fail(error, stack);
        }
      },
    ),
    // Empty only for the few milliseconds that reading it all takes.
    _ => Scaffold(
      appBar: _bar(widget.pane),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ProblemText(_problem ?? ''),
      ),
    ),
  };
}

/// What is at the top. In a pane, there is no page before it to go back to.
AppBar _bar(EntryPane? pane, {Widget? title, List<Widget>? actions}) => AppBar(
  leading: pane == null
      ? null
      : IconButton(
          tooltip: pane.isAlone ? 'Back' : 'Close',
          icon: Icon(pane.isAlone ? Icons.arrow_back : Icons.close),
          onPressed: pane.onClose,
        ),
  title: title,
  actions: actions,
);

/// Where the entry is written.
///
/// There is no button to save. Changes are saved by themselves a moment later,
/// and at once when the page is left, when the app goes to the background and
/// when the journal locks.
class _EntryEditor extends StatefulWidget {
  const _EntryEditor({
    super.key,
    required this.vault,
    required this.journal,
    required this.id,
    required this.isNew,
    required this.pane,
    required this.content,
    required this.stamp,
    required this.body,
    required this.folders,
    required this.tags,
    required this.onChangedElsewhere,
  });

  final Vault vault;
  final Journal journal;
  final String id;

  /// Whether the journal doesn't have it yet.
  final bool isNew;
  final EntryPane? pane;

  /// What it said when the page was opened, and the stamp of that version.
  final EntryContent content;
  final String? stamp;

  /// The text of [content], as it is being edited.
  final RichTextController body;

  /// All there are to choose from.
  final List<FolderRow> folders;
  final List<TagRow> tags;

  /// Called with what another device has made of the entry, or with null if it
  /// was deleted there. That is only while nobody is changing it here.
  final void Function(EntryVersion? version) onChangedElsewhere;

  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor>
    with ActionState, QuitGuard
    implements DraftPage {
  /// How long a change may wait, so that writing isn't one save per letter.
  static const _pause = Duration(seconds: 2);

  /// What is on the page, except for the title and the text.
  late EntryContent _rest = widget.content;

  /// The names of the tags that were made here, by their id. The journal gets
  /// them together with the entry, so that leaving can't come in between.
  final _newTags = <String, String>{};
  late final _title = TextEditingController(text: widget.content.title);
  late String _lastTitle;
  final _bodyFocus = FocusNode();
  final _scroll = ScrollController();
  final _bodyKey = GlobalKey();

  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<Object?> _bodyChanges;
  late final StreamSubscription<Object?> _versions;

  /// What the journal has, the way this page writes it, and its stamp.
  EntryContent? _stored;
  late String? _stamp = widget.stamp;
  Timer? _saveSoon;
  int _writes = 0;
  bool _unsaved = false;
  bool _deleted = false;

  /// Whether it is being asked if the entry should be deleted. That is about what
  /// is on the page, so nothing else takes its place meanwhile.
  bool _askingToDelete = false;

  bool get _isNote => _rest.kind == EntryKind.quickNote;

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
    _lastTitle = _title.text;
    _title.addListener(() {
      // It also calls when only the cursor moves.
      if (_title.text == _lastTitle) return;
      _lastTitle = _title.text;
      _changed();
    });
    _bodyChanges = widget.body.changes.listen((_) => _changed());
    _versions = widget.journal
        .watchStamp(widget.id)
        .listen((_) => _follow(), onError: (_, _) {});
    _lifecycle = AppLifecycleListener(onInactive: _save);
    widget.vault
      ..addListener(_onVaultChange)
      ..addPage(this);
  }

  @override
  void dispose() {
    widget.vault
      ..removeListener(_onVaultChange)
      ..removePage(this);
    _lifecycle.dispose();
    _saveSoon?.cancel();
    _bodyChanges.cancel();
    _versions.cancel();
    _title.dispose();
    _bodyFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Map<String, Object?>? get draft {
    final wanted = _wanted;
    // What is being saved right now may still fail.
    if (_writes == 0 && wanted == _stored) return null;
    return EntryDraft(
      id: widget.id,
      content: wanted,
      newTags: _newTags,
      madeFrom: _stamp,
    ).toJson();
  }

  Future<bool>? _lastSave;

  @override
  Future<bool> get lastSave => _lastSave ?? Future.value(false);

  /// The vault tells this before it closes the file, which then waits for what
  /// is being saved.
  void _onVaultChange() {
    if (widget.vault.status != VaultStatus.unlocked) {
      _lastSave ??= _saveAndClose();
    }
  }

  /// Like [_save], for when the page is about to go. It says whether everything
  /// is in the journal, and takes as long as that needs.
  Future<bool> _saveAndClose() async {
    _saveSoon?.cancel();
    _saveSoon = null;
    final wanted = _wanted;
    if (_writes == 0 && wanted == _stored) return true;
    try {
      await _write(wanted);
      return true;
    } catch (error, stack) {
      // Without its message, which can quote the entry.
      debugPrint('${error.runtimeType}\n$stack');
      return false;
    }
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
    await _follow();
  }

  Future<void> _write(EntryContent? content) async {
    _writes++;
    try {
      _stamp = content == null
          ? await widget.journal.deleteEntry(widget.id, madeFrom: _stamp)
          : await widget.journal.saveEntry(
              widget.id,
              content,
              newTags: _newTags,
              madeFrom: _stamp,
            );
      _stored = content;
    } finally {
      _writes--;
    }
  }

  /// Shows what another device has made of the entry, if it has changed. If
  /// something is being changed here too, that goes on, and saving it keeps what
  /// the other one says as a copy.
  Future<void> _follow() async {
    bool isBusy() =>
        !mounted || _askingToDelete || _writes > 0 || _wanted != _stored;
    if (isBusy()) return;
    final EntryVersion? version;
    try {
      version = await widget.journal.readEntry(widget.id);
    } catch (_) {
      return; // Such as when it locks. What is on the page is still right.
    }
    // If it isn't there, that is news only if this page hasn't deleted it.
    final isNews = version == null ? _stored != null : version.stamp != _stamp;
    if (!isBusy() && isNews) widget.onChangedElsewhere(version);
  }

  @override
  Future<String?> saveNow() async {
    // Again if more was typed while it was being saved.
    do {
      await _save();
    } while (mounted && _unsaved && problem == null);
    return mounted && _unsaved ? problem : null;
  }

  /// Going on right now, however often it is asked for meanwhile.
  Future<bool>? _leaving;

  /// Whether this may go. It may once everything is saved, or if someone gives up
  /// on what can't be.
  Future<bool> leave() =>
      _leaving ??= _finish().whenComplete(() => _leaving = null);

  Future<bool> _finish() async {
    final problem = await saveNow();
    if (problem == null || !mounted) return true;
    return confirm(
      context,
      title: 'Leave without saving?',
      text: '$problem\n\nIf you leave now, your last changes are lost.',
      yes: 'Leave',
      isDestructive: true,
      no: 'Stay',
    );
  }

  Future<void> _goBack() async {
    if (widget.pane case final pane?) return pane.onClose();
    if (await leave()) _close();
  }

  void _close() {
    if (!mounted) return;
    if (widget.pane case final pane?) return pane.onClose();
    if (isOnTop(context)) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    _askingToDelete = true;
    final sure = await confirm(
      context,
      title: _isNote ? 'Delete this note?' : 'Delete this entry?',
      text: "It can't be brought back.",
      yes: 'Delete',
      isDestructive: true,
    );
    _askingToDelete = false;
    if (!mounted) return;
    if (!sure) return _follow();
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
    final day = await pickDay(context, day: _rest.day);
    if (day == null || !mounted) return;
    _change(_rest.copyWith(day: day));
  }

  Future<void> _pickTime() async {
    final now = _rest.time ?? ClockTime.of(DateTime.now());
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now.hour, minute: now.minute),
      initialEntryMode: isTouch(context)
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
    final page = Scaffold(
      appBar: _bar(
        widget.pane,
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
            if (showBody && !isTouch(context)) toolbar,
            Expanded(child: _page(context, showBody: showBody)),
            if (showBody && isTouch(context)) toolbar,
          ],
        ),
      ),
    );
    // It isn't a page to go back from.
    if (widget.pane != null) return page;
    return PopScope(
      canPop: !_unsaved,
      onPopInvokedWithResult: (popped, _) {
        if (popped) {
          // For what was typed after canPop was last looked at.
          _save();
        } else {
          _goBack();
        }
      },
      child: page,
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
            constraints: const BoxConstraints(maxWidth: PageWidth.reading),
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
                  style: _isNote
                      ? Theme.of(context).textTheme.titleLarge
                      : JournalStyle.of(context).title,
                  // Opening an entry to read it shouldn't open the keyboard.
                  autofocus: widget.isNew,
                  onDone: showBody ? _bodyFocus.requestFocus : _goBack,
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
                    isNote: _isNote,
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
