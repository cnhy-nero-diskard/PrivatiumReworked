import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance/appearance_settings.dart';
import '../data/columns.dart';
import '../data/day.dart';
import '../data/entry_browser.dart';
import '../data/entry_draft.dart';
import '../data/entry_filter.dart';
import '../data/ids.dart';
import '../data/journal.dart';
import '../data/journal_calendar.dart';
import '../data/journal_database.dart';
import '../sync/sync.dart';
import '../updates/updater.dart';
import '../vault/drafts.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/biometrics.dart';
import '../widgets/calendar_bar.dart';
import '../widgets/dates.dart';
import '../widgets/dialogs.dart';
import '../widgets/empty_message.dart';
import '../widgets/entry_list.dart';
import '../widgets/filter_panel.dart';
import '../widgets/journal_theme.dart';
import '../widgets/kept.dart';
import '../widgets/named_list.dart';
import '../widgets/notice_card.dart';
import '../widgets/page_keys.dart';
import '../widgets/private_text_field.dart';
import '../widgets/progress.dart';
import '../widgets/row_focus.dart';
import '../widgets/sync_status.dart';
import '../widgets/update_status.dart';
import 'change_password_screen.dart';
import 'entry_screen.dart';
import 'folders_screen.dart';
import 'note_in_front.dart';
import 'settings_screen.dart';
import 'shortcuts_screen.dart';
import 'sync_screen.dart';
import 'tags_screen.dart';
import 'turn_on_biometrics_screen.dart';
import 'update_screen.dart';

