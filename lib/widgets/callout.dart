import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';

/// Something to read before going on, which stands out from the rest of a page.
class Callout extends StatelessWidget {
  const Callout(
    this.text, {
    super.key,
    this.icon = Icons.info_outline,
    this.isWarning = false,
    this.isNews = false,
  });

  final String text;
  final IconData icon;

  /// Whether something can be lost for good.
  final bool isWarning;

  /// Whether it comes up by itself, so that screen readers say it at once.
  final bool isNews;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = isWarning
        ? colors.onErrorContainer
        : colors.onSecondaryContainer;
    return Semantics(
      container: true,
      liveRegion: isNews,
      child: Container(
        padding: const EdgeInsets.all(Gap.medium),
        decoration: BoxDecoration(
          color: isWarning ? colors.errorContainer : colors.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Icon(icon, color: ink),
            Expanded(
              child: Text(text, style: TextStyle(color: ink)),
            ),
          ],
        ),
      ),
    );
  }
}
