import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../updates/updater.dart';

/// Only a phone installs an update by itself. The app on a Mac is replaced by
/// hand.
bool get _isPhone => defaultTargetPlatform == TargetPlatform.android;

/// Whether updates are sent from here. A release is made on a Mac.
bool get canSendUpdates => defaultTargetPlatform == TargetPlatform.macOS;

/// How large a file is. Android and macOS count in the same way.
String sizeText(int bytes) => '${(bytes / 1e6).toStringAsFixed(1)} MB';

/// What to call it in a sentence.
String get thisDeviceName => _isPhone ? 'This phone' : 'This Mac';

/// Whether there is an update, in a few words.
String updateStatus(Updater updater) {
  if (!updater.isConnected) return 'Updates come through sync, which is off';
  if (updater.update case final update?) {
    return 'Version ${update.version} is available';
  }
  if (updater.isUnreadable) {
    return "The last update can't be read, and has to be sent again";
  }
  return updater.isBehind ? 'Another device has a newer version' : 'Up to date';
}

/// How to get a newer version without any help from this one.
String get updateByHand => _isPhone
    ? 'Connect this phone to the Mac with a cable, and install the new version '
          'from there with adb install -r. The README says how. Never uninstall '
          'Privatium for that, as it deletes the journal on this phone.'
    : 'Quit Privatium, and put the new version in its place in your '
          'Applications folder. The README says how. Your journal stays as it '
          'is.';

/// Offers an update, until it is installed or put off.
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, required this.updater, required this.onOpen});

  final Updater updater;

  /// Goes to the page of the update.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updater,
    builder: (context, _) {
      final update = updater.update;
      if (update == null || !updater.isOffered) return const SizedBox.shrink();
      return Card.outlined(
        margin: const EdgeInsets.only(bottom: 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(
                updateStatus(updater),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              // The page has all of it.
              if (update.news.isNotEmpty)
                Text(update.news, maxLines: 6, overflow: TextOverflow.ellipsis),
              OverflowBar(
                spacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: onOpen,
                    child: Text(_isPhone ? 'Update' : 'How to update'),
                  ),
                  TextButton(
                    onPressed: updater.later,
                    child: const Text('Later'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
