import 'package:material_ui/material_ui.dart';

import '../data/entry_browser.dart';
import '../data/entry_filter.dart';
import '../data/journal_database.dart';
import 'action_state.dart';
import 'dates.dart';
import 'entry_tile.dart';
import 'journal_theme.dart';
import 'named_list.dart';
import 'page_keys.dart';
import 'row_focus.dart';

/// The entries that [browser] has, month by month, and in each of them day by
/// day. The name of the month stays in view while its entries scroll past, and
/// near the end it reads on.
class EntryList extends StatefulWidget {
  const EntryList({
    super.key,
    required this.browser,
    required this.focus,
    required this.onOpen,
    required this.onClear,
    required this.empty,
    this.above = const [],
  });

  final EntryBrowser browser;

  /// For [RowFocus.enter].
  final FocusNode focus;
  final ValueChanged<EntryListItem> onOpen;

  /// Takes the filter away. Offered when nothing gets through it.
  final VoidCallback onClear;

  /// What to say when there are no entries at all.
  final Widget empty;

  /// Slivers that scroll away with the entries.
  final List<Widget> above;

  @override
  State<EntryList> createState() => _EntryListState();
}

class _EntryListState extends State<EntryList> {
  late EntryFilter _shown;

  @override
  void initState() {
    super.initState();
    _shown = widget.browser.shown;
    widget.browser.addListener(_onBrowse);
  }

  @override
  void dispose() {
    widget.browser.removeListener(_onBrowse);
    super.dispose();
  }

  /// Starts at the top again for another filter.
  void _onBrowse() {
    if (widget.browser.shown == _shown) return;
    _shown = widget.browser.shown;
    final scroll = PrimaryScrollController.of(context);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  /// Reads on two screens before the end, so that nobody gets there first.
  bool _onScroll(ScrollUpdateNotification scroll) {
    final ScrollMetrics(:extentAfter, :viewportDimension) = scroll.metrics;
    if (extentAfter < 2 * viewportDimension) widget.browser.more();
    return false;
  }

  @override
  Widget build(BuildContext context) => RowFocus<EntryTile>(
    node: widget.focus,
    child: NotificationListener(
      onNotification: _onScroll,
      child: ListenableBuilder(
        listenable: widget.browser,
        builder: (context, _) => CustomScrollView(
          // Also on a computer, for the keys that scroll a page.
          primary: true,
          keyboardDismissBehavior: isTouch(context)
              ? ScrollViewKeyboardDismissBehavior.onDrag
              : ScrollViewKeyboardDismissBehavior.manual,
          slivers: [
            ...widget.above,
            // It takes a few milliseconds, too short for anything that moves.
            for (final month in widget.browser.months ?? const <EntryMonth>[])
              _month(month),
            if (_end case final end?)
              // In the middle, if there is nothing else.
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: end),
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
      PinnedHeaderSliver(child: _MonthHeader(month)),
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
  Widget? get _end => switch (widget.browser) {
    EntryBrowser(failure: (final error, final stack)) => _withButton(
      InList(child: ProblemText(explain(error, stack) ?? '')),
      'Try again',
      widget.browser.tryAgain,
    ),
    EntryBrowser(months: [], shown: EntryFilter(isEmpty: true)) => widget.empty,
    EntryBrowser(months: []) => _withButton(
      const Text('Nothing found.'),
      'Show everything',
      widget.onClear,
    ),
    _ => null,
  };

  Widget _withButton(Widget words, String name, VoidCallback onPressed) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          words,
          TextButton(onPressed: onPressed, child: Text(name)),
        ],
      );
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
  const _MonthHeader(this.month);

  final EntryMonth month;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = monthText(context, month.day);
    return Semantics(
      header: true,
      label: '$name, ${countOfEntries(month.size)}',
      excludeSemantics: true,
      child: ColoredBox(
        color: theme.colorScheme.surface,
        child: InList(
          child: Container(
            constraints: const BoxConstraints(
              minHeight: kMinInteractiveDimension,
            ),
            padding: const EdgeInsets.symmetric(horizontal: Gap.medium),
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
      ),
    );
  }
}
