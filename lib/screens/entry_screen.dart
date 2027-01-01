import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/day.dart';
import '../data/entry.dart';
import '../data/journal.dart';
import '../data/journal_database.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/dialogs.dart';
import '../widgets/entry_details.dart';
import '../widgets/journal_theme.dart';
import '../widgets/page_keys.dart';
import '../widgets/private_text_field.dart';
import '../widgets/quit_guard.dart';
import '../widgets/rich_text.dart';
import '../widgets/save_problem.dart';
import '../widgets/word_count.dart';
import 'entry_session.dart';
import 'folders_screen.dart';

/// The place of an entry or a quick note that isn't on a page of its own.
@immutable
sealed class EntryPlace {
  const EntryPlace({required this.onClose});

  /// Called for the button to close it, and once it is deleted. Whoever has the
  /// place then takes it away, after [EntryScreenState.leave]. Null if it is a
  /// route, which closes by itself.
  final VoidCallback? onClose;
}

/// Next to the list, or instead of it.
final class EntryPane extends EntryPlace {
  const EntryPane({
    required this.isAlone,
    required this.isFocusMode,
    required this.onFocusMode,
    required VoidCallback super.onClose,
  });

  /// Whether the list has made way for it.
  final bool isAlone;

  /// Whether all else has made way for the writing.
  final bool isFocusMode;
  final ValueChanged<bool> onFocusMode;
}

/// In front of whatever someone was doing, which waits behind it. Only for quick
/// notes.
final class NoteInFront extends EntryPlace {
  const NoteInFront({super.onClose, required this.onTurnIntoEntry});

  /// Moves the note to where entries are, and has it become one there with
  /// [EntryScreenState.turnIntoEntry].
  final VoidCallback onTurnIntoEntry;
}

/// An entry with the keys to what it is on the screen, which stays the same while
/// that moves to another place.
class OpenEntry {
  OpenEntry(this.id, {this.kind});

  final String id;

  /// Only for a new one.
  final EntryKind? kind;
  final page = GlobalKey<EntryScreenState>();

  /// Only for one that isn't a route.
  late final focus = FocusScopeNode();
}

/// An entry or a quick note, to read and to write.
class EntryScreen extends StatefulWidget {
  EntryScreen({
    required this.entry,
    required this.vault,
    required this.journal,
    required this.onLock,
    this.onNewNote,
    this.place,
  }) : super(key: entry.page);

  /// One that is in the journal, or a new one. That is in there once it says
  /// something.
  final OpenEntry entry;
  final Vault vault;
  final Journal journal;
  final VoidCallback onLock;

  /// Opens a quick note in front of this. Null if there is another button for it
  /// in view.
  final VoidCallback? onNewNote;

  /// Null for a page of its own.
  final EntryPlace? place;

  @override
  State<EntryScreen> createState() => EntryScreenState();
}

class EntryScreenState extends State<EntryScreen> {
  late final List<StreamSubscription<Object?>> _lists;
  EntryContent? _content;
  String? _stamp;
  RichTextController? _body;

  /// How often what is on the page has been put there from the journal.
  int _times = 0;
  List<FolderRow>? _folders;
  List<TagRow>? _tags;
  String? _problem;

  /// Whether the controls for the date and all that are there.
  bool _hasDetails = false;

  /// Whether all else has made way for the writing, on a page of its own.
  bool _isFocusMode = false;

  /// Another one each time, as another page takes the place of the one before.
  var _editor = GlobalKey<_EntryEditorState>();

  String get _id => widget.entry.id;

  /// Saves everything, and says whether this may go. If something can't be saved,
  /// that is for the reader to say.
  Future<bool> leave() async => await _editor.currentState?.leave() ?? true;

  /// Makes a quick note an entry, with the thought as its title. It is still the
  /// same one, and nothing else about it changes.
  void turnIntoEntry() => _editor.currentState?._turnIntoEntry();

  /// For the keys in the pane, which are above its focus scope and so reach
  /// someone who only reads, with no cursor in a field.
  void toggleFocusMode() => _editor.currentState?._toggleFocusMode();

