import 'dart:math';

import 'package:flutter/widgets.dart';

/// Makes one stop for Tab out of the rows of a list, however many there are. From
/// there, the arrow keys go from row to row. Every [T] in [child] is one.
class RowFocus<T extends Widget> extends StatefulWidget {
  const RowFocus({
    super.key,
    required this.node,
    required this.placeOf,
    this.covered = 0,
    required this.child,
  });

  /// Only there for [enter].
  final FocusNode node;

  /// Where a row is in the whole list. One that is out of view may not know yet
  /// where that is on the screen.
  final int Function(T row) placeOf;

  /// How much at the top of the list is behind something that stays there.
  final double covered;
  final Widget child;

  /// Focuses the first row in view, if there is one.
  static void enter(FocusNode node) => node.context
      ?.findAncestorStateOfType<_RowFocusState>()
      ?._inView()
      .firstOrNull
      ?.requestFocus();

  /// Focuses the row that [isWanted], and says whether there is one. A row far
  /// out of view isn't there.
  static bool enterAt<T extends Widget>(
    FocusNode node,
    bool Function(T row) isWanted,
  ) {
    final list = node.context?.findAncestorStateOfType<_RowFocusState<T>>();
    if (list == null) return false;
    for (final row in list._rows()) {
      if (!isWanted(list._rowOf(row)!)) continue;
      list._go(row);
      return true;
    }
    return false;
  }

  /// The row that has the focus, if any.
  static T? current<T extends Widget>(FocusNode node) => node.hasFocus
      ? primaryFocus?.context?.findAncestorWidgetOfExactType<T>()
      : null;

  @override
  State<RowFocus> createState() => _RowFocusState<T>();
}

class _RowFocusState<T extends Widget> extends State<RowFocus<T>> {
  late final _policy = _RowPolicy(this);

  /// The row where Tab stops: the one it was on, or else the first in view.
  FocusNode? _stop;

  T? _rowOf(FocusNode node) => node.context?.findAncestorWidgetOfExactType<T>();
  bool _isRow(FocusNode node) => _rowOf(node) != null;

  /// The rows that are there, from top to bottom. That is a few more than can be
  /// seen.
  List<FocusNode> _rows() {
    final places = {
      for (final node in widget.node.traversalDescendants)
        // A focused row is kept when it scrolls away, but it is nowhere then.
        if (_rowOf(node) case final row? when !node.rect.isEmpty)
          node: widget.placeOf(row),
    };
    return [...places.keys]..sort((a, b) => places[a]!.compareTo(places[b]!));
  }

  /// Those that can be seen, and not only the edge of them.
  List<FocusNode> _inView() {
    final Rect(:left, :top, :right, :bottom) = widget.node.rect;
    final list = Rect.fromLTRB(left, top + widget.covered, right, bottom);
    return [
      for (final node in _rows())
        if (list.contains(node.rect.center)) node,
    ];
  }

  /// Focuses [row], and has all of it in view.
  void _go(FocusNode row) {
    row.requestFocus();
    _reveal(row);
    // Only now it is sure where a row is that wasn't in view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && row.hasPrimaryFocus) _reveal(row);
    });
  }

  /// Scrolls no further than it takes to see all of [row].
  void _reveal(FocusNode row) {
    // Some of what is around a row belongs to it.
    const margin = 12;
    final list = widget.node.rect;
    final above = list.top + widget.covered + margin - row.rect.top;
    final below = row.rect.bottom + margin - list.bottom;
    final by = above > 0 ? -above : max(0, min(below, -above));
    if (by == 0) return;
    final position = Scrollable.of(row.context!).position;
    position.jumpTo(
      (position.pixels + by).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
    policy: _policy,
    child: Focus(
      focusNode: widget.node,
      canRequestFocus: false,
      skipTraversal: true,
      child: widget.child,
    ),
  );
}

class _RowPolicy extends ReadingOrderTraversalPolicy {
  _RowPolicy(this._list);

  final _RowFocusState _list;

  /// What Tab goes through: what is in view, from top to bottom. There are also
  /// headings a little further down, but going to one would scroll to the next.
  @override
  Iterable<FocusNode> sortDescendants(
    Iterable<FocusNode> descendants,
    FocusNode currentNode,
  ) {
    final rows = _list._inView();
    if (_list._isRow(currentNode)) {
      _list._stop = currentNode;
    } else if (!rows.contains(_list._stop)) {
      _list._stop = rows.firstOrNull;
    }
    final list = _list.widget.node.rect;
    return super.sortDescendants([
      for (final node in descendants)
        if (node == currentNode ||
            (_list._isRow(node)
                ? node == _list._stop
                : list.contains(node.rect.center)))
          node,
    ], currentNode);
  }

  /// Up and down go from row to row, past anything else in the list. That goes on
  /// from what is in view, if the row was scrolled away since.
  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final isUp = direction == TraversalDirection.up;
    if (!_list._isRow(currentNode) ||
        !isUp && direction != TraversalDirection.down) {
      return super.inDirection(currentNode, direction);
    }
    final inView = _list._inView();
    final rows = inView.contains(currentNode) ? _list._rows() : inView;
    final place = rows.indexOf(currentNode);
    final next = switch (place) {
      < 0 => isUp ? rows.lastOrNull : rows.firstOrNull,
      0 when isUp => null,
      _ => rows.elementAtOrNull(isUp ? place - 1 : place + 1),
    };
    // Past the first or the last is something else, such as the search.
    if (next == null) return super.inDirection(currentNode, direction);
    _list._go(next);
    return true;
  }
}
