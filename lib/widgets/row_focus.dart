import 'package:flutter/widgets.dart';

/// Makes one stop for Tab out of a list, however long it is. From there, the
/// arrow keys go from row to row. The rows are all that [child] can focus.
class RowFocus extends StatefulWidget {
  const RowFocus({super.key, required this.node, required this.child});

  /// Only there for [enter].
  final FocusNode node;
  final Widget child;

  /// Focuses the first row in view, if there is one.
  static void enter(FocusNode node) =>
      _inView(node).firstOrNull?.requestFocus();

  /// The rows that can be seen, from top to bottom.
  static List<FocusNode> _inView(FocusNode node) {
    if (node.context == null) return const [];
    final list = node.rect;
    return [
      for (final row in node.traversalDescendants)
        // A focused row is kept when it scrolls away, but it is nowhere then.
        if (!row.rect.isEmpty && list.contains(row.rect.center)) row,
    ]..sort((a, b) => a.rect.top.compareTo(b.rect.top));
  }

  @override
  State<RowFocus> createState() => _RowFocusState();
}

class _RowFocusState extends State<RowFocus> {
  late final _policy = _RowPolicy(() => RowFocus._inView(widget.node));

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
  _RowPolicy(this._inView);

  final List<FocusNode> Function() _inView;

  /// What Tab goes through: the row that has the focus, or the one to start at.
  @override
  Iterable<FocusNode> sortDescendants(
    Iterable<FocusNode> descendants,
    FocusNode currentNode,
  ) => descendants.contains(currentNode) ? [currentNode] : _inView().take(1);

  /// Goes on from what is in view, if the row was scrolled away since.
  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final rows = _inView();
    if (rows.isEmpty || rows.contains(currentNode)) {
      return super.inDirection(currentNode, direction);
    }
    final next = direction == TraversalDirection.up ? rows.last : rows.first;
    next.requestFocus();
    return true;
  }
}
