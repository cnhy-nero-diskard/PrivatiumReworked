import 'dart:async';

import 'package:flutter/foundation.dart';

import 'day.dart';
import 'entry_browser.dart';
import 'entry_filter.dart';
import 'journal.dart';

/// A week with the days that have something on them, and one day to look at on
/// its own. Both only have what gets through the filter of an [EntryBrowser],
/// which stays as it is meanwhile, to go back to.
class JournalCalendar extends ChangeNotifier {
  JournalCalendar(this._journal, this._browser) {
    _browser.addListener(_onBrowse);
  }

  static const daysInWeek = 7;

  final Journal _journal;
  final EntryBrowser _browser;

  /// What the days are counted by.
  EntryFilter get filter => _filter;
  late EntryFilter _filter = _browser.filter;
  StreamSubscription<Object?>? _reading;

  /// The first day of the week in view. Null while the calendar is closed.
  Day? get week => _week;
  Day? _week;

  /// How many entries there are on each day of the [week] that has any. Null
  /// until that is read, also after the week or the filter has changed.
  Map<Day, int>? get sizes => _sizes;
  Map<Day, int>? _sizes;

  /// The day that is looked at on its own, if any, and what is on it.
  Day? get day => _day;
  Day? _day;
  EntryResults? get results => _results;
  EntryResults? _results;

  /// Shows the week that starts with [first].
  void show(Day first) {
    if (first == _week) return;
    _week = first;
    _read();
    notifyListeners();
  }

  /// Looks at one [day] on its own.
  void choose(Day day) {
    if (day == _day) return;
    _day = day;
    // Not the same with another filter. That would have what is on the day
    // before, or say that there is nothing, until this one is read.
    _forgetResults();
    _results = EntryResults(_journal, filter: _filter.onDay(day))
      ..addListener(notifyListeners);
    notifyListeners();
  }

  /// Goes back to what the browser has.
  void leaveDay() {
    if (_day == null) return;
    _day = null;
    _forgetResults();
    notifyListeners();
  }

  void close() {
    leaveDay();
    if (_week == null) return;
    _week = null;
    _sizes = null;
    _reading?.cancel();
    notifyListeners();
  }

  void _onBrowse() {
    if (_browser.filter == _filter) return;
    _filter = _browser.filter;
    if (_week != null) _read();
    if (_day case final day?) _results!.filter = _filter.onDay(day);
    notifyListeners();
  }

  void _read() {
    _reading?.cancel();
    // What was there goes with another week or filter.
    _sizes = null;
    final first = _week!;
    _reading = _journal
        .watchDays(_filter, first: first, last: first.plus(daysInWeek - 1))
        .listen(
          (sizes) {
            _sizes = sizes;
            notifyListeners();
          },
          // The list has the same problem, and says so.
          onError: (Object _) {
            _sizes = null;
            notifyListeners();
          },
        );
  }

  void _forgetResults() {
    _results?.dispose();
    _results = null;
  }

  @override
  void dispose() {
    _browser.removeListener(_onBrowse);
    _reading?.cancel();
    _forgetResults();
    super.dispose();
  }
}
