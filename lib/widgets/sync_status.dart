import 'package:material_ui/material_ui.dart';

import '../data/day.dart';
import '../sync/sealed_file.dart';
import '../sync/storage.dart';
import '../sync/sync.dart';
import '../sync/sync_engine.dart';
import 'action_state.dart';
import 'dates.dart';
import 'progress.dart';

/// What sync is doing, or how the last one went, in a few words.
String syncStatus(BuildContext context, Sync sync) {
  if (sync.progress case (:final isSending, :final part)?) {
    final percent = (part * 100).round();
    return isSending
        ? 'Sending changes: $percent%'
        : 'Getting changes: $percent%';
  }
  if (sync.isRunning) return 'Syncing…';
  final last = lastSync(context, sync);
  return switch (sync.failure) {
    null => last,
    final failure when _isOffline(failure) =>
      "Google Drive can't be reached. $last",
    _ => "Couldn't sync. $last",
  };
}

/// When everything was the same on this device and in the shared folder.
String lastSync(BuildContext context, Sync sync) => switch (sync.lastDone) {
  null => 'Not synced yet',
  final time => 'Synced ${momentText(context, time)}',
};

/// Such as "at 10:12 AM", with the day in front if that isn't today.
String momentText(BuildContext context, DateTime moment) {
  final time = moment.toLocal();
  final at = 'at ${timeText(context, ClockTime.of(time))}';
  final day = Day.of(time);
  return day == Day.of(DateTime.now())
      ? at
      : '${shortDayText(context, day)} $at';
}

/// That passes by itself, and until then nobody has to do anything.
bool _isOffline(Object failure) =>
    failure is StorageException && failure.problem == StorageProblem.offline;

/// Something that someone should do something about.
typedef SyncNotice = ({Object about, String title, String text});

List<SyncNotice> syncNotices(Sync sync) => [
  if (sync.failure case final failure? when !_isOffline(failure))
    (
      about: failure,
      title: sync.isOn
          ? "Couldn't sync"
          : "Couldn't put your journals together",
      text: explain(failure) ?? '',
    ),
  for (final problem in sync.problems)
    _notice(problem, sync.devices[problem.deviceId]?.name ?? 'another device'),
];

SyncNotice _notice(SyncProblem problem, String device) => switch (problem) {
  MissingChanges() => (
    about: problem,
    title: 'Some changes are missing',
    text:
        'A file from $device is gone from Google Drive, so what was written '
        "there since isn't here yet. Open Privatium on $device, and it sends "
        'what is missing.',
  ),
  UnreadableChanges(reason: SealedFileProblem.newerVersion) => (
    about: problem,
    title: 'Update Privatium on this device',
    text: "$device has a newer version, and this one can't read what it sends.",
  ),
  UnreadableChanges(isSnapshot: true) => (
    about: problem,
    title: 'Some changes may be missing',
    text:
        "A file from $device can't be opened. All of it may be in other files "
        'too, but only that device can tell. Go to Settings > Sync there, and '
        "choose Send everything again. If you don't have it any more, do that "
        'here.',
  ),
  UnreadableChanges() => (
    about: problem,
    title: 'Some changes are damaged',
    text:
        "A file from $device can't be opened, so nothing in it was used. On "
        '$device, go to Settings > Sync, and choose Send everything again.',
  ),
  WrongClock(:final ahead) => (
    about: problem,
    title: 'Check your clocks',
    text:
        'The one of $device was ${_lengthText(ahead)} ahead of the one here. '
        'If an entry is changed on both, the later change counts, so both '
        'clocks have to be right.',
  ),
};

/// Such as "2 hours".
String _lengthText(Duration time) {
  final (count, unit) = switch (time) {
    Duration(inDays: > 1) => (time.inDays, 'day'),
    Duration(inMinutes: >= 90) => ((time.inMinutes / 60).round(), 'hour'),
    _ => (time.inMinutes, 'minute'),
  };
  return '$count $unit${count == 1 ? '' : 's'}';
}

/// The icon of a button that syncs, which turns while that is going on.
class SyncIcon extends StatelessWidget {
  const SyncIcon(this.sync, {super.key});

  final Sync sync;

  @override
  Widget build(BuildContext context) => sync.isRunning
      ? const Padding(
          padding: EdgeInsets.all(2),
          child: WorkingIcon(label: 'Syncing'),
        )
      : Icon(sync.failure == null ? Icons.sync : Icons.sync_problem);
}
