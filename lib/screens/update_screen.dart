import 'package:material_ui/material_ui.dart';

import '../updates/updater.dart';
import '../widgets/narrow_page.dart';
import '../widgets/update_status.dart';

/// What there is to know about a newer version of the app, and how to get it.
class UpdateScreen extends StatelessWidget {
  const UpdateScreen({super.key, required this.updater});

  final Updater updater;

  String get _text => switch (updater.installed) {
    _ when !updater.isConnected => 'You can turn it on in Settings > Sync.',
    (:final version, build: _)? when updater.update != null =>
      '$thisDeviceName still has version $version.',
    _ =>
      'To send a version to your other devices, go to Settings > Send update '
          'on the Mac.',
  };

  @override
  Widget build(BuildContext context) {
    final heading = Theme.of(context).textTheme.titleMedium;
    return ListenableBuilder(
      listenable: updater,
      builder: (context, _) => NarrowPage(
        appBar: AppBar(title: const Text('Update')),
        title: updateStatus(updater),
        text: _text,
        children: [
          if (updater.update case final update?
              when update.news.isNotEmpty) ...[
            Text("What's new", style: heading),
            Text(update.news),
          ],
          Text('How to update by hand', style: heading),
          Text(updateByHand),
        ],
      ),
    );
  }
}
