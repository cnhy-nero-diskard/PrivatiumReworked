import 'package:flutter/widgets.dart';

/// Keeps [child] as it is while it isn't shown: how far it is scrolled, and what
/// is typed in it. Until it [isShown] again, nothing can get to it, neither the
/// keys nor a screen reader.
class Kept extends StatelessWidget {
  const Kept({super.key, required this.isShown, required this.child});

  final bool isShown;
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    excluding: !isShown,
    child: TickerMode(
      enabled: isShown,
      child: Offstage(offstage: !isShown, child: child),
    ),
  );
}
