import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../sync/storage.dart';
import '../updates/app_installer.dart';
import '../updates/github_releases.dart';
import '../updates/update_download.dart';
import '../updates/update_note.dart';
import '../updates/updater.dart';
import 'action_state.dart';
import 'notice_card.dart';
import 'progress.dart';
import 'section.dart';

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
  if (!updater.isConnected) {
    return updater.canLookOnGitHub
        ? 'Not looking for updates'
        : 'Not looking for updates, as sync is off';
  }
  if (updater.installing case final version?) {
    return 'About to install version $version';
  }
  if (updater.update case UpdateNote(:final version)) {
    if (updater.isReady) return 'Version $version is ready to install';
    if (updater.isDownloading) return 'Downloading version $version';
    if (updater.isWanted) return "Version $version isn't all here yet";
    return 'Version $version is available';
  }
  if (updater.isLooking) return 'Looking for updates';
  if (updater.isUnreadable) {
    return "The last update can't be read, and has to be sent again";
  }
  if (updater.isBehind) return 'Another device has a newer version';
  return updater.hasAnswer ? 'Up to date' : 'No answer from GitHub yet';
}

/// What to say if [Updater.lookNow] got no answer.
String lookProblem(Object error) => switch (error) {
  StorageException(problem: StorageProblem.offline) => _noGitHub,
  _ =>
    "GitHub didn't say which version is the newest. Try again later, or look at "
        "the releases in this phone's browser.",
};

const _noGitHub =
    "GitHub can't be reached right now. Check your connection, and try again.";

/// What to say about an update that didn't get here, or wasn't installed. Nobody
/// can do anything on the Mac about one from GitHub.
String? updateProblem(Object error, {bool isFromGitHub = false}) =>
    (isFromGitHub ? _gitHubProblem(error) : null) ?? _problem(error);

/// Null if it is the same for every update.
String? _gitHubProblem(Object error) => switch (error) {
  UpdateDamaged() =>
    "What has arrived isn't the update that was announced, so it was deleted. "
        'Try again. If that happens once more, wait for the next version.',
  StorageException(problem: StorageProblem.missing) =>
    "This version isn't on GitHub any more, so Privatium has asked there for "
        'the newest one again. Wait for the next version if this one is still '
        'here.',
  StorageException(problem: StorageProblem.offline) => _noGitHub,
  StorageException() =>
    "GitHub didn't send this version. Try again later, or download it in this "
        "phone's browser.",
  NotInstalled(:final problem) => switch (problem) {
    InstallProblem.otherApp =>
      "What GitHub has sent isn't Privatium, so it was deleted. Wait for the "
          'next version.',
    InstallProblem.otherBuild =>
      "What GitHub has sent isn't a newer version of Privatium, so it was "
          'deleted. Wait for the next version.',
    InstallProblem.otherKey =>
      "This update wasn't built with the signing key of your Privatium, so it "
          'was deleted. Wait for the next version. Never uninstall Privatium '
          'to install this one anyway, as that deletes the journal on this '
          'phone.',
    InstallProblem.unreadable =>
      "Android can't read this update, so it was deleted. Try again. If that "
          'happens once more, wait for the next version.',
    _ => null,
  },
  _ => null,
};

String? _problem(Object error) => switch (error) {
  NotInstalled(:final problem, :final message) => _whyNotInstalled(
    problem,
    message,
  ),
  UpdateDamaged() =>
    "What has arrived isn't the update that was sent, so it was deleted. Try "
        'again. If that happens once more, send it again from the Mac.',
  StorageException(problem: StorageProblem.missing) =>
    'The update is gone from your Google Drive. If it still is after the next '
        'sync, send it again from the Mac.',
  FileSystemException() =>
    "The update couldn't be saved on this phone. Its storage may be full. Your "
        'journal is as it was.',
  _ => explain(error),
};

