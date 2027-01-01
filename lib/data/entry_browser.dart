import 'dart:async';

import 'package:flutter/foundation.dart';

import 'day.dart';
import 'entry_filter.dart';
import 'journal.dart';
import 'journal_database.dart';

/// The entries of one month, as far as they have been read. [day] is some day in
/// it, and [size] is how many there are in all.
typedef EntryMonth = ({Day day, int size, List<EntryListItem> entries});

/// The entries that get through a filter, as far down as someone has scrolled. It
/// follows every change.
class EntryResults extends ChangeNotifier {
  EntryResults(this._journal, {this._filter = const EntryFilter()}) {
    _read();
  }

  /// More than fit on any screen.
  static const _firstFew = 100;

  final Journal _journal;
  StreamSubscription<Object?>? _entries;

  /// How many entries to read at most, and how many that gave.
  int _limit = _firstFew;
  int _count = 0;

  EntryFilter get filter => _filter;
  EntryFilter _filter;
  set filter(EntryFilter filter) {
    if (filter == _filter) return;
    _filter = filter;
    _limit = _firstFew;
    _read();
    notifyListeners();
  }

  /// The filter that [months] and [total] go with. When [filter] changes, this
  /// follows a few milliseconds later, once the entries are read.
  EntryFilter get shown => _shown;
  late EntryFilter _shown = _filter;

  /// What gets through, the newest first. Null until it is read.
  List<EntryMonth>? get months => _months;
  List<EntryMonth>? _months;

  /// How many entries get through, also those that haven't been read.
  int get total => _total;
  int _total = 0;

  /// Why there is nothing after the last of [months], if that isn't the end.
  (Object, StackTrace)? get failure => _failure;
  (Object, StackTrace)? _failure;

  /// All of [months] in one list.
  Iterable<EntryListItem> get entries =>
      (_months ?? const []).expand((month) => month.entries);

  /// Reads on, for someone who gets near the end. Each time there are twice as
  /// many, so that even the end of a long journal is only a few times away.
  void more() {
    final isReading = _shown != _filter || _count < _limit;
    if (isReading || _count == _total) return;
    _limit *= 2;
    _read();
  }

  /// Reads everything again. After a [failure], nothing else does, unless there
  /// is a change.
  void tryAgain() => _journal.readAgain();

  void _read() {
    final filter = _filter;
    _entries?.cancel();
    _entries = _journal
        .watchEntries(filter, limit: _limit)
        .listen(
          (entries) {
            _shown = filter;
            _months = _byMonth(entries);
            _count = entries.length;
            _total = entries.isEmpty ? 0 : entries.first.total;
            _failure = null;
            notifyListeners();
          },
          onError: (Object error, StackTrace stack) {
            // What was read before it can stay, if it goes with this filter.
            if (_months == null || _shown != filter) {
              _shown = filter;
              _months = const [];
              _count = 0;
              _total = 0;
            }
            _fail(error, stack);
          },
        );
  }

  void _fail(Object error, StackTrace stack) {
    _failure = (error, stack);
    notifyListeners();
  }

  static List<EntryMonth> _byMonth(List<EntryListItem> entries) {
    final months = <EntryMonth>[];
    for (final entry in entries) {
      final EntryListItem(entryDate: day, monthSize: size) = entry;
      final last = months.lastOrNull?.day;
      if (last?.month != day.month || last?.year != day.year) {
        months.add((day: day, size: size, entries: []));
      }
      months.last.entries.add(entry);
    }
    return months;
  }

  @override
  void dispose() {
    _entries?.cancel();
    super.dispose();
  }
}

/// What someone is looking at in the journal, and the folders and tags there are
/// to filter it by.
class EntryBrowser extends EntryResults {
  EntryBrowser(super._journal) {
    _choices = [
      _journal.watchFolders().listen((folders) {
        _folders = folders;
        _forgetDeleted();
      }, onError: _fail),
      _journal.watchTags().listen((tags) {
        _tags = tags;
        _forgetDeleted();
      }, onError: _fail),
    ];
  }

  late final List<StreamSubscription<Object?>> _choices;

  List<FolderWithCount> get folders => _folders ?? const [];
  List<FolderWithCount>? _folders;

  List<TagWithCount> get tags => _tags ?? const [];
  List<TagWithCount>? _tags;

  /// Takes a folder or tag that is gone out of the filter. It can't be chosen
  /// any more, so nobody would know why there is nothing to see.
  void _forgetDeleted() {
    final folders = _folders?.map((each) => each.folder.id);
    final tags = _tags?.map((each) => each.tag.id).toSet();
    filter = _filter.copyWith(
      folderId: folders?.contains(_filter.folderId) ?? true ? null : () => null,
      tagIds: tags == null ? null : _filter.tagIds.intersection(tags),
    );
    notifyListeners();
  }

  @override
  void dispose() {
    for (final list in _choices) {
      list.cancel();
    }
    super.dispose();
  }
}