  /// Finishes a quick note that is in a pane. Whether it is one is for the
  /// editor to say.
  void finishNote() => _editor.currentState?._finishNote();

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
    if (widget.entry.kind case final kind?) {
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
      if (version == null) _isFocusMode = false;
    });
  }

  void _fail(Object error, StackTrace stack) {
    if (mounted) setState(() => _problem = explain(error, stack));
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    if ((_content, _body, _folders, _tags) case (
      final content?,
      final body?,
      final folders?,
      final tags?,
    )) {
      return _EntryEditor(
        key: _editor,
        vault: widget.vault,
        journal: widget.journal,
        id: _id,
        // If this was drawn again, another device has changed it.
        isNew: widget.entry.kind != null && _times == 0,
        place: place,
        content: content,
        stamp: _stamp,
        body: body,
        folders: folders,
        tags: tags,
        hasDetails: _hasDetails,
        onDetails: (isOpen) => setState(() => _hasDetails = isOpen),
        isFocusMode: place is EntryPane ? place.isFocusMode : _isFocusMode,
        onFocusMode: place is EntryPane
            ? place.onFocusMode
            : (isOn) => setState(() => _isFocusMode = isOn),
        onLock: widget.onLock,
        onNewNote: widget.onNewNote,
        onChangedElsewhere: (version) {
          try {
            _show(version);
          } catch (error, stack) {
            _fail(error, stack);
          }
        },
      );
    }
    // Empty only for the few milliseconds that reading it all takes.
    final problem = Padding(
      padding: const EdgeInsets.all(Gap.large),
      child: ProblemText(_problem ?? ''),
    );
    if (place is! NoteInFront) {
      return Scaffold(appBar: _bar(place), body: problem);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        problem,
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: TextButton(
              onPressed: place.onClose ?? Navigator.of(context).pop,
              child: const Text('Close'),
            ),
          ),
      ],
    );
  }
}

/// What is at the top of a page or a pane. In a pane, there is no page before it
/// to go back to.
AppBar _bar(EntryPlace? place, {Widget? title, List<Widget>? actions}) =>
    AppBar(
      leading: switch (place) {
        EntryPane(:final isAlone, :final onClose) => IconButton(
          tooltip: isAlone ? 'Back' : 'Close',
          icon: Icon(isAlone ? Icons.arrow_back : Icons.close),
          onPressed: onClose,
        ),
        _ => null,
      },
      centerTitle: false,
      titleSpacing: 0,
      title: title,
      actions: actions,
    );

/// Where the entry or the note is written. How it looks depends on where it is,
/// and it goes on as it is when that changes.
class _EntryEditor extends StatefulWidget {
  const _EntryEditor({
    super.key,
    required this.vault,
    required this.journal,
    required this.id,
    required this.isNew,
    required this.place,
    required this.content,
    required this.stamp,
    required this.body,
    required this.folders,
    required this.tags,
    required this.hasDetails,
    required this.onDetails,
    required this.isFocusMode,
    required this.onFocusMode,
    required this.onLock,
    required this.onNewNote,
    required this.onChangedElsewhere,
  });

  final Vault vault;
  final Journal journal;
  final String id;
  final bool isNew;
  final EntryPlace? place;
  final EntryContent content;
  final String? stamp;
  final RichTextController body;