/// The open journal: its entries by month, with a search and filters to find
/// them again.
///
/// On a device to tap on, all there is to press is at the bottom, where a thumb
/// gets to. Elsewhere the filters are next to the list, and there are keys for
/// everything.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.vault,
    required this.sync,
    required this.updater,
    required this.appearance,
    required this.onLock,
  });

  final Vault vault;
  final Sync sync;
  final Updater updater;
  final AppearanceSettings appearance;
  final VoidCallback onLock;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _journal = Journal(widget.vault.database);
  late final _browser = EntryBrowser(_journal);
  late final _calendar = JournalCalendar(_journal, _browser);

  /// What is in view: all that gets through the filter, or one day of that.
  EntryResults get _results => _calendar.results ?? _browser;
  late final _changes = Listenable.merge([_browser, _calendar]);
  final _all = ListPlace();
  final _oneDay = ListPlace();
  ListPlace get _place => _calendar.day == null ? _all : _oneDay;
  final _words = TextEditingController();
  final _wordsFocus = FocusNode();
  late final _pageFocus = FocusScopeNode(onKeyEvent: _onKey);
  final _scaffold = GlobalKey<ScaffoldState>();

  /// Whether the search is where the buttons were, on a device to tap on.
  /// Elsewhere there is always room for it.
  bool _searching = false;

  Vault get _vault => widget.vault;
  Sync get _sync => widget.sync;
  Updater get _updater => widget.updater;

  @override
  void initState() {
    super.initState();
    _words.addListener(
      () => _browser.filter = _browser.filter.copyWith(words: _words.text),
    );
    unawaited(_recoverDrafts());
  }

  /// How it went with what wasn't saved when the journal locked.
  RecoveredDrafts? _drafts;
  bool _isRecovering = false;

  /// Saves what couldn't be saved when the journal locked. Someone has to know
  /// if that was so, as they may have seen it fail, or may not have.
  Future<void> _recoverDrafts() async {
    if (_isRecovering) return;
    setState(() => _isRecovering = true);
    RecoveredDrafts? drafts;
    try {
      drafts = await _vault.recoverDrafts(
        (draft) => EntryDraft.fromJson(draft).saveIn(_journal),
      );
    } catch (error, stack) {
      // The files can't be read right now. They are still there.
      debugPrint('${error.runtimeType}\n$stack');
      drafts = (saved: 0, lost: 0, failure: error, isOnlyInMemory: false);
    }
    if (!mounted) return;
    // What was lost before this try still is, until someone has seen it.
    final lost = _drafts?.lost ?? 0;
    if (lost > 0) {
      drafts = (
        saved: drafts?.saved ?? 0,
        lost: lost + (drafts?.lost ?? 0),
        failure: drafts?.failure,
        isOnlyInMemory: drafts?.isOnlyInMemory ?? false,
      );
    }
    setState(() {
      _isRecovering = false;
      _drafts = drafts;
    });
  }

  /// Someone has seen one of the notices about [_drafts]. The others stay, above
  /// all what still isn't saved.
  void _closeDrafts({bool saved = false, bool lost = false}) => setState(() {
    final drafts = _drafts!;
    _drafts = (
      saved: saved ? 0 : drafts.saved,
      lost: lost ? 0 : drafts.lost,
      failure: drafts.failure,
      isOnlyInMemory: drafts.isOnlyInMemory,
    );
  });

  @override
  void dispose() {
    _calendar.dispose();
    _browser.dispose();
    _words.dispose();
    _wordsFocus.dispose();
    _all.dispose();
    _oneDay.dispose();
    _opened?.focus.dispose();
    _note?.focus.dispose();
    _pageFocus.dispose();
    super.dispose();
  }

  void _open(Widget page) {
    _hideKeyboard();
    openPage(context, page);
  }

  /// The entry that is next to the list, or instead of it in a narrow window. On
  /// a phone, an entry has a page of its own.
  OpenEntry? _opened;

  /// The new quick note that is in front of all this, and what had the focus
  /// before. On a phone, that is a sheet.
  OpenEntry? _note;
  FocusNode? _beforeNote;

  /// Whether everything has made way for the entry.
  bool _isFocusMode = false;

  /// Counts what was asked for, so that only the last of it happens.
  int _turn = 0;

  Widget _screen(OpenEntry entry, EntryPlace? place) => EntryScreen(
    entry: entry,
    vault: _vault,
    journal: _journal,
    onLock: widget.onLock,
    // Everywhere else there is a button for it in view.
    onNewNote: switch (place) {
      null || EntryPane(isAlone: true) => () => _create(EntryKind.quickNote),
      _ => null,
    },
    place: place,
  );

  void _create(EntryKind kind) {
    final entry = OpenEntry(newRecordId(), kind: kind);
    if (kind == EntryKind.quickNote) {
      isTouch(context) ? _showNote(entry) : _openNote(entry);
    } else {
      isTouch(context) ? _open(_screen(entry, null)) : _replaceOpened(entry);
    }
  }

  void _openEntry(EntryListItem item) {
    final entry = OpenEntry(item.id);
    if (isTouch(context)) {
      // Some notes from another app have more than the thought.
      final isShort =
          item.kind == EntryKind.quickNote && item.excerpt.trim().isEmpty;
      isShort ? _showNote(entry) : _open(_screen(entry, null));
    } else if (_opened case final opened? when opened.id == item.id) {
      _turn++;
      opened.focus.requestFocus();
    } else {
      _replaceOpened(entry);
    }
  }

  /// Shows a quick note in a sheet.
  void _showNote(OpenEntry note) {
    _hideKeyboard();
    showNoteSheet(context, note: note, build: (place) => _screen(note, place));
  }

  /// Opens [note] in front of what is there. That stays as it is.
  void _openNote(OpenEntry note) {
    if (_note case final open?) return open.focus.requestFocus();
    _scaffold.currentState?.closeDrawer();
    _beforeNote = primaryFocus;
    setState(() => _note = note);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _note == note) note.focus.requestFocus();
    });
  }

  /// Takes the quick note away once it is saved, and goes back to where someone
  /// was. It says whether it is gone: if it can't be saved, it can stay.
  Future<bool> _closeNote({bool goesBack = true}) async {
    final note = _note;
    if (note == null) return true;
    final mayGo = await note.page.currentState?.leave() ?? true;
    if (!mounted || !mayGo) return false;
    // It may have become an entry in the meantime.
    if (_note != note) return _note == null;
    final before = _beforeNote;
    setState(() => _note = _beforeNote = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      note.focus.dispose();
      if (!mounted || !goesBack) return;
      if (before?.context?.mounted ?? false) {
        before!.requestFocus();
      } else {
        (_opened?.focus ?? _pageFocus).requestFocus();
      }
    });
    return true;
  }

  /// Has the quick note take the place of the entry that is open, and become one
  /// itself. If that can't be saved, the note stays where it is.
  Future<void> _turnIntoEntry() async {
    final turn = ++_turn;
    final note = _note;
    final opened = _opened;
    if (note == null) return;
    final mayGo = await opened?.page.currentState?.leave() ?? true;
    if (!mounted || !mayGo || turn != _turn || _note != note) return;
    setState(() {
      _opened = note;
      _note = _beforeNote = null;
    });
    note.page.currentState!.turnIntoEntry();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => opened?.focus.dispose(),
    );
  }

  /// Opens [next], or nothing, in the place of what is open. That is saved first,
  /// and stays if someone says so. It says whether [next] is there now. If that is
  /// nothing, the focus goes back [toList].
  Future<bool> _replaceOpened(OpenEntry? next, {bool toList = true}) async {
    final turn = ++_turn;
    final opened = _opened;
    // The drawer is in front of the entry that is about to open.
    if (next != null) _scaffold.currentState?.closeDrawer();
    final isNoteGone = await _closeNote(goesBack: false);
    final mayGo =
        isNoteGone && (await opened?.page.currentState?.leave() ?? true);
    if (!mounted || !mayGo || turn != _turn) {
      next?.focus.dispose();
      // It may have been in the note until now.
      if (mounted && isNoteGone && turn == _turn) {
        _opened?.focus.requestFocus();
      }
      return false;
    }
    setState(() {
      _opened = next;
      if (next == null) _isFocusMode = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Its page has used it until now, and that of the next only does now.
      opened?.focus.dispose();
      if (!mounted || _opened != next) return;
      if (next != null) return next.focus.requestFocus();
      if (opened != null && toList) _place.focusRow(opened.id);
    });
    return true;
  }

  Future<bool> _closeOpened() => _replaceOpened(null);

  /// Whether the filter drawer is in front of what is behind it. The
  /// Scaffold is asked, so this is also true while it is still opening or
  /// closing.
  bool get _isDrawerOpen => _scaffold.currentState?.isDrawerOpen ?? false;

  /// Closes the filter drawer if it is in front, and says whether it was.
  /// What is in front goes first, so ⌘[ (and Escape, if it gets here) does
  /// that and nothing else, rather than acting on what is behind it.
  bool _closeDrawerIfOpen() {
    if (!_isDrawerOpen) return false;
    _scaffold.currentState?.closeDrawer();
    return true;
  }

  /// Focus mode is the first to go, and then the entry.
  void _leaveOpened() {
    if (_closeDrawerIfOpen()) return;
    _isFocusMode ? _setFocusMode(false) : _closeOpened();
  }

  /// Leaves a day, unless the filter drawer is in front of it.
  void _leaveDay() {
    if (_closeDrawerIfOpen()) return;
    _calendar.leaveDay();
  }

  /// Closes the calendar over the list, unless the filter drawer is in front.
  void _closeCalendar() {
    if (_closeDrawerIfOpen()) return;
    _calendar.close();
  }

  void _setFocusMode(bool isOn) => setState(() => _isFocusMode = isOn);

  void _openFolders() => _open(FoldersScreen(journal: _journal));
  void _openTags() => _open(TagsScreen(journal: _journal));
  void _openSettings() => _open(
    SettingsScreen(
      vault: _vault,
      sync: _sync,
      updater: _updater,
      appearance: widget.appearance,
    ),
  );
  void _openSync() =>
      _open(SyncScreen(vault: _vault, sync: _sync, updater: _updater));
  void _openShortcuts() {
    // There is nothing to press them on.
    if (!isTouch(context)) _open(const ShortcutsScreen());
  }

  void _openUpdate() => _open(UpdateScreen(updater: _updater));

  /// Before something else comes to the front. Or it would be back, in front of
  /// what was found, as soon as that is closed.
  void _hideKeyboard() {
    if (isTouch(context)) _wordsFocus.unfocus();
  }

  Future<void> _search() async {
    if (isTouch(context)) setState(() => _searching = true);
    _scaffold.currentState?.closeDrawer();
    final hadFront = _note != null || _isFocusMode;
    if (!await _closeNote(goesBack: false) || !mounted) return;
    if (_isFocusMode) _setFocusMode(false);
    final isHidden = _opened != null && _panes!.list == 0;
    if (isHidden && !await _replaceOpened(null, toList: false)) return;
    if (hadFront || isHidden) {
      // Nothing in the list can have the focus until it is there again.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    _wordsFocus.requestFocus();
    // To type something else right away.
    _words.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _words.text.length,
    );
  }

  void _stopSearching() {
    _words.clear();
    _wordsFocus.unfocus();
    if (_searching) setState(() => _searching = false);
  }

  /// Shows everything there is.
  void _clear() {
    _calendar.leaveDay();
    _words.clear();
    _browser.filter = const EntryFilter();
  }

  void _clearFilters() => _browser.filter = _browser.filter.onlyWords;

  void _findDay(Day day) => _calendar.show(weekOf(context, day));

  /// What the list goes back to from a day.
  String get _allResults =>
      _browser.filter.isEmpty ? 'Back to all entries' : 'Back to results';

  /// Leaves what is on top of the list: first the search that is being typed, then
  /// a day and its calendar, and at last the entry next to it.
  void _goBack() {
    // The Scaffold closes an open drawer itself on Escape, and this is the
    // same guard in case Escape reaches here instead: the drawer is in front.
    if (_closeDrawerIfOpen()) return;
    if (_isFocusMode) {
      _setFocusMode(false);
    } else if (_words.text.isNotEmpty || _searching || _wordsFocus.hasFocus) {
      _stopSearching();
    } else if (_calendar.day != null) {
      _calendar.leaveDay();
    } else if (_calendar.week != null) {
      _calendar.close();
    } else if (_opened != null) {
      _closeOpened();
    }
  }

  /// Goes from the search to what it found.
  void _goToList() =>
      isTouch(context) ? _wordsFocus.unfocus() : RowFocus.enter(_place.focus);

  late final _lineDown = _LineDownAction(_goToList);

  /// While nothing has the focus, the arrow down starts with the list.
  KeyEventResult _onKey(FocusNode page, KeyEvent event) {
    if (!page.hasPrimaryFocus ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    RowFocus.enter(_place.focus);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) => PrimaryScrollController(
      // For the keys that scroll a page, whatever has the focus.
      controller: _place.scroll,
      child: _page(context),
    ),
  );

  Widget _page(BuildContext context) => PageKeys(
    keys: {
      searchKeys: _search,
      entryKeys: () => _create(EntryKind.entry),
      noteKeys: () => _create(EntryKind.quickNote),
      settingsKeys: _openSettings,
      syncKeys: _sync.sync,
      shortcutsKeys: _openShortcuts,
      if (_opened != null)
        backKeys: _leaveOpened
      else if (_calendar.day != null)
        backKeys: _leaveDay
      else
        backKeys: _closeCalendar,
    },
    onEscape: _goBack,
    focus: _pageFocus,
    child: isTouch(context) ? _forTouch(context) : _forPointer(context),
  );

  // For a device to tap on

  Widget _forTouch(BuildContext context) => PopScope(
    canPop: !_searching && _calendar.week == null && _calendar.day == null,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _goBack();
    },
    child: Scaffold(
      // Only there for the color of the status bar, which is that of the name of
      // the month below it.
      appBar: AppBar(
        toolbarHeight: 0,
        backgroundColor: Theme.of(context).colorScheme.surface,
      ),
      body: LayoutBuilder(
        builder: (context, space) => Column(
          children: [
            Expanded(
              // Next to a camera in the screen of a phone that lies on its side.
              child: SafeArea(
                top: false,
                bottom: false,
                child: _timeline(title: _title),
              ),
            ),
            // Not a bar of the Scaffold, which stays behind the keyboard.
            Material(
              color: Theme.of(context).colorScheme.surfaceContainer,
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    // The keyboard leaves no room for it on a phone that lies
                    // on its side.
                    if (_hasSummary && space.maxHeight > 240) _summary,
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(children: _searching ? _searchBar : _buttons),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// Has the button to sync next to it. There is no room for that at the bottom,
  /// where pulling the list down does the same.
  late final Widget _title = Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
    child: ListenableBuilder(
      listenable: _sync,
      builder: (context, _) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Privatium',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                if (_sync.isOn) Text(syncStatus(context, _sync)),
              ],
            ),
          ),
          if (_sync.isOn)
            IconButton(
              tooltip: 'Sync',
              icon: SyncIcon(_sync),
              onPressed: _sync.isRunning ? null : _sync.sync,
            ),
        ],
      ),
    ),
  );

  /// What is used most is the closest to the thumb.
  List<Widget> get _buttons => [
    IconButton(
      tooltip: 'Settings',
      icon: const Icon(Icons.settings_outlined),
      onPressed: _openSettings,
    ),
    IconButton(
      tooltip: 'Lock',
      icon: const Icon(Icons.lock_outline),
      onPressed: widget.onLock,
    ),
    _filterButton(_showFilters),
    IconButton(
      tooltip: 'Search',
      icon: const Icon(Icons.search),
      onPressed: _search,
    ),
    const Spacer(),
    IconButton(
      tooltip: 'New quick note',
      style: _noteButton(context),
      icon: const Icon(Icons.sticky_note_2_outlined),
      onPressed: () => _create(EntryKind.quickNote),
    ),
    const SizedBox(width: Gap.small),
    FloatingActionButton(
      heroTag: null,
      tooltip: 'New entry',
      elevation: 0,
      backgroundColor: Theme.of(context).colorScheme.primary,
      foregroundColor: Theme.of(context).colorScheme.onPrimary,
      onPressed: () => _create(EntryKind.entry),
      child: const Icon(Icons.edit_outlined),
    ),
  ];

  List<Widget> get _searchBar => [
    IconButton(
      tooltip: 'Close search',
      icon: const Icon(Icons.arrow_back),
      onPressed: _stopSearching,
    ),
    Expanded(child: _searchField),
    _filterButton(_showFilters),
  ];

  Future<void> _showFilters() {
    _hideKeyboard();
    return showSheet<void>(
      context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Not above what scrolls. On a phone that lies on its side,
                    // there is little enough room for that.
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gap.small),
                      child: Semantics(
                        container: true,
                        header: true,
                        child: Text(
                          'Filters',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    ),
                    _filters,
                  ],
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: ListenableBuilder(
                listenable: _changes,
                // Below each other when the text is large.
                builder: (context, _) => Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: _browser.filter.count == 0
                          ? null
                          : _clearFilters,
                      child: const Text('Clear filters'),
                    ),
                    FilledButton(
                      onPressed: Navigator.of(context).pop,
                      child: Text(_showEntriesLabel),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // For a pointer and a keyboard

  /// Where everything is right now.
  _Panes? _panes;

  /// Whether to have the filters next to the list, if there is room for them.
  bool _wantsSidebar = true;

  Widget _forPointer(BuildContext context) => LayoutBuilder(
    builder: (context, window) {
      final opened = _opened;
      final panes = _panes = _Panes.of(
        context,
        window.maxWidth,
        hasEntry: opened != null,
        wantsSidebar: _wantsSidebar,
      );
      // What is hidden keeps the width that it would have, so that it is still
      // the same when it comes back.
      final listWidth = panes.list == 0 ? panes.rest : panes.list;
      final hasDrawer = !panes.hasRoomForSidebar && !_isFocusMode;
      if (!hasDrawer && _isDrawerOpen) {
        // The drawer is making way for the sidebar, or for focus mode, so it
        // counts as closed from here on. It can't just be left out: the
        // Scaffold would still count it as open then (and closeDrawer would
        // do nothing), and it would be back as soon as there is room again.
        // So its place is kept, empty and without a scrim, until it is shut.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scaffold.currentState?.closeDrawer();
        });
      }
      return Scaffold(
        key: _scaffold,
        drawerScrimColor: hasDrawer ? null : Colors.transparent,
        drawerBarrierDismissible: hasDrawer,
        drawerEnableOpenDragGesture: hasDrawer,
        drawer: hasDrawer
            ? Drawer(child: _sidebar(context, isInDrawer: true))
            : const SizedBox.shrink(),
        body: SafeArea(
          // All of them stay the same while the window changes.
          child: Stack(
            children: [
              if (panes.sidebar > 0)
                Positioned(
                  key: const ValueKey('sidebar'),
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: panes.sidebar,
                  child: Kept(
                    isShown: !_isFocusMode,
                    child: _sidebar(context, isInDrawer: false),
                  ),
                ),
              Positioned(
                key: const ValueKey('list'),
                left: panes.sidebar,
                top: 0,
                bottom: 0,
                width: listWidth,
                child: Kept(
                  isShown: panes.list > 0 && !_isFocusMode,
                  child: _listPane(context, panes, listWidth),
                ),
              ),
              if (opened != null)
                Positioned(
                  key: ObjectKey(opened),
                  // What it covers stays as it is.
                  left: _isFocusMode ? 0 : panes.sidebar + panes.list,
                  top: 0,
                  bottom: 0,
                  right: 0,
                  child: _entryPane(context, opened, isAlone: panes.list == 0),
                ),
              if (_note case final note?)
                Positioned.fill(
                  key: const ValueKey('note'),
                  child: NotePopover(
                    right: panes.list == 0 || _isFocusMode
                        ? null
                        : panes.sidebar + panes.list - Gap.small,
                    onClose: _closeNote,
                    focus: note.focus
                      ..traversalEdgeBehavior =
                          TraversalEdgeBehavior.closedLoop,
                    child: _screen(
                      note,
                      NoteInFront(
                        onClose: _closeNote,
                        onTurnIntoEntry: _turnIntoEntry,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _entryPane(
    BuildContext context,
    OpenEntry opened, {
    required bool isAlone,
  }) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      border: isAlone || _isFocusMode
          ? null
          : BorderDirectional(
              start: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
    ),
    child: PageKeys(
      // Above the pane's focus scope, so these also work before the cursor
      // is in a field. What they are for is the entry's to say.
      keys: {
        backKeys: _leaveOpened,
        focusKeys: () => opened.page.currentState?.toggleFocusMode(),
        doneKeys: () => opened.page.currentState?.finishNote(),
      },
      onEscape: _leaveOpened,
      // Tab goes on to the list from here.
      focus: opened.focus
        ..traversalEdgeBehavior = TraversalEdgeBehavior.parentScope,
      // The keys that scroll a page are for the list, unless this has the focus.
      child: PrimaryScrollController.none(
        child: FocusTraversalGroup(
          child: _screen(
            opened,
            EntryPane(
              isAlone: isAlone,
              isFocusMode: _isFocusMode,
              onFocusMode: _setFocusMode,
              onClose: _closeOpened,
            ),
          ),
        ),
      ),
    ),
  );

  /// The search, the buttons to write, and the list below them.
  Widget _listPane(BuildContext context, _Panes panes, double width) {
    const newEntry = Icon(Icons.edit_outlined);
    final colors = Theme.of(context).colorScheme;
    // Next to an entry, there is just enough room.
    final isTight = width < 480;
    return FocusTraversalGroup(
      child: Column(
        children: [
          InList(
            child: Padding(
              padding: isTight
                  ? const EdgeInsets.all(Gap.small)
                  : const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                spacing: isTight ? Gap.tiny : Gap.small,
                children: [
                  if (!panes.hasRoomForSidebar)
                    _filterButton(() => _scaffold.currentState!.openDrawer())
                  else if (!_wantsSidebar)
                    _filterButton(
                      () => setState(() => _wantsSidebar = true),
                      name: 'Show sidebar',
                      icon: Icons.view_sidebar_outlined,
                    ),
                  Expanded(child: _searchField),
                  // Counts as part of the text of an entry, so that the cursor is
                  // still in there after the note.
                  TextFieldTapRegion(
                    child: IconButton(
                      tooltip: withKeys(context, 'New quick note', noteKeys),
                      style: _noteButton(context),
                      icon: const Icon(Icons.sticky_note_2_outlined),
                      onPressed: () => _create(EntryKind.quickNote),
                    ),
                  ),
                  if (isTight)
                    IconButton(
                      // Its own, or it has no name for a screen reader.
                      tooltip: withKeys(context, 'New entry', entryKeys),
                      style: IconButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary,
                      ),
                      icon: newEntry,
                      onPressed: () => _create(EntryKind.entry),
                    )
                  else
                    Tooltip(
                      message: withKeys(context, 'New entry', entryKeys),
                      child: FilledButton.icon(
                        icon: newEntry,
                        label: const Text('New entry'),
                        onPressed: () => _create(EntryKind.entry),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_hasSummary) InList(child: _summary),
          Expanded(child: _timeline()),
        ],
      ),
    );
  }

  Widget _sidebar(BuildContext context, {required bool isInDrawer}) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    // Tab goes through all of this before what is next to it.
    child: FocusTraversalGroup(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Gap.medium,
              Gap.small,
              Gap.small,
              0,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    container: true,
                    header: true,
                    child: Text(
                      'Privatium',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                ),
                if (isInDrawer)
                  // Where the other one is, so that nothing jumps.
                  const SizedBox(height: kMinInteractiveDimension)
                else
                  IconButton(
                    tooltip: 'Hide sidebar',
                    icon: const Icon(Icons.view_sidebar_outlined),
                    onPressed: () => setState(() => _wantsSidebar = false),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              // Also through what is scrolled away, before what is below.
              child: FocusTraversalGroup(child: _filters),
            ),
          ),
          const Divider(height: 1),
          ListenableBuilder(
            listenable: _sync,
            builder: (context, _) => _sync.isOn
                ? Tooltip(
                    message: withKeys(context, 'Sync', syncKeys),
                    child: ListTile(
                      leading: SyncIcon(_sync),
                      title: const Text('Sync'),
                      subtitle: Text(syncStatus(context, _sync)),
                      onTap: _sync.isRunning ? null : _sync.sync,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          Tooltip(
            message: withKeys(context, 'Lock', lockKeys),
            child: ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('Lock'),
              onTap: widget.onLock,
            ),
          ),
          Tooltip(
            message: withKeys(context, 'Settings', settingsKeys),
            child: ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: const Text('Settings'),
              trailing: IconButton(
                tooltip: withKeys(context, 'Keyboard shortcuts', shortcutsKeys),
                icon: const Icon(Icons.keyboard_outlined),
                onPressed: _openShortcuts,
              ),
              onTap: _openSettings,
            ),
          ),
        ],
      ),
    ),
  );

  // For both

  /// Always the same one, which knows by itself when it has to change.
  late final Widget _filters = FilterPanel(
    browser: _browser,
    onFolders: _openFolders,
    onTags: _openTags,
  );

  bool get _hasSummary => !_browser.filter.isEmpty || _calendar.day != null;

  int? get _resultsTotal {
    final results = _results;
    final months = results.months;
    if (months == null || (results.failure != null && months.isEmpty)) {
      return null;
    }
    return results.total;
  }

  String get _showEntriesLabel {
    final total = _resultsTotal;
    return total == null
        ? 'Show entries'
        : 'Show ${numberOfEntries(total, _browser.filter.kind)}';
  }

  Widget get _summary => FilterSummary(
    browser: _browser,
    total: _resultsTotal,
    onClear: _clearFilters,
  );

  /// On the paper of a note, as they are in the list.
  ButtonStyle _noteButton(BuildContext context) => IconButton.styleFrom(
    backgroundColor: JournalStyle.of(context).note,
    foregroundColor: JournalStyle.of(context).noteEdge,
  );

  /// What is behind it is on, even if nobody sees that.
  Widget _filterButton(
    VoidCallback onPressed, {
    String name = 'Filter',
    IconData icon = Icons.filter_list,
  }) {
    final count = _browser.filter.count;
    return IconButton(
      tooltip: name,
      icon: Semantics(
        // Or a screen reader would only say the number.
        label: count > 0 ? '$name, $count on' : null,
        excludeSemantics: true,
        // The icon doesn't get larger with the text, so the number shouldn't
        // either.
        child: MediaQuery.withNoTextScaling(
          child: Badge.count(
            count: count,
            isLabelVisible: count > 0,
            child: Icon(icon),
          ),
        ),
      ),
      onPressed: onPressed,
    );
  }

  Widget get _searchField => Actions(
    actions: {ExtendSelectionVerticallyToAdjacentLineIntent: _lineDown},
    child: ListenableBuilder(
      listenable: _words,
      builder: (context, _) => PrivateTextField.search(
        controller: _words,
        focusNode: _wordsFocus,
        label: withKeys(context, 'Search', searchKeys),
        suffix: _words.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close),
                onPressed: _words.clear,
              ),
        onDone: _goToList,
      ),
    ),
  );

  /// The list, below the calendar if that is open. While someone looks at one
  /// day, the list with all of them waits behind it, just as it was.
  Widget _timeline({Widget? title}) => LayoutBuilder(
    builder: (context, space) => Column(
      children: [
        if (_calendar.week != null || _calendar.day != null)
          ConstrainedBox(
            // Also in a very small window, half of it is for the list.
            constraints: BoxConstraints(maxHeight: space.maxHeight / 2),
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                children: [
                  // Not while the keyboard takes nearly all of the screen.
                  if (_calendar.week != null && space.maxHeight > 160)
                    CalendarBar(calendar: _calendar, onClose: _calendar.close),
                  if (_calendar.day case final day?)
                    DayHeading(
                      // Each day comes into view.
                      key: ValueKey(day),
                      day: day,
                      back: _allResults,
                      onBack: _calendar.leaveDay,
                    ),
                ],
              ),
            ),
          ),
        Expanded(
          // The same one with and without a calendar above it.
          key: const ValueKey('list'),
          child: Stack(
            children: [
              Kept(
                isShown: _calendar.day == null,
                child: RefreshIndicator(
                  onRefresh: _sync.sync,
                  notificationPredicate: (scroll) =>
                      isTouch(context) &&
                      _sync.isOn &&
                      defaultScrollNotificationPredicate(scroll),
                  child: _list(title: title),
                ),
              ),
              if (_calendar.day case final day?)
                EntryList(
                  // Every day starts at its top.
                  key: ObjectKey(_calendar.results),
                  results: _calendar.results!,
                  place: _oneDay,
                  onOpen: _openEntry,
                  onFindDay: null,
                  openId: _opened?.id,
                  empty: _nothingOn(day),
                  above: [_urgentNotices],
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _nothingOn(Day day) => EmptyMessage(
    icon: const Icon(Icons.event_busy_outlined),
    title: 'Nothing on ${shortDayText(context, day)}',
    text: _browser.filter.isEmpty
        ? 'No entry and no quick note is about that day.'
        : 'Nothing of that day gets through the search and the filters.',
  );

  /// What to say when the list has nothing in it.
  Widget get _empty => _browser.shown.isEmpty
      ? ListenableBuilder(listenable: _sync, builder: (_, _) => _emptyJournal)
      : EmptyMessage(
          icon: const Icon(Icons.search_off),
          title: 'Nothing found.',
          actions: [
            // Without any words, that would be the same.
            if (_browser.filter.count > 0 && _browser.filter.words.isNotEmpty)
              FilledButton.tonal(
                onPressed: _clearFilters,
                child: const Text('Clear filters'),
              ),
            TextButton(onPressed: _clear, child: const Text('Show everything')),
          ],
        );

  /// The journal may be empty, or not have come from another device yet.
  Widget get _emptyJournal {
    if (_sync.lastDone == null && _sync.isRunning) {
      return EmptyMessage(
        icon: const Icon(Icons.cloud_download_outlined),
        title: 'Getting your journal from Google Drive…',
        progress: WorkingBar(
          label: 'Syncing',
          value: switch (_sync.progress) {
            (isSending: false, :final part) => part,
            _ => null,
          },
        ),
      );
    }
    if (_sync.lastDone == null && _sync.isOn) {
      return EmptyMessage(
        icon: const Icon(Icons.cloud_off_outlined),
        title: "Your journal isn't here yet",
        text:
            'What you have written on another device comes with the first sync, '
            "and that hasn't worked so far.",
        actions: [
          FilledButton.tonal(
            onPressed: _sync.sync,
            child: const Text('Sync now'),
          ),
        ],
      );
    }
    return EmptyMessage(
      icon: const Icon(Icons.auto_stories_outlined),
      title: 'Your journal is open, and still empty.',
      text: 'Write about today, or keep a thought in a quick note.',
      actions: [
        FilledButton(
          onPressed: () => _create(EntryKind.entry),
          child: const Text('Write the first entry'),
        ),
      ],
    );
  }

  Widget _list({Widget? title}) => EntryList(
    results: _browser,
    place: _all,
    onOpen: _openEntry,
    onFindDay: _findDay,
    openId: _opened?.id,
    empty: _empty,
    above: [
      if (title != null) _unlessFiltered(title),
      _urgentNotices,
      _unlessFiltered(_notices),
    ],
  );

  /// Not in the way of what someone is looking for.
  Widget _unlessFiltered(Widget child) => SliverVisibility(
    visible: _browser.filter.isEmpty,
    maintainState: true,
    sliver: SliverToBoxAdapter(
      // Tab would still stop at the buttons that are hidden.
      child: ExcludeFocus(
        excluding: !_browser.filter.isEmpty,
        child: InList(child: child),
      ),
    ),
  );

  /// What was written and isn't saved, or is lost. It comes before everything
  /// else, and is there whatever someone is looking for.
  Widget get _urgentNotices => SliverToBoxAdapter(
    child: InList(
      child: _below([
        if (_drafts case final drafts?) ...[
          if (drafts.failure case final failure?)
            NoticeCard.button(
              title: "Your last changes still aren't saved",
              isUrgent: true,
              isWorking: _isRecovering,
              text: [
                ?explain(failure),
                if (drafts.isOnlyInMemory)
                  'Leave the app open until they are, or they are lost.'
                else
                  'They are kept on this device, encrypted, until they are.',
                'Tap to try again.',
              ].join(' '),
              icon: Icons.refresh,
              onTap: _recoverDrafts,
            ),
          if (drafts.lost > 0)
            NoticeCard.button(
              title: 'Some of your last changes are lost',
              isUrgent: true,
              text:
                  "They couldn't be saved when the journal locked, and what "
                  'was kept of them is damaged. Tap to close this.',
              icon: Icons.close,
              onTap: () => _closeDrafts(lost: true),
            ),
        ],
      ]),
    ),
  );

  /// All else there is to know or to do, by how much depends on it: what sync
  /// can't do by itself, then what is new, and then what someone may want to set.
  Widget get _notices => _below([
    ListenableBuilder(
      listenable: _sync,
      // One at a time. The page about sync has them all.
      builder: (context, _) => switch (syncNotices(_sync).firstOrNull) {
        null => const SizedBox.shrink(),
        final notice => NoticeCard.button(
          title: notice.title,
          text: notice.text,
          picture: Icons.sync_problem,
          onTap: isFromNewerVersion(notice.about) && _updater.isEnabled
              ? _openUpdate
              : _openSync,
        ),
      },
    ),
    if (_drafts case RecoveredDrafts(failure: null, saved: > 0))
      NoticeCard.button(
        title: 'Your last changes are saved now',
        text: "They couldn't be when the journal locked. Tap to close this.",
        picture: Icons.check_circle_outline,
        icon: Icons.close,
        onTap: () => _closeDrafts(saved: true),
      ),
    NewsCard(updater: _updater),
    UpdateCard(updater: _updater, onOpen: _openUpdate),
    if (_vault.unlockedWith == UnlockedWith.recoveryCode)
      NoticeCard.button(
        title: 'Forgot your password?',
        text:
            'You used your recovery code. Choose a new password so you '
            "don't need the code next time.",
        picture: Icons.password,
        onTap: () => openPage(
          context,
          ChangePasswordScreen(vault: _vault, forgotten: true),
        ),
      ),
    BiometricOffer(
      vault: _vault,
      onTurnOn: () => openPage(context, TurnOnBiometricsScreen(vault: _vault)),
    ),
  ]);

  static Widget _below(List<Widget> notices) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: notices,
    ),
  );
}

/// Leaves a text field when the cursor should go a line down, usually for the
/// arrow. This doesn't ask for the key itself: the system gets it first, and may
/// need it to choose an accent or a Japanese character.
class _LineDownAction
    extends Action<ExtendSelectionVerticallyToAdjacentLineIntent> {
  _LineDownAction(this.leave);

  final VoidCallback leave;

  @override
  Object? invoke(ExtendSelectionVerticallyToAdjacentLineIntent intent) {
    if (!intent.forward || !intent.collapseSelection) {
      return callingAction?.invoke(intent);
    }
    leave();
    return null;
  }
}

/// How wide everything is in a window: the filters, the list, and an entry in what
/// is left. The filters are the first to make way, and then the list. What isn't
/// there has no width.
class _Panes {
  const _Panes._({
    required this.hasRoomForSidebar,
    required this.sidebar,
    required this.list,
    required this.rest,
  });

  factory _Panes.of(
    BuildContext context,
    double width, {
    required bool hasEntry,
    required bool wantsSidebar,
  }) {
    // Large text needs more room for the same.
    final scale = max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
    final isNarrow = width < 720 * scale;
    final hasRoomForSidebar = hasEntry ? width >= 1100 * scale : !isNarrow;
    final sidebar = hasRoomForSidebar && wantsSidebar ? 280.0 : 0.0;
    final rest = width - sidebar;
    return _Panes._(
      hasRoomForSidebar: hasRoomForSidebar,
      sidebar: sidebar,
      list: !hasEntry
          ? rest
          : isNarrow
          ? 0
          : (rest * 0.42).clamp(320 * scale, 440 * scale),
      rest: rest,
    );
  }

  final bool hasRoomForSidebar;
  final double sidebar;
  final double list;

  /// What there is next to the filters.
  final double rest;
}
