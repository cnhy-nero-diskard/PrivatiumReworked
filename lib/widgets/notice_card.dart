import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';
import 'progress.dart';

/// Something to know or to do, between other things on a page.
class NoticeCard extends StatelessWidget {
  /// With a few [actions] to choose from, if there is anything to do.
  const NoticeCard({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
    this.picture,
    this.margin = _below,
  }) : isUrgent = false,
       isWorking = false,
       icon = null,
       onTap = null;

  /// With one thing to do, for which all of it can be pressed. The [icon] says
  /// what that is, and it is an arrow if it opens a page.
  NoticeCard.button({
    super.key,
    required this.title,
    required String text,
    this.isUrgent = false,
    this.isWorking = false,
    this.picture,
    IconData this.icon = Icons.chevron_right,
    required VoidCallback this.onTap,
    this.margin = _below,
  }) : children = [Text(text)],
       actions = const [];

  static const _below = EdgeInsets.only(bottom: Gap.medium);

  final String title;
  final List<Widget> children;
  final List<Widget> actions;

  /// Whether something is lost, or may be soon. Then it can't be overlooked, and
  /// screen readers say it at once.
  final bool isUrgent;

  /// Whether what it does is going on already. It can't be pressed until then.
  final bool isWorking;

  /// What it is about, next to the [title]. What is urgent has one of its own.
  final IconData? picture;
  final IconData? icon;
  final VoidCallback? onTap;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final onTap = this.onTap;
    if (onTap == null) {
      return Card.outlined(
        margin: margin,
        child: Padding(
          padding: const EdgeInsets.all(Gap.medium),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Gap.small,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  if (picture case final picture?)
                    Icon(picture, color: colors.onSurfaceVariant),
                  Expanded(
                    child: Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                ],
              ),
              ...children,
              if (actions.isNotEmpty)
                OverflowBar(
                  spacing: Gap.small,
                  overflowSpacing: Gap.small,
                  children: actions,
                ),
            ],
          ),
        ),
      );
    }
    final tile = ListTile(
      leading: switch (picture) {
        _ when isUrgent => const Icon(Icons.error_outline),
        final picture? => Icon(picture),
        null => null,
      },
      textColor: isUrgent ? colors.onErrorContainer : null,
      iconColor: isUrgent ? colors.onErrorContainer : null,
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
      trailing: isWorking ? const WorkingIcon(label: 'Trying') : Icon(icon),
      onTap: isWorking ? null : onTap,
    );
    return isUrgent
        ? Card.filled(
            margin: margin,
            color: colors.errorContainer,
            // Inside, as the card is something of its own to a screen reader.
            child: Semantics(liveRegion: true, child: tile),
          )
        : Card.outlined(margin: margin, child: tile);
  }
}