  /// All there are to choose from.
  final List<FolderRow> folders;
  final List<TagRow> tags;
  final bool hasDetails;
  final ValueChanged<bool> onDetails;
  final bool isFocusMode;
  final ValueChanged<bool> onFocusMode;
  final VoidCallback onLock;
  final VoidCallback? onNewNote;
  final void Function(EntryVersion? version) onChangedElsewhere;

  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor>
    with ActionState, QuitGuard, EntrySession {
  final _titleFocus = FocusNode();
  final _bodyFocus = FocusNode();
  final _scroll = ScrollController();
  final _bodyKey = GlobalKey();

  @override
  Vault get vault => widget.vault;
  @override
  Journal get journal => widget.journal;
  @override
  String get id => widget.id;
  @override
  bool get isNew => widget.isNew;
  @override
  EntryContent get opened => widget.content;
  @override
  String? get openedStamp => widget.stamp;
  @override
  RichTextController get body => widget.body;
  @override
  Map<String, String> get knownTagNames => tagNames(widget.tags);
  @override
  void showElsewhere(EntryVersion? version) =>
      widget.onChangedElsewhere(version);

  /// A quick note only has the one thought, unless it came with more.
  bool get _hasBody => !isNote || opened.body != EntryBody.empty;
  bool get _isFocusMode => widget.isFocusMode && _hasBody;

  @override
  void dispose() {
    _titleFocus.dispose();
    _bodyFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _goBack() async {
    if (widget.place?.onClose case final onClose?) return onClose();
    if (await leave()) close();
  }

  @override
  void close() {
    if (!mounted) return;
    if (widget.place?.onClose case final onClose?) return onClose();
    if (isOnTop(context)) Navigator.of(context).pop();
  }

  void _turnIntoEntry() {
    if (!isNote) return;
    addTypedTag();
    change((now) => now.copyWith(kind: EntryKind.entry));
    save();
    if (_bodyFocus.hasFocus) return;
    // There is more to say, now that there is a place for it.
    widget.body.moveCursorToEnd();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _bodyFocus.requestFocus();
    });
  }

  void _toggleFocusMode() {
    if (_hasBody) _setFocusMode(!_isFocusMode);
  }

  /// Finishes a quick note, as its Done button does.
  void _finishNote() {
    if (isNote) _goBack();
  }

