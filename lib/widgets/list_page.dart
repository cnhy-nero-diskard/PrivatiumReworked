import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';
import 'one_line.dart';

/// The layout of every page with things to choose or to open, below each other.
/// All of them are always there, unlike in a list that makes only those in view:
/// Tab gets to each, and how far the page scrolls never changes on the way.
class ListPage extends StatelessWidget {
  const ListPage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: OneLine(title)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: PageWidth.list),
        child: SizedBox(
          height: double.infinity,
          child: SingleChildScrollView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    ),
  );
}
