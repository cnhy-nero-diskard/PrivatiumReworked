import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/day.dart';
import '../data/entry_browser.dart';
import '../data/entry_filter.dart';
import '../data/journal_database.dart';
import 'action_state.dart';
import 'empty_message.dart';
import 'dates.dart';
import 'entry_tile.dart';
import 'journal_theme.dart';
import 'named_list.dart';
import 'page_keys.dart';
import 'row_focus.dart';

/// Where someone is in a list: how far down, and on which row. Whoever shows the
/// list keeps it, so that both are still there when it comes back.
class ListPlace {
  final scroll = ScrollController();

  /// For [RowFocus.enter].
  final focus = FocusNode();
  _EntryListState? _list;

  /// Goes back to the row of an entry, such as after closing that. If it isn't in
  /// the list any more, this goes to the one that is in its place.
  void focusRow(String id) => _list?._focusRow(id);

  void dispose() {
    scroll.dispose();
    focus.dispose();
  }
}

/// The entries that [results] has, month by month, and in each of them day by
/// day. The name of the month stays in view while its entries scroll past, and
/// near the end it reads on.
class EntryList extends StatefulWidget {
  const EntryList({
    super.key,
    required this.results,
    required this.place,
    required this.onOpen,
    required this.onFindDay,
    required this.empty,
    this.openId,
    this.above = const [],
  });

  final EntryResults results;
  final ListPlace place;
  final ValueChanged<EntryListItem> onOpen;

  /// Opens the calendar near a day, from the heading of its month. Null if all of
  /// this is one day, which says elsewhere what day that is.
  final ValueChanged<Day>? onFindDay;

  /// What to say when there is nothing in it.
  final Widget empty;

  /// The entry that is open next to this, if there is one.
  final String? openId;

  /// Slivers that scroll away with the entries.
  final List<Widget> above;

  @override
  State<EntryList> createState() => _EntryListState();
}

class _EntryListState extends State<EntryList> {
  late EntryFilter _shown = widget.results.shown;

  /// What is in the list, from top to bottom.
  late List<String> _ids = _readIds();

  /// Where the entry that was open last was in there, if it is gone.
  ({String id, int place})? _gone;

  /// A row that wasn't there yet when it should have got the focus, and what has
  /// had that since.
  ({String id, FocusNode? instead})? _awaited;

  @override
  void initState() {
    super.initState();
    widget.results.addListener(_onBrowse);
    widget.place._list = this;
  }

  @override
  void dispose() {
    widget.results.removeListener(_onBrowse);
    if (widget.place._list == this) widget.place._list = null;
    super.dispose();
  }

  List<String> _readIds() => [
    for (final entry in widget.results.entries) entry.id,
  ];

