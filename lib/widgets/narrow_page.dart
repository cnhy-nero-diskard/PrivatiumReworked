import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';

/// The layout of every page that asks for something: one narrow column in the
/// middle of the window, which scrolls when it doesn't fit.
class NarrowPage extends StatelessWidget {
  const NarrowPage({
    super.key,
    this.appBar,
    this.title,
    this.text,
    required this.children,
  });

  final PreferredSizeWidget? appBar;
  final String? title;
  final String? text;

  /// Placed under each other with a gap in between.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    return Scaffold(
      appBar: appBar,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: PageWidth.form),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  if (title case final title?)
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(title, style: styles.headlineSmall),
                    ),
                  if (text case final text?)
                    Text(text, style: styles.bodyLarge),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
