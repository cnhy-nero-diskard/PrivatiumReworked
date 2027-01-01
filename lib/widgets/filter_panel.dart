import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/day.dart';
import '../data/entry_browser.dart';
import '../data/entry_filter.dart';
import '../data/journal_database.dart';
import 'chips.dart';
import 'dates.dart';
import 'folder_colors.dart';
import 'moods.dart';
import 'named_list.dart';
import 'page_keys.dart';
import 'section.dart';
import 'touch_feedback.dart';

String _kindName(EntryKind kind) => switch (kind) {
  EntryKind.entry => 'Entries',
  EntryKind.quickNote => 'Quick notes',
};

/// All there is to filter the entries by, next to a search. It counts as soon as
/// it is chosen, and any of it goes together.
class FilterPanel extends StatefulWidget {
  const FilterPanel({
    super.key,
    required this.browser,
    required this.onFolders,
    required this.onTags,
  });

  final EntryBrowser browser;

  /// Open the pages where folders and tags are made and changed.
  final VoidCallback onFolders;
  final VoidCallback onTags;

  @override
  State<FilterPanel> createState() => _FilterPanelState();
}

class _FilterPanelState extends State<FilterPanel> {
  EntryBrowser get _browser => widget.browser;
  EntryFilter get _filter => _browser.filter;

  /// Everything that is on the panel. A search isn't, so typing one doesn't have
  /// to wait for hundreds of tags.
  Object get _all =>
      (_filter.copyWith(words: ''), _browser.folders, _browser.tags);
  late Object _shown;

  @override
  void initState() {
    super.initState();
    _shown = _all;
    _browser.addListener(_onBrowse);
  }

  @override
  void dispose() {
    _browser.removeListener(_onBrowse);
    super.dispose();
  }

  void _onBrowse() {
    if (_all != _shown) setState(() => _shown = _all);
  }

  void _set(EntryFilter filter) => _browser.filter = filter;

  Future<void> _pickFirst() async {
    final last = _filter.lastDay;
    final day = await pickDay(
      context,
      day: _filter.firstDay ?? _within(Day.of(DateTime.now()), last: last),
      last: last,
    );
    if (day == null || !mounted) return;
    _set(_filter.copyWith(firstDay: () => day));
  }

  Future<void> _pickLast() async {
    final first = _filter.firstDay;
    final day = await pickDay(
      context,
      day: _filter.lastDay ?? _within(Day.of(DateTime.now()), first: first),
      first: first,
    );
    if (day == null || !mounted) return;
    _set(_filter.copyWith(lastDay: () => day));
  }

  static Day _within(Day day, {Day? first, Day? last}) {
    if (first != null && day.compareTo(first) < 0) return first;
    if (last != null && day.compareTo(last) > 0) return last;
    return day;
  }

  static Set<T> _toggled<T>(Set<T> chosen, T each) =>
      chosen.contains(each) ? chosen.difference({each}) : {...chosen, each};

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _choices(context, [
        for (final kind in [null, ...EntryKind.values])
          ChoiceChip(
            avatar: _filter.kind == kind ? _chosen : null,
            showCheckmark: false,
            label: ChipText(
              kind == null ? 'All' : _kindName(kind),
              icons: _filter.kind == kind ? 1 : 0,
            ),
            selected: _filter.kind == kind,
            onSelected: (_) => _set(_filter.copyWith(kind: () => kind)),
          ),
      ]),
      _heading(context, 'Folders', change: widget.onFolders),
      if (_browser.folders.isEmpty) const Text('No folders yet'),
      _choices(context, [
        for (final FolderWithCount(:folder) in _browser.folders)
          ChoiceChip(
            avatar: _filter.folderId == folder.id
                ? _chosen
                : FolderIcon(folder.color),
            showCheckmark: false,
            label: ChipText(folder.name, icons: 1),
            selected: _filter.folderId == folder.id,
            // Pressing the chosen one again takes it away.
            onSelected: (chosen) => _set(
              _filter.copyWith(folderId: () => chosen ? folder.id : null),
            ),
          ),
      ]),
      _heading(context, 'Mood'),
      Wrap(
        children: [
          for (final mood in Mood.values)
            IconButton(
              tooltip: mood.label,
              icon: Icon(mood.icon),
              isSelected: _filter.moods.contains(mood),
              onPressed: () {
                selectionFeedback(context);
                _set(_filter.copyWith(moods: _toggled(_filter.moods, mood)));
              },
            ),
        ],
      ),
      _heading(context, 'Dates'),
      _choices(context, [
        _DayChip(
          word: 'From',
          day: _filter.firstDay,
          onPick: _pickFirst,
          onClear: () => _set(_filter.copyWith(firstDay: () => null)),
        ),
        _DayChip(
          word: 'Until',
          day: _filter.lastDay,
          onPick: _pickLast,
          onClear: () => _set(_filter.copyWith(lastDay: () => null)),
        ),
      ]),
      // At the end, as there can be very many.
      _heading(context, 'Tags', change: widget.onTags),
      if (_browser.tags.isEmpty) const Text('No tags yet'),
      _choices(context, [
        for (final TagWithCount(:tag) in _browser.tags)
          FilterChip(
            avatar: _filter.tagIds.contains(tag.id) ? _chosen : null,
            showCheckmark: false,
            label: ChipText(
              tag.name,
              icons: _filter.tagIds.contains(tag.id) ? 1 : 0,
            ),
            selected: _filter.tagIds.contains(tag.id),
            onSelected: (_) => _set(
              _filter.copyWith(tagIds: _toggled(_filter.tagIds, tag.id)),
            ),
          ),
      ]),
    ],
  );

  /// The check mark that a chip has of its own grows with the lines of its words,
  /// and leaves them no room.
  static const _chosen = Icon(Icons.check);

  Widget _choices(BuildContext context, List<Widget> chips) => Chips(
    // For a finger, there is room around each of them already.
    runSpacing: isTouch(context) ? 4 : 8,
    children: chips,
  );

  Widget _heading(BuildContext context, String name, {VoidCallback? change}) =>
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            Expanded(child: SectionTitle(name)),
            if (change != null)
              IconButton(
                tooltip: 'Change ${name.toLowerCase()}',
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: change,
              )
            else
              // As high as the others.
              const SizedBox(height: kMinInteractiveDimension),
          ],
        ),
      );
}