  void _onBrowse() {
    final before = _ids;
    _ids = _readIds();
    if (widget.results.shown != _shown) {
      // Starts at the top again for another filter.
      _shown = widget.results.shown;
      final ListPlace(:scroll) = widget.place;
      if (scroll.hasClients) scroll.jumpTo(0);
    }
    int? lost(String? id) {
      if (id == null || _ids.contains(id)) return null;
      final place = before.indexOf(id);
      return place < 0 ? null : place;
    }

    if (lost(widget.openId) case final place?) {
      _gone = (id: widget.openId!, place: place);
    }
    final node = widget.place.focus;
    final focused = lost(RowFocus.current<EntryTile>(node)?.entry.id);
    final awaited = _awaited;
    if (focused == null && awaited == null) return;
    // Once the rows are there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (focused != null) _focusNear(focused);
      if (awaited == null || awaited != _awaited) return;
      // Someone may have gone on to something else.
      if (primaryFocus != awaited.instead || _focusId(awaited.id)) {
        _awaited = null;
      }
    });
  }

  bool _focusId(String id) => RowFocus.enterAt<EntryTile>(
    widget.place.focus,
    (row) => row.entry.id == id,
  );

  /// Focuses what is at [place] now, or was the nearest to it.
  void _focusNear(int? place) {
    if (_ids.isEmpty) return;
    if (place == null || !_focusId(_ids[min(place, _ids.length - 1)])) {
      RowFocus.enter(widget.place.focus);
    }
  }

  void _focusRow(String id) {
    _awaited = null;
    if (_focusId(id)) return;
    final gone = _gone?.id == id ? _gone : null;
    _focusNear(gone?.place);
    // It may still be on its way, if it has just been written.
    if (gone == null && !_ids.contains(id)) {
      // What gets the focus instead only has it after this.
      scheduleMicrotask(() => _awaited = (id: id, instead: primaryFocus));
    }
  }

  /// Reads on two screens before the end, so that nobody gets there first.
  bool _onScroll(ScrollUpdateNotification scroll) {
    final ScrollMetrics(:extentAfter, :viewportDimension) = scroll.metrics;
    if (extentAfter < 2 * viewportDimension) widget.results.more();
    return false;
  }

  @override
  Widget build(BuildContext context) => RowFocus<EntryTile>(
    node: widget.place.focus,
    placeOf: (row) => _ids.indexOf(row.entry.id),
    covered: widget.onFindDay == null ? 0 : _MonthHeader.heightIn(context),
    child: NotificationListener(
      onNotification: _onScroll,
      child: ListenableBuilder(
        listenable: widget.results,
        builder: (context, _) => CustomScrollView(
          controller: widget.place.scroll,
          // Also when all of it is in view, or it couldn't be pulled down to sync.
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: isTouch(context)
              ? ScrollViewKeyboardDismissBehavior.onDrag
              : ScrollViewKeyboardDismissBehavior.manual,
          slivers: [
            ...widget.above,
            // It takes a few milliseconds, too short for anything that moves.
            for (final month in widget.results.months ?? const <EntryMonth>[])
              _month(month),
            if (_end case final end?)
              // In the middle, if there is nothing else.
              SliverLayoutBuilder(
                builder: (context, space) => SliverPadding(
                  // No wider than the message. It is asked how high it is for all
                  // of the width, and would be cut off if it takes more lines.
                  padding: EdgeInsets.symmetric(
                    horizontal: max(
                      Gap.large,
                      (space.crossAxisExtent - PageWidth.form) / 2,
                    ),
                  ),
                  sliver: SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Gap.large),
                      child: Center(child: end),
                    ),
                  ),
                ),
              )
            else
              const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
          ],
        ),
      ),
    ),
  );

  Widget _month(EntryMonth month) => SliverMainAxisGroup(
    key: ValueKey((month.day.year, month.day.month)),
    slivers: [
      if (widget.onFindDay case final onFindDay?)
        PinnedHeaderSliver(
          child: _MonthHeader(
            month,
            kind: widget.results.shown.kind,
            onFindDay: () => onFindDay(month.day),
          ),
        ),
      SliverList.builder(
        itemCount: month.entries.length,
        // The same row for the same entry, also if another gets in above it.
        findChildIndexCallback: (key) {
          final id = (key as ValueKey<String>).value;
          final place = month.entries.indexWhere((entry) => entry.id == id);
          return place < 0 ? null : place;
        },
        itemBuilder: (context, place) {
          final entry = month.entries[place];
          final startsDay =
              place == 0 ||
              month.entries[place - 1].entryDate != entry.entryDate;
          final tile = EntryTile(
            entry,
            startsDay: startsDay,
            isOpen: entry.id == widget.openId,
            onTap: () => widget.onOpen(entry),
          );
          return InList(
            key: ValueKey(entry.id),
            child: startsDay && place > 0
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Divider(indent: Gap.medium, endIndent: Gap.medium),
                      tile,
                    ],
                  )
                : tile,
          );
        },
      ),
    ],
  );

  /// What there is to say at the end of the list.
  Widget? get _end => switch (widget.results) {
    EntryResults(failure: (final error, final stack), :final months) =>
      EmptyMessage(
        icon: const Icon(Icons.error_outline),
        title: months == null || months.isEmpty
            ? "Your entries can't be read right now"
            : "What comes next can't be read right now",
        // Nothing of the search or of an entry is in there.
        text: explain(error, stack),
        isProblem: true,
        actions: [
          FilledButton.tonal(
            onPressed: widget.results.tryAgain,
            child: const Text('Try again'),
          ),
        ],
      ),
    EntryResults(months: []) => widget.empty,
    _ => null,
  };
}

/// Keeps what is in the list from getting too wide to read on a large screen.
class InList extends StatelessWidget {
  const InList({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: SizedBox(width: PageWidth.reading, child: child),
  );
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader(this.month, {required this.kind, required this.onFindDay});

  final EntryMonth month;

  /// How high one is, unless it is so large that it takes more than one line.
  static double heightIn(BuildContext context) => max(
    kMinInteractiveDimension,
    MediaQuery.textScalerOf(context).scale(20) * 1.4,
  );

  /// The only kind of entries in it, if there is one.
  final EntryKind? kind;
  final VoidCallback onFindDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = monthText(context, month.day);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: InList(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: Gap.medium,
            end: Gap.tiny,
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  header: true,
                  label: '$name, ${countOfEntries(month.size, kind)}',
                  excludeSemantics: true,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: theme.textTheme.headlineSmall!.copyWith(
                            fontSize: 20,
                          ),
                        ),
                      ),
                      Text(
                        '${month.size}',
                        style: theme.textTheme.labelLarge!.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Find a day in $name',
                icon: const Icon(Icons.calendar_month_outlined),
                onPressed: onFindDay,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
