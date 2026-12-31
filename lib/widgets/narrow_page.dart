import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';

/// The layout of every page that asks for something: one narrow column in the
/// middle of the window, which scrolls when it doesn't fit.
class NarrowPage extends StatelessWidget {
  const NarrowPage({
    super.key,
    this.appBar,
    this.steps,
    this.picture,
    this.title,
    this.text,
    required this.children,
  });

  final PreferredSizeWidget? appBar;

  /// How far someone is, if this is one of a few pages.
  final Widget? steps;

  /// Goes with the [title], such as the icon of the app.
  final Widget? picture;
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
                  ?steps,
                  if (picture case final picture?)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: picture,
                    ),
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

/// The picture of a [NarrowPage] that isn't about the app as a whole.
class PagePicture extends StatelessWidget {
  const PagePicture(this.icon, {super.key, this.isProblem = false});

  final IconData icon;

  /// Whether the page is there because something went wrong.
  final bool isProblem;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: isProblem ? colors.errorContainer : colors.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        icon,
        size: 32,
        color: isProblem
            ? colors.onErrorContainer
            : colors.onSecondaryContainer,
      ),
    );
  }
}
