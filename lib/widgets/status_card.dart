import 'package:material_ui/material_ui.dart';

import 'journal_theme.dart';

/// How something is that goes on by itself, such as sync.
enum Status {
  /// It can't be used now, and that isn't a failure: it is off, or there is no
  /// connection.
  unavailable,

  /// Nothing happens until someone does something.
  idle,

  /// It has all worked out.
  done,

  /// It is going on right now.
  working,

  /// It has failed.
  failed,
}

/// How something is right now, at the top of the page about it, with what can be
/// done about it. It looks the same for everything, so that a glance is enough.
class StatusCard extends StatelessWidget {
  const StatusCard({
    super.key,
    required this.status,
    required this.icon,
    required this.title,
    this.children = const [],
    this.actions = const [],
    this.margin = const EdgeInsets.all(Gap.medium),
  });

  final Status status;

  /// A picture for it, which says nothing that the [title] doesn't.
  final IconData icon;

  /// What there is to say about it in a few words. Screen readers say it again
  /// whenever it changes, so nothing that counts up belongs in here.
  final String title;

  /// The rest, such as why, and how far it is.
  final List<Widget> children;

  /// What can be done now, the most likely first.
  final List<Widget> actions;

  /// None on a page that has its own.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (paper, ink) = switch (status) {
      Status.unavailable ||
      Status.idle => (colors.surfaceContainer, colors.onSurface),
      Status.done => (colors.secondaryContainer, colors.onSecondaryContainer),
      Status.working => (colors.primaryContainer, colors.onPrimaryContainer),
      Status.failed => (colors.errorContainer, colors.onErrorContainer),
    };
    return Padding(
      padding: margin,
      child: Material(
        color: paper,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: ink),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Icon(icon, size: 32, color: ink),
                ),
                Semantics(
                  container: true,
                  header: true,
                  liveRegion: true,
                  child: Text(
                    title,
                    style: theme.textTheme.headlineSmall!.copyWith(color: ink),
                  ),
                ),
                ...children,
                if (actions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.tiny),
                    child: Wrap(
                      spacing: Gap.small,
                      runSpacing: Gap.small,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: actions,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
