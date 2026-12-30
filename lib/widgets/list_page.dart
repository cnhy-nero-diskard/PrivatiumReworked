import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';

/// The layout of every page with things to choose or to open, below each other.
class ListPage extends StatelessWidget {
  const ListPage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: PageWidth.list),
        child: ListView(children: children),
      ),
    ),
  );
}