String _whyNotInstalled(
  InstallProblem problem,
  String? message,
) => switch (problem) {
  InstallProblem.notSaved =>
    "Nothing was installed, because something that is open can't be saved. "
        '$message',
  InstallProblem.onlyInMemory =>
    "Nothing was installed. Some of your last changes aren't saved yet, and "
        'would be lost. Save them on the home page first.',
  InstallProblem.notClosed =>
    'Nothing was installed, because the file with your journal is still in '
        'use. Close Privatium and open it again, and then try once more.',
  InstallProblem.otherApp =>
    "What was sent isn't Privatium, so it was deleted. Send the right file "
        'from the Mac. It needs a higher build number.',
  InstallProblem.otherBuild =>
    "What was sent isn't a newer version of Privatium, so it was deleted. "
        'Send the right file from the Mac. It needs a higher build number.',
  InstallProblem.otherKey =>
    "This update wasn't built with the signing key of your Privatium, so it "
        'was deleted. Build it with that key and a higher build number, and '
        'send that one. Never uninstall Privatium to install it anyway, as '
        'that deletes the journal on this phone.',
  InstallProblem.unreadable =>
    "Android can't read this update, so it was deleted. Try again. If that "
        'happens once more, build it again with a higher build number, and '
        'send that one from the Mac.',
  InstallProblem.gone =>
    "The update isn't on this phone any more. Android deletes such files "
        'when it needs the space. Try again to download it.',
  InstallProblem.noSpace =>
    'There is too little space on this phone to install the update. Free '
        'some, and try again. Your journal is as it was.',
  InstallProblem.cancelled =>
    'Nothing was installed. You can try again at any time.',
  InstallProblem.blocked =>
    'Android has blocked the update. That can be a setting of this phone, or '
        "Play Protect, which asks about versions that it hasn't seen before. "
        'You can try again, and let it scan the app. That sends the app to '
        'Google, but nothing of your journal.',
  InstallProblem.unverified =>
    "Android couldn't verify who has made this version, so nothing was "
        "installed. Either this phone couldn't connect to check that, or "
        "Privatium isn't registered with Google for the key that it is "
        'signed with.',
  InstallProblem.systemTooOld =>
    'This version needs a newer Android than the one on this phone.',
  InstallProblem.other =>
    "Android couldn't install the update. It says: ${message ?? 'nothing'}",
};

/// Whether another try is likely to end like the last one, so that only the way
/// by hand is left.
bool isUpToHand(Object error) => switch (error) {
  NotInstalled(:final problem) => const {
    InstallProblem.blocked,
    InstallProblem.unverified,
    InstallProblem.other,
  }.contains(problem),
  _ => false,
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
        WorkingBar(
          label: 'Getting the update',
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
    ? "Open ${GithubReleases.page} in this phone's browser, download the APK "
          'and open it. Or connect this phone to the Mac with a cable, and '
          'install the new version from there with adb install -r. The README '
          'says how. Never uninstall Privatium for that, as it deletes the '
          'journal on this phone.'
    : 'Quit Privatium, and put the new version in its place in your '
          'Applications folder. The README says how. Your journal stays as it '
          'is.';

/// Says what is new, once after an update.
class NewsCard extends StatelessWidget {
  const NewsCard({super.key, required this.updater});

  final Updater updater;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updater,
    builder: (context, _) {
      final news = updater.news;
      if (news.isEmpty) return const SizedBox.shrink();
      return NoticeCard(
        title: 'Privatium is now version ${updater.installed!.version}',
        picture: Icons.auto_awesome_outlined,
        actions: [
          TextButton(onPressed: updater.closeNews, child: const Text('OK')),
        ],
        children: [
          for (final (:version, :news) in news) ...[
            // Only if someone has skipped one.
            if (updater.news.length > 1) SectionTitle('New in $version'),
            Text(news),
          ],
        ],
      );
    },
  );
}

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
      return NoticeCard(
        title: updateStatus(updater),
        picture: Icons.new_releases_outlined,
        actions: [
          FilledButton.tonal(
            onPressed: () {
              if (canGetUpdates && !hasBegun) unawaited(updater.download());
              onOpen();
            },
            child: Text(switch (hasBegun) {
              _ when !canGetUpdates => 'How to update',
              true => 'Show',
              false => 'Update',
            }),
          ),
          if (!updater.isDownloading)
            TextButton(onPressed: updater.later, child: const Text('Later')),
        ],
        children: [
          // The page has all of it.
          if (!hasBegun && update.news.isNotEmpty)
            Text(update.news, maxLines: 6, overflow: TextOverflow.ellipsis),
          if (!hasBegun && canGetUpdates) Text(sizeText(update.size)),
          if (updater.isDownloading)
            UpdateProgress(update: update, arrived: updater.arrived),
        ],
      );
    },
  );
}
