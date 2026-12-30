import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance/appearance_settings.dart';
import '../data/columns.dart';
import '../data/entry_browser.dart';
import '../data/entry_draft.dart';
import '../data/entry_filter.dart';
import '../data/journal.dart';
import '../sync/sync.dart';
import '../updates/updater.dart';
import '../vault/drafts.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/biometrics.dart';
import '../widgets/entry_list.dart';
import '../widgets/filter_panel.dart';
import '../widgets/named_list.dart';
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
  final _words = TextEditingController();
  final _wordsFocus = FocusNode();
  final _listFocus = FocusNode();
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
    _browser.dispose();
    _words.dispose();
    _wordsFocus.dispose();
    _listFocus.dispose();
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

  void _clear() {
    _words.clear();
    _browser.filter = const EntryFilter();
  }

  void _clearFilters() => _browser.filter = _browser.filter.onlyWords;

  /// Goes from the search to what it found.
  void _goToList() =>
      isTouch(context) ? _wordsFocus.unfocus() : RowFocus.enter(_listFocus);

  late final _lineDown = _LineDownAction(_goToList);

  /// While nothing has the focus, the arrow down starts with the list.
  KeyEventResult _onKey(FocusNode page, KeyEvent event) {
    if (!page.hasPrimaryFocus ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    RowFocus.enter(_listFocus);
    return KeyEventResult.handled;
  }

  final _searchKeys = command(LogicalKeyboardKey.keyF);
  final _entryKeys = command(LogicalKeyboardKey.keyN);
  final _noteKeys = command(LogicalKeyboardKey.keyN, shift: true);
  final _settingsKeys = command(LogicalKeyboardKey.comma);
  final _syncKeys = command(LogicalKeyboardKey.keyR);

  @override
  Widget build(BuildContext context) => PageKeys(
    keys: {
      _searchKeys: _search,
      _entryKeys: () => _create(EntryKind.entry),
      _noteKeys: () => _create(EntryKind.quickNote),
      _settingsKeys: _openSettings,
      _syncKeys: _sync.sync,
    },
    onEscape: _stopSearching,
    focus: _pageFocus,
    child: ListenableBuilder(
      listenable: _browser,
      builder: (context, _) =>
          isTouch(context) ? _forTouch(context) : _forPointer(context),
    ),
  );

  // For a device to tap on

  Widget _forTouch(BuildContext context) => PopScope(
    canPop: !_searching,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _stopSearching();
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
                child: RefreshIndicator(
                  onRefresh: _sync.sync,
                  notificationPredicate: (scroll) =>
                      _sync.isOn && defaultScrollNotificationPredicate(scroll),
                  child: _list(title: _title),
                ),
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
                    if (!_browser.filter.isEmpty && space.maxHeight > 240)
                      _summary,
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
    IconButton(
      tooltip: 'New quick note',
      icon: const Icon(Icons.sticky_note_2_outlined),
      onPressed: () => _create(EntryKind.quickNote),
    ),
    const Spacer(),
    FloatingActionButton(
      heroTag: null,
      tooltip: 'New entry',
      elevation: 0,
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
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: _filters,
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: ListenableBuilder(
                listenable: _browser,
                // Below each other when the text is large.
                builder: (context, _) => Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: _browser.filter.count == 0
                          ? null
                          : _clearFilters,
                      child: const Text('Clear'),
                    ),
                    FilledButton(
                      onPressed: Navigator.of(context).pop,
                      child: Text(switch (_browser.total) {
                        0 => 'Show 0 entries',
                        final total => 'Show ${countOfEntries(total)}',
                      }),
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
                  if (!_browser.filter.isEmpty) InList(child: _summary),
                  Expanded(child: _list()),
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

  Widget get _summary =>
      FilterSummary(browser: _browser, onClear: _clearFilters);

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

  Widget _list({Widget? title}) => EntryList(
    browser: _browser,
    focus: _listFocus,
    onOpen: (entry) =>
        _open(EntryScreen.open(vault: _vault, journal: _journal, id: entry.id)),
    onClear: _clear,
    empty: ListenableBuilder(
      listenable: _sync,
      builder: (context, _) => Text(
        _sync.isRunning && _sync.lastDone == null
            ? 'Getting your journal from Google Drive…'
            : 'Your journal is open, and still empty.',
        textAlign: TextAlign.center,
      ),
    ),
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
      _NoticeCard(
        title: "Your last changes still aren't saved",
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
      _NoticeCard(
        title: 'Your last changes are saved now',
        text: "They couldn't be when the journal locked. Tap to close this.",
        icon: Icons.close,
        onTap: () => setState(() => _drafts = null),
      ),
    if (drafts.lost > 0)
      _NoticeCard(
        title: 'Some of your last changes are lost',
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
            final notice => _NoticeCard(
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
          _NoticeCard(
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

/// Something to know or to do. It has a page of its own, or else an [icon].
class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.title,
    required this.text,
    this.icon = Icons.chevron_right,
    required this.onTap,
  });

  final String title;
  final String text;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card.outlined(
    margin: const EdgeInsets.only(bottom: 16),
    child: ListTile(
      title: Text(title),
      subtitle: Text(text),
      trailing: Icon(icon),
      onTap: onTap,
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