/// One end of the dates to show.
class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.word,
    required this.day,
    required this.onPick,
    required this.onClear,
  });

  final String word;
  final Day? day;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    const icon = Icon(Icons.calendar_today_outlined);
    return switch (day) {
      null => ActionChip(
        avatar: icon,
        label: ChipText('$word any day', icons: 1),
        onPressed: onPick,
      ),
      final day => InputChip(
        avatar: icon,
        label: ChipText('$word ${shortDayText(context, day)}', icons: 2),
        onPressed: onPick,
        deleteButtonTooltipMessage: '$word any day',
        onDeleted: onClear,
      ),
    };
  }
}

/// What the list is filtered by now, after how many entries that leaves. Every
/// part of it can be taken away again.
class FilterSummary extends StatelessWidget {
  const FilterSummary({
    super.key,
    required this.browser,
    required this.total,
    required this.onClear,
  });

  final EntryBrowser browser;

  /// How many entries are in view. Null while that isn't known yet, so that
  /// nothing is said that isn't so.
  final int? total;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    // How high the count is, for the room it takes while it isn't known.
    final countHeight =
        MediaQuery.textScalerOf(context).scale(style!.fontSize!) *
        (style.height ?? 1.4);
    return ListenableBuilder(
      listenable: browser,
      builder: (context, _) => Container(
        // As high with a search only as it is with something to press.
        constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: LayoutBuilder(
          builder: (context, space) => Row(
            spacing: 12,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 8,
                    children: [
                      if (total case final total?)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            countOfEntries(total, browser.filter.kind),
                            style: style,
                          ),
                        )
                      else
                        // The room the count takes, so that nothing jumps when
                        // it is there.
                        SizedBox(height: countHeight),
                      const SizedBox(width: 4),
                      ..._parts(context),
                    ],
                  ),
                ),
              ),
              if (browser.filter.count > 0)
                // The words would leave no room for what they are about.
                if (space.maxWidth <
                    MediaQuery.textScalerOf(context).scale(300))
                  IconButton(
                    tooltip: 'Clear filters',
                    icon: const Icon(Icons.filter_alt_off_outlined),
                    onPressed: onClear,
                  )
                else
                  TextButton(
                    onPressed: onClear,
                    child: const Text('Clear filters'),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _parts(BuildContext context) {
    final filter = browser.filter;
    Widget part(String name, EntryFilter without, {Widget? icon}) => InputChip(
      avatar: icon,
      label: Text(name),
      deleteButtonTooltipMessage: 'Remove $name',
      onDeleted: () => browser.filter = without,
    );
    return [
      if (filter.kind case final kind?)
        part(_kindName(kind), filter.copyWith(kind: () => null)),
      for (final FolderWithCount(:folder) in browser.folders)
        if (folder.id == filter.folderId)
          part(
            folder.name,
            filter.copyWith(folderId: () => null),
            icon: FolderIcon(folder.color),
          ),
      for (final mood in Mood.values)
        if (filter.moods.contains(mood))
          part(
            mood.label,
            filter.copyWith(moods: filter.moods.difference({mood})),
            icon: Icon(mood.icon),
          ),
      if (filter.firstDay case final day?)
        part(
          'From ${shortDayText(context, day)}',
          filter.copyWith(firstDay: () => null),
        ),
      if (filter.lastDay case final day?)
        part(
          'Until ${shortDayText(context, day)}',
          filter.copyWith(lastDay: () => null),
        ),
      for (final TagWithCount(:tag) in browser.tags)
        if (filter.tagIds.contains(tag.id))
          part(
            '#${tag.name}',
            filter.copyWith(tagIds: filter.tagIds.difference({tag.id})),
          ),
    ];
  }
}
