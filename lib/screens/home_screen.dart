import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance/appearance_settings.dart';
import '../data/columns.dart';
import '../data/day.dart';
import '../data/entry_browser.dart';
import '../data/entry_draft.dart';
import '../data/entry_filter.dart';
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
import '../widgets/row_focus.dart';
import '../widgets/sync_status.dart';
import '../widgets/update_status.dart';
import 'change_password_screen.dart';
import 'entry_screen.dart';
import 'folders_screen.dart';
import 'settings_screen.dart';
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
    _isRecovering = true;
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
    _isRecovering = false;
    if (mounted) setState(() => _drafts = drafts);
  }

  @override
  void dispose() {
    _calendar.dispose();
    _browser.dispose();
    _words.dispose();
    _wordsFocus.dispose();
    _all.dispose();
    _oneDay.dispose();
    _pageFocus.dispose();
    super.dispose();
  }

  void _open(Widget page) {
    _hideKeyboard();
    openPage(context, page);
  }

  void _create(EntryKind kind) =>
      _open(EntryScreen.create(vault: _vault, journal: _journal, kind: kind));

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
  void _openUpdate() => _open(UpdateScreen(updater: _updater));

  /// Before something else comes to the front. Or it would be back, in front of
  /// what was found, as soon as that is closed.
  void _hideKeyboard() {
    if (isTouch(context)) _wordsFocus.unfocus();
  }

  void _search() {
    if (isTouch(context)) setState(() => _searching = true);
    _scaffold.currentState?.closeDrawer();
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

  /// Leaves what is on top of the list: first the search that is being typed, and
  /// then a day and its calendar.
  void _goBack() {
    if (_words.text.isNotEmpty || _searching || _wordsFocus.hasFocus) {
      _stopSearching();
    } else if (_calendar.day != null) {
      _calendar.leaveDay();
    } else {
      _calendar.close();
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

  final _searchKeys = command(LogicalKeyboardKey.keyF);
  final _entryKeys = command(LogicalKeyboardKey.keyN);
  final _noteKeys = command(LogicalKeyboardKey.keyN, shift: true);
  final _settingsKeys = command(LogicalKeyboardKey.comma);
  final _syncKeys = command(LogicalKeyboardKey.keyR);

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
      _searchKeys: _search,
      _entryKeys: () => _create(EntryKind.entry),
      _noteKeys: () => _create(EntryKind.quickNote),
      _settingsKeys: _openSettings,
      _syncKeys: _sync.sync,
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
      // Only there for the color of the status bar.
      appBar: AppBar(toolbarHeight: 0, scrolledUnderElevation: 0),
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
    // On the paper of a note, as they are in the list.
    IconButton(
      tooltip: 'New quick note',
      style: IconButton.styleFrom(
        backgroundColor: JournalStyle.of(context).note,
        foregroundColor: JournalStyle.of(context).noteEdge,
      ),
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
                      child: Text(
                        'Show ${numberOfEntries(_results.total, _browser.filter.kind)}',
                      ),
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

  Widget _forPointer(BuildContext context) {
    final width = MediaQuery.widthOf(context);
    final hasRoom = width >= 720;
    const newEntry = Icon(Icons.edit_outlined);
    return Scaffold(
      key: _scaffold,
      drawer: hasRoom ? null : Drawer(child: _sidebar(context)),
      body: SafeArea(
        child: Row(
          children: [
            if (hasRoom) SizedBox(width: 280, child: _sidebar(context)),
            Expanded(
              child: Column(
                children: [
                  InList(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Row(
                        spacing: 8,
                        children: [
                          if (!hasRoom)
                            _filterButton(
                              () => _scaffold.currentState!.openDrawer(),
                            ),
                          Expanded(child: _searchField),
                          IconButton(
                            tooltip: withKeys(
                              context,
                              'New quick note',
                              _noteKeys,
                            ),
                            icon: const Icon(Icons.sticky_note_2_outlined),
                            onPressed: () => _create(EntryKind.quickNote),
                          ),
                          Tooltip(
                            message: withKeys(context, 'New entry', _entryKeys),
                            child: width >= 480
                                ? FilledButton.icon(
                                    icon: newEntry,
                                    label: const Text('New entry'),
                                    onPressed: () => _create(EntryKind.entry),
                                  )
                                : IconButton.filled(
                                    icon: newEntry,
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _sidebar(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: _filters,
          ),
        ),
        const Divider(height: 1),
        ListenableBuilder(
          listenable: _sync,
          builder: (context, _) => _sync.isOn
              ? Tooltip(
                  message: withKeys(context, 'Sync', _syncKeys),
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
          message: withKeys(context, 'Settings', _settingsKeys),
          child: ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            onTap: _openSettings,
          ),
        ),
      ],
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

  Widget get _summary => FilterSummary(
    browser: _browser,
    total: _results.total,
    onClear: _clearFilters,
  );

  Widget _filterButton(VoidCallback onPressed) {
    final count = _browser.filter.count;
    return IconButton(
      tooltip: 'Filter',
      icon: Semantics(
        // Or a screen reader would only say the number.
        label: count > 0 ? 'Filter, $count on' : null,
        excludeSemantics: true,
        // The icon doesn't get larger with the text, so the number shouldn't
        // either.
        child: MediaQuery.withNoTextScaling(
          child: Badge.count(
            count: count,
            isLabelVisible: count > 0,
            child: const Icon(Icons.filter_list),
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
        label: withKeys(context, 'Search', _searchKeys),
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
                  empty: _nothingOn(day),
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

  void _openEntry(EntryListItem entry) =>
      _open(EntryScreen.open(vault: _vault, journal: _journal, id: entry.id));

  Widget get _empty => _browser.shown.isEmpty
      ? ListenableBuilder(
          listenable: _sync,
          builder: (context, _) => Text(
            _sync.isRunning && _sync.lastDone == null
                ? 'Getting your journal from Google Drive…'
                : 'Your journal is open, and still empty.',
            textAlign: TextAlign.center,
          ),
        )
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

  Widget _list({Widget? title}) => EntryList(
    results: _browser,
    place: _all,
    onOpen: _openEntry,
    onFindDay: _findDay,
    empty: _empty,
    above: [
      // Not in the way of what someone is looking for.
      SliverVisibility(
        visible: _browser.filter.isEmpty,
        maintainState: true,
        sliver: SliverToBoxAdapter(
          // Tab would still stop at the buttons that are hidden.
          child: ExcludeFocus(
            excluding: !_browser.filter.isEmpty,
            child: InList(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [?title, _notices],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  /// What has become of [drafts], which weren't saved when the journal locked.
  List<Widget> _draftNotices(RecoveredDrafts drafts) => [
    if (drafts.failure case final failure?)
      NoticeCard.button(
        title: "Your last changes still aren't saved",
        isUrgent: true,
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
      )
    else if (drafts.saved > 0)
      NoticeCard.button(
        title: 'Your last changes are saved now',
        text: "They couldn't be when the journal locked. Tap to close this.",
        icon: Icons.close,
        onTap: () => setState(() => _drafts = null),
      ),
    if (drafts.lost > 0)
      NoticeCard.button(
        title: 'Some of your last changes are lost',
        isUrgent: true,
        text:
            "They couldn't be saved when the journal locked, and what was kept "
            'of them is damaged. Tap to close this.',
        icon: Icons.close,
        onTap: () => setState(() => _drafts = null),
      ),
  ];

  /// What to do about sync and the vault, if anything.
  Widget get _notices => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_drafts case final drafts?) ..._draftNotices(drafts),
        ListenableBuilder(
          listenable: _sync,
          // One at a time. The page about sync has them all.
          builder: (context, _) => switch (syncNotices(_sync).firstOrNull) {
            null => const SizedBox.shrink(),
            final notice => NoticeCard.button(
              title: notice.title,
              text: notice.text,
              onTap: isFromNewerVersion(notice.about) && _updater.isEnabled
                  ? _openUpdate
                  : _openSync,
            ),
          },
        ),
        NewsCard(updater: _updater),
        UpdateCard(updater: _updater, onOpen: _openUpdate),
        if (_vault.unlockedWith == UnlockedWith.recoveryCode)
          NoticeCard.button(
            title: 'Forgot your password?',
            text:
                'You used your recovery code. Choose a new password so you '
                "don't need the code next time.",
            onTap: () => openPage(
              context,
              ChangePasswordScreen(vault: _vault, forgotten: true),
            ),
          ),
        BiometricOffer(
          vault: _vault,
          onTurnOn: () =>
              openPage(context, TurnOnBiometricsScreen(vault: _vault)),
        ),
      ],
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