  /// Hides all but the writing, or brings the rest back. The cursor stays where
  /// it is, and someone who only reads doesn't get one.
  void _setFocusMode(bool isOn) {
    widget.onFocusMode(isOn);
    // The keys are for this now, and not for the list that it may hide.
    final page = FocusScope.of(context);
    if (!page.hasFocus) page.requestFocus();
  }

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
    final place = widget.place;
    final page = place is NoteInFront
        ? _inFront(context, place)
        : CallbackShortcuts(
            bindings: {
              // In a pane these keys are bound above its focus scope, in
              // _entryPane, so that they reach someone who only reads. Here
              // they are for a page of its own.
              if (place == null && _hasBody) focusKeys: _toggleFocusMode,
              if (place == null && isNote) doneKeys: _finishNote,
              noteKeys: ?widget.onNewNote,
            },
            child: _full(context),
          );
    // It isn't a route to go back from.
    if (place?.onClose != null) return page;
    return PopScope(
      canPop: !isUnsaved && !hasTypedTag && !_isFocusMode,
      onPopInvokedWithResult: (popped, _) {
        if (popped) {
          // For what was typed after canPop was last looked at.
          addTypedTag();
          save();
        } else if (_isFocusMode) {
          _setFocusMode(false);
        } else {
          _goBack();
        }
      },
      child: page,
    );
  }

  /// All of it on a page or in a pane.
  Widget _full(BuildContext context) {
    final toolbar = RichTextToolbar(controller: widget.body);
    return Scaffold(
      appBar: _isFocusMode ? _focusBar(context) : _fullBar(context),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, space) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Next to the keyboard, or where a computer has its toolbars.
              if (_hasBody && !_isFocusMode && !isTouch(context)) toolbar,
              ?_problem(space.maxHeight),
              Expanded(key: const ValueKey('page'), child: _page(context)),
              KeyedSubtree(
                key: const ValueKey('about'),
                child: _about(space.maxHeight),
              ),
              if (_hasBody && !_isFocusMode && isTouch(context))
                // Someone who reads has no use for it.
                ListenableBuilder(
                  listenable: _bodyFocus,
                  builder: (context, _) =>
                      _bodyFocus.hasFocus ? toolbar : const SizedBox.shrink(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// All about the entry that isn't its words, below them: the date and all that,
  /// and how long it is. The page is [height] high, without the keyboard.
  Widget _about(double height) => ListenableBuilder(
    listenable: Listenable.merge([_titleFocus, _bodyFocus]),
    builder: (context, _) {
      final text = MediaQuery.textScalerOf(context);
      // What is wrong takes up to a third.
      final room = problem == null ? height : height * 2 / 3;
      final isTight = room < text.scale(240);
      // With a keyboard on the screen, most likely.
      final isTyping =
          isTouch(context) && (_titleFocus.hasFocus || _bodyFocus.hasFocus);
      // Such as on a phone that lies on its side. There, the words need all there
      // is above the keyboard.
      final isHidden = _isFocusMode || isTight && isTyping;
      return ExcludeFocus(
        excluding: isHidden,
        child: Offstage(
          offstage: isHidden,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Divider(height: 1),
              Container(
                constraints: const BoxConstraints(maxWidth: PageWidth.reading),
                padding: const EdgeInsets.symmetric(horizontal: Gap.small),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: room / (isTyping ? 3 : 2),
                      ),
                      child: SingleChildScrollView(
                        child: _details(
                          isAtBottom: true,
                          isShort: isTyping || room < text.scale(480),
                        ),
                      ),
                    ),
                    if (_hasBody && !isTight)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Gap.small,
                          0,
                          Gap.small,
                          Gap.small,
                        ),
                        child: WordCount(controller: widget.body),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  AppBar _fullBar(BuildContext context) => _bar(
    widget.place,
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isNote ? 'Quick note' : 'Entry',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (saveState != SaveState.blank) _saveState(context),
      ],
    ),
    actions: [
      if (widget.onNewNote case final onNewNote?)
        TextFieldTapRegion(
          child: IconButton(
            tooltip: withKeys(context, 'New quick note', noteKeys),
            icon: const Icon(Icons.sticky_note_2_outlined),
            onPressed: onNewNote,
          ),
        ),
      if (_hasBody)
        _focusModeButton(context, 'Focus mode', Icons.fullscreen, isOn: true),
      if (isNote) _turnIntoEntryButton(_turnIntoEntry),
      _deleteButton,
    ],
  );

  /// Only what nobody should have to look for: the way out, whether it is saved,
  /// and the lock.
  AppBar _focusBar(BuildContext context) => AppBar(
    leading: _focusModeButton(
      context,
      'Leave focus mode',
      Icons.fullscreen_exit,
      isOn: false,
    ),
    centerTitle: false,
    titleSpacing: 0,
    title: _saveState(context),
    actions: [
      IconButton(
        tooltip: withKeys(context, 'Lock', lockKeys),
        icon: const Icon(Icons.lock_outline),
        onPressed: widget.onLock,
      ),
    ],
  );

  /// Counts as part of the text, so that using it doesn't end the writing.
  Widget _focusModeButton(
    BuildContext context,
    String name,
    IconData icon, {
    required bool isOn,
  }) => TextFieldTapRegion(
    child: IconButton(
      tooltip: withKeys(context, name, focusKeys),
      icon: Icon(icon),
      onPressed: () => _setFocusMode(isOn),
    ),
  );

  Widget _turnIntoEntryButton(VoidCallback onPressed) => IconButton(
    tooltip: 'Turn into an entry',
    icon: const Icon(Icons.article_outlined),
    onPressed: onPressed,
  );

  Widget get _deleteButton => IconButton(
    tooltip: 'Delete',
    icon: const Icon(Icons.delete_outline),
    onPressed: busy || !isThere ? null : delete,
  );

  Widget _saveState(BuildContext context) {
    final theme = Theme.of(context);
    final state = saveState;
    return Text(
      state.label,
      style: theme.textTheme.labelMedium!.copyWith(
        color: state == SaveState.failed
            ? theme.colorScheme.error
            : theme.colorScheme.onSurfaceVariant,
      ),
    );
  }

  /// What is wrong, if anything is. It never takes more than a third of [height],
  /// as there is little of that above a keyboard.
  Widget? _problem(double height) => switch (problem) {
    null => null,
    final problem => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height / 3),
      child: SaveProblem(problem, onRetry: isUnsaved ? save : null),
    ),
  };

  Widget _page(BuildContext context) => LayoutBuilder(
    builder: (context, space) => SingleChildScrollView(
      controller: _scroll,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        // A screen reader has the text itself for that. This would only be a
        // button without a name, as large as the page.
        excludeFromSemantics: true,
        onTapUp: _hasBody ? _writeOn : null,
        child: Container(
          alignment: Alignment.topCenter,
          constraints: BoxConstraints(minHeight: space.maxHeight),
          // More of it is empty when nothing else is there.
          padding: EdgeInsets.symmetric(
            horizontal: Gap.small,
            vertical: _isFocusMode && space.maxHeight > 480
                ? 2 * Gap.large
                : Gap.small,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: PageWidth.reading),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.small),
                  child: _titleField(
                    label: isNote ? _thought : 'Title',
                    style: isNote
                        ? Theme.of(context).textTheme.titleLarge!
                        : JournalStyle.of(context).title,
                    // A line of it is higher than others.
                    room: Gap.small,
                    onDone: _hasBody ? _bodyFocus.requestFocus : _goBack,
                  ),
                ),
                if (_hasBody)
                  Padding(
                    padding: const EdgeInsets.all(Gap.small),
                    child: _bodyField(),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  static const _thought = "What's on your mind?";

  Widget _titleField({
    required String label,
    required TextStyle style,
    double room = 12,
    required VoidCallback onDone,
  }) => PrivateTextField(
    controller: title,
    focusNode: _titleFocus,
    label: label,
    words: true,
    plain: true,
    room: room,
    style: style,
    // An entry starts with the text, and one that is only opened to read it
    // shouldn't bring up the keyboard.
    autofocus: widget.isNew && isNote,
    onDone: onDone,
  );

  Widget _bodyField() => RichTextEditor(
    key: _bodyKey,
    controller: widget.body,
    focusNode: _bodyFocus,
    scrollController: _scroll,
    isNote: isNote,
    autofocus: widget.isNew && !isNote,
  );

  Widget _details({bool isAtBottom = false, bool isShort = false}) {
    final names = knownTagNames;
    return EntryDetails(
      content: content,
      folders: widget.folders,
      tagNames: names,
      tagText: tagText,
      isOpen: widget.hasDetails,
      onOpen: widget.onDetails,
      onChange: change,
      onAddTag: (name) => addTag(name, names: names),
      onNewFolder: () => askForFolder(context, widget.journal),
      isAtBottom: isAtBottom,
      isShort: isShort,
    );
  }

  /// A quick note in front of something else. It is as high as it has to be, and
  /// the button to finish is always in reach. All of it counts as part of the
  /// text, so that the cursor is still there if the note has to stay.
  Widget _inFront(BuildContext context, NoteInFront place) {
    final theme = Theme.of(context);
    final note = LayoutBuilder(
      builder: (context, space) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.symmetric(horizontal: Gap.small),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: Gap.small),
                      Icon(
                        Icons.sticky_note_2_outlined,
                        color: JournalStyle.of(context).noteEdge,
                      ),
                      const SizedBox(width: Gap.small),
                      Expanded(
                        child: Semantics(
                          container: true,
                          header: true,
                          child: Text(
                            isNote ? 'Quick note' : 'Entry',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ),
                      if (isNote) _turnIntoEntryButton(place.onTurnIntoEntry),
                      _deleteButton,
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.small),
                    child: _titleField(
                      label: _thought,
                      style: theme.textTheme.bodyLarge!,
                      onDone: _goBack,
                    ),
                  ),
                  // Such as what another device has just added to it.
                  if (_hasBody)
                    Padding(
                      padding: const EdgeInsets.all(Gap.small),
                      child: _bodyField(),
                    ),
                  _details(),
                ],
              ),
            ),
          ),
          ?_problem(space.maxHeight),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              spacing: Gap.small,
              children: [
                Expanded(child: _saveState(context)),
                Tooltip(
                  message: withKeys(context, 'Done', doneKeys),
                  child: FilledButton(
                    onPressed: _goBack,
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return TextFieldTapRegion(child: note);
  }
}
