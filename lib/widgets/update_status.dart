import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../updates/update_download.dart';
import '../updates/update_note.dart';
import '../updates/updater.dart';
import 'action_state.dart';

/// Only a phone gets and installs an update by itself. The app on a Mac is
/// replaced by hand.
bool get canGetUpdates => defaultTargetPlatform == TargetPlatform.android;

/// Whether updates are sent from here. A release is made on a Mac.
bool get canSendUpdates => defaultTargetPlatform == TargetPlatform.macOS;

/// How large a file is. Android and macOS count in the same way.
String sizeText(int bytes) => '${(bytes / 1e6).toStringAsFixed(1)} MB';

/// What to call it in a sentence.
String get thisDeviceName => canGetUpdates ? 'This phone' : 'This Mac';

/// Whether there is an update and how far it is, in a few words.
String updateStatus(Updater updater) {
  if (!updater.isConnected) return 'Updates come through sync, which is off';
  if (updater.update case UpdateNote(:final version)) {
    if (updater.isReady) return 'Version $version is ready to install';
    if (updater.isDownloading) return 'Downloading version $version';
    if (updater.isWanted) return "Version $version isn't all here yet";
    return 'Version $version is available';
  }
  if (updater.isUnreadable) {
    return "The last update can't be read, and has to be sent again";
  }
  return updater.isBehind ? 'Another device has a newer version' : 'Up to date';
}

/// What to say about an update that didn't get here.
String? updateProblem(Object error) => switch (error) {
  UpdateDamaged() =>
    "What has arrived isn't the update that was sent, so it was deleted. Try "
        'again. If that happens once more, send it again from the Mac.',
  FileSystemException() =>
    "The update couldn't be saved on this phone. Its storage may be full. Your "
        'journal is as it was.',
  _ => explain(error),
};

/// How far the download of an update is.
class UpdateProgress extends StatelessWidget {
  const UpdateProgress({
    super.key,
    required this.update,
    required this.arrived,
  });

  final UpdateNote update;

  /// How many bytes of it are here.
  final int arrived;

  @override
  Widget build(BuildContext context) {
    // Checking all of it takes a moment.
    final hasArrived = arrived >= update.size;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        LinearProgressIndicator(
          value: arrived == 0 || hasArrived ? null : arrived / update.size,
        ),
        Text(
          hasArrived
              ? 'Checking what has arrived'
              : '${sizeText(arrived)} of ${sizeText(update.size)}',
        ),
      ],
    );
  }
}

/// How to get a newer version without any help from this one.
String get updateByHand => canGetUpdates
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
      final hasBegun =
          updater.isDownloading || updater.isWanted || updater.isReady;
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
              if (!hasBegun && update.news.isNotEmpty)
                Text(update.news, maxLines: 6, overflow: TextOverflow.ellipsis),
              if (!hasBegun && canGetUpdates) Text(sizeText(update.size)),
              if (updater.isDownloading)
                UpdateProgress(update: update, arrived: updater.arrived),
              OverflowBar(
                spacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: () {
                      if (canGetUpdates && !hasBegun) {
                        unawaited(updater.download());
                      }
                      onOpen();
                    },
                    child: Text(switch (hasBegun) {
                      _ when !canGetUpdates => 'How to update',
                      true => 'Show',
                      false => 'Update',
                    }),
                  ),
                  if (!updater.isDownloading)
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
