import 'package:flutter/widgets.dart';

/// Makes one stop for Tab out of the rows of a list, however many there are. From
/// there, the arrow keys go from row to row. Every [T] in [child] is one.
class RowFocus<T extends Widget> extends StatefulWidget {
  const RowFocus({super.key, required this.node, required this.child});

  /// Only there for [enter].
  final FocusNode node;
  final Widget child;

  /// Focuses the first row in view, if there is one.
  static void enter(FocusNode node) => node.context
      ?.findAncestorStateOfType<_RowFocusState>()
      ?._inView()
      .firstOrNull
      ?.requestFocus();

  @override
  State<RowFocus> createState() => _RowFocusState<T>();
}

class _RowFocusState<T extends Widget> extends State<RowFocus> {
  late final _policy = _RowPolicy(this);

  /// The row where Tab stops: the one it was on, or else the first in view.
  FocusNode? _stop;

  bool _isRow(FocusNode node) =>
      node.context?.findAncestorWidgetOfExactType<T>() != null;

  /// The rows that can be seen, from top to bottom.
  List<FocusNode> _inView() {
    final list = widget.node.rect;
    return [
      for (final node in widget.node.traversalDescendants)
        // A focused row is kept when it scrolls away, but it is nowhere then.
        if (_isRow(node) &&
            !node.rect.isEmpty &&
            list.contains(node.rect.center))
          node,
    ]..sort((a, b) => a.rect.top.compareTo(b.rect.top));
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

class _RowPolicy extends WidgetOrderTraversalPolicy {
  _RowPolicy(this._list);

  final _RowFocusState _list;

  /// What Tab goes through.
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
    return [
      for (final node in descendants)
        if (node == _list._stop || !_list._isRow(node)) node,
    ];
  }

  /// Goes on from what is in view, if the row was scrolled away since.
  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final rows = _list._inView();
    if (!_list._isRow(currentNode) ||
        rows.isEmpty ||
        rows.contains(currentNode)) {
      return super.inDirection(currentNode, direction);
    }
    final next = direction == TraversalDirection.up ? rows.last : rows.first;
    next.requestFocus();
    return true;
  }
}
