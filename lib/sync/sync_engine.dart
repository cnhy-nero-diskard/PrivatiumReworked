import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;

import 'hlc.dart';
import 'journal_sync.dart';
import 'sealed_file.dart';
import 'storage.dart';
import 'sync_files.dart';

/// keyring.enc, as sync has to do with it.
abstract interface class SyncedKeyring {
  /// The file that the other devices should find.
  Uint8List sharedKeyring();

  /// Takes over what another device has changed in [shared], such as the
  /// password. Throws an [OtherJournal] if that isn't for this journal.
  Future<void> mergeKeyring(Uint8List shared);
}

/// The shared folder has a journal in it that isn't this one.
final class OtherJournal implements Exception {
  const OtherJournal();

  @override
  String toString() => 'OtherJournal';
}

/// Something that keeps the journal from being complete, or that someone should
/// look at, although everything else has synced.
sealed class SyncProblem {
  const SyncProblem(this.deviceId);

  /// The device that it is about.
  final String deviceId;
}

/// A file with changes of a device is gone. The ones after it wait, as nothing
/// may be skipped.
final class MissingChanges extends SyncProblem {
  const MissingChanges(super.deviceId);
}

/// A file with changes of a device can't be used. The ones after it wait.
final class UnreadableChanges extends SyncProblem {
  const UnreadableChanges(super.deviceId, this.reason);

  final SealedFileProblem reason;
}

/// The clock of a device was this far ahead of the one here, or the one here is
/// behind. Its changes have been added all the same.
final class WrongClock extends SyncProblem {
  const WrongClock(super.deviceId, this.ahead);

  final Duration ahead;
}

/// How far a sync is, from 0 to 1, while it gets files or sends them.
typedef SyncProgress = ({bool isSending, double part});

/// Brings the journal and the shared folder in step once, by the plan's Sync
/// steps.
///
/// It can be cut off at any point, by a lost connection or by [stop]. What it
/// did until then counts, and the next one goes on from there.
final class SyncEngine {
  SyncEngine({
    required this._journal,
    required this._sealer,
    required this._storage,
    required this._keyring,
    required this._device,
    this._isLeaving = false,
    this._sendsAll = false,
    this._onProgress,
    this._now = DateTime.now,
  });

  /// After so many files with changes, or after so long, it is time for a new
  /// snapshot.
  static const _filesPerSnapshot = 500;
  static const _timePerSnapshot = Duration(days: 30);

  final JournalSync _journal;
  final FileSealer _sealer;
  final SyncStorage _storage;
  final SyncedKeyring _keyring;
  final DeviceInfo _device;

  /// Snapshots can take a while, so they wait if someone is leaving.
  final bool _isLeaving;

  /// Whether someone has asked for a new snapshot.
  final bool _sendsAll;
  final void Function(SyncProgress progress)? _onProgress;
  final DateTime Function() _now;

  bool _stopped = false;

  /// What is in the shared folder, as of when this has looked, and with what it
  /// has uploaded since.
  late SyncFolder _folder;

  /// What there is to say about each device.
  final _clocks = <String, WrongClock>{};
  Map<String, SyncProblem> _stuck = {};
  UnreadableChanges? _unread;

  /// Makes [sync] end before its next step, with a [SyncStopped].
  void stop() => _stopped = true;

  void _checkStopped() {
    if (_stopped) throw const SyncStopped();
  }

  /// Gets what the other devices have changed, and then sends what this one has.
  Future<List<SyncProblem>> sync() async {
    try {
      await _look();
      await _syncKeyring();
      await _checkName();
      await _meetDevices();
      await _pull();
      await _push();
      if (!_isLeaving) await _writeSnapshot();
      return [..._stuck.values, ?_unread, ..._clocks.values];
    } catch (_) {
      // When the journal closes, all kinds of things fail.
      _checkStopped();
      rethrow;
    }
  }

  // Every call to the storage goes through one of these.

  Future<void> _look() async {
    _checkStopped();
    _folder = SyncFolder(await _storage.list());
    _checkStopped();
  }

  Future<Uint8List> _read(String name) async {
    _checkStopped();
    final file = await _storage.read(name);
    _checkStopped();
    return file;
  }

  Future<void> _write(String name, Uint8List file) async {
    _checkStopped();
    _folder.add(await _storage.write(name, file));
    _checkStopped();
  }

  // The password and the recovery code

  Future<void> _syncKeyring() async {
    final there = _folder.keyring;
    await _mergeKeyring();
    final file = _keyring.sharedKeyring();
    if (there?.md5 == _hash(file)) return;
    await _write(SyncFileName.keyring, file);
    if (there != null) return;
    // Two devices can do this at the same time, each with a journal of its own.
    // Then the first one counts.
    await _look();
    await _mergeKeyring();
  }

  Future<void> _mergeKeyring() async {
    final there = _folder.keyring;
    if (there == null || there.md5 == _hash(_keyring.sharedKeyring())) return;
    await _keyring.mergeKeyring(await _read(SyncFileName.keyring));
  }

  static String _hash(Uint8List file) => '${md5.convert(file)}';

  // Which devices there are

  /// Finds out whether another copy of this journal goes by the same name. See
  /// [JournalSync.becomeNewDevice].
  Future<void> _checkName() async {
    final me = await _journal.deviceId();
    final there = _folder.ops[me] ?? const {};
    final last = (await _journal.cursors())[me] ?? 0;
    var isTaken = there.keys.any((seq) => seq > last);
    for (final seq in await _journal.uploads()) {
      final file = there[seq];
      if (file == null) continue;
      if (file.md5 != _hash(await _journal.uploadFile(seq))) {
        isTaken = true;
        break;
      }
      // That upload was only cut off after all of it had arrived.
      await _journal.haveUploaded(seq);
    }
    if (isTaken) await _journal.becomeNewDevice(_sealer);
  }

  /// Tells the others what this device calls itself, and learns what they do.
  Future<void> _meetDevices() async {
    final me = await _journal.deviceId();
    if (!_folder.devices.containsKey(me)) {
      await _write(SyncFileName.device(me), _device.seal(_sealer, me));
    }
    final known = await _journal.devices();
    if (!known.containsKey(me)) await _journal.rememberDevice(me, _device);
    for (final id in [..._folder.devices.keys]) {
      if (id == me || known.containsKey(id)) continue;
      final file = await _read(SyncFileName.device(id));
      try {
        await _journal.rememberDevice(id, DeviceInfo.open(_sealer, id, file));
      } on SealedFileException {
        // That is only a name. What matters is checked where it is used.
      }
    }
  }

  // From the other devices

  Future<void> _pull() async {
    // A new device gets everything at once that way.
    final isNew = (await _journal.cursors()).isEmpty;
    if (isNew) await _addSnapshot();
    await _pullChanges();
    if (_stuck.values.any((problem) => problem is MissingChanges)) {
      // Someone may be uploading right now, and what is there was listed when
      // only the later one of two files had shown up.
      await _look();
      await _pullChanges();
    }
    if (!isNew && !_isLeaving && await _addSnapshot()) await _pullChanges();
  }

  /// Reads the files with changes that come next, as far as that goes, and finds
  /// out what is in the way of those after it.
  ///
  /// They are read in the order that they were uploaded, whichever device they
  /// are from. So a version comes after the one that it was made from.
  Future<void> _pullChanges() async {
    _stuck = {};
    final cursors = await _journal.cursors();
    final others = {..._folder.ops}..remove(await _journal.deviceId());
    int unread(String id) =>
        others[id]!.keys.where((seq) => seq > (cursors[id] ?? 0)).length;

    final all = others.keys.fold(0, (sum, id) => sum + unread(id));
    for (var done = 0; done < all; done++) {
      _onProgress?.call((isSending: false, part: done / all));
      ({String id, int seq, StoredFile file})? next;
      for (final id in others.keys) {
        final seq = (cursors[id] ?? 0) + 1;
        final file = others[id]![seq];
        if (file == null || _stuck.containsKey(id)) continue;
        if (next == null || file.addedAt.isBefore(next.file.addedAt)) {
          next = (id: id, seq: seq, file: file);
        }
      }
      if (next == null) break;
      final (:id, :seq, :file) = next;
      try {
        final bytes = await _read(file.name);
        final batch = OpsBatch.open(_sealer, bytes, deviceId: id, seq: seq);
        _checkClock(await _journal.addOps(batch));
        cursors[id] = seq;
      } on SealedFileException catch (error) {
        _stuck[id] = UnreadableChanges(id, error.problem);
      } on StorageException catch (error) {
        if (error.problem != StorageProblem.missing) rethrow;
        _stuck[id] = MissingChanges(id);
      }
    }
    for (final id in others.keys) {
      if (unread(id) > 0) _stuck[id] ??= MissingChanges(id);
    }
  }

  void _checkClock(Hlc? newest) {
    final ahead = newest?.aheadOf(_now()) ?? Duration.zero;
    if (ahead <= Hlc.mostAhead) return;
    final id = newest!.deviceId;
    if ((_clocks[id]?.ahead ?? Duration.zero) < ahead) {
      _clocks[id] = WrongClock(id, ahead);
    }
  }

  // Snapshots

  /// Adds what is in the newest snapshot, if it has changes that this device
  /// hasn't read. Returns whether it has.
  ///
  /// After [_pullChanges], those are changes that there is no other way to get,
  /// because a file is missing or damaged. Nothing else may show that: when the
  /// folder has been emptied, there is no gap where a device has no files left.
  /// So every new snapshot is looked at once.
  Future<bool> _addSnapshot() async {
    final file = _folder.snapshots.firstOrNull;
    if (file == null) return false;
    final known = await _journal.coversOf(file.name);
    if (known != null && !await _hasNews(known)) return false;
    final snapshot = await _readSnapshot(file);
    if (snapshot == null || !await _hasNews(snapshot.covers)) return false;
    final me = await _journal.deviceId();
    if (await _hasNews({me: snapshot.covers[me] ?? 0})) {
      // As in _checkName: the next number for a file is taken.
      await _journal.becomeNewDevice(_sealer);
    }
    _checkClock(await _journal.addSnapshot(snapshot));
    return true;
  }

  Future<bool> _hasNews(Map<String, int> covers) async {
    final cursors = await _journal.cursors();
    return covers.entries.any(
      (device) => device.value > (cursors[device.key] ?? 0),
    );
  }

  /// Null if it can't be used. Then the files with changes have to do.
  Future<Snapshot?> _readSnapshot(StoredFile file) async {
    final bytes = await _read(file.name);
    Snapshot? snapshot;
    try {
      snapshot = await Snapshot.open(_sealer, file.name, bytes);
    } on SealedFileException catch (error) {
      final id = SyncFileName.deviceOfSnapshot(file.name);
      _unread = UnreadableChanges(id, error.problem);
      // A newer version of the app will want to look at it again.
      if (error.problem == SealedFileProblem.newerVersion) return null;
    }
    _checkStopped();
    await _journal.rememberSnapshot(file.name, snapshot?.covers ?? const {});
    return snapshot;
  }

  /// Writes a snapshot if it is time for one, or if files are gone that the last
  /// one doesn't cover.
  Future<void> _writeSnapshot() async {
    final isDue = _stuck.isEmpty && _unread == null && _isTimeForSnapshot();
    if (!isDue && !_sendsAll && !await _needsSnapshot()) return;
    final (:name, :file, :covers) = await _journal.sealSnapshot(_sealer);
    await _write(name, file);
    await _journal.rememberSnapshot(name, covers);
  }

  /// Whether files are gone that this device has read or uploaded, and that the
  /// newest snapshot doesn't cover.
  Future<bool> _needsSnapshot() async {
    final cursors = await _journal.cursors();
    final me = await _journal.deviceId();
    final waiting = {...await _journal.uploads()};
    bool isLost(Map<String, int> covers) => cursors.entries.any((device) {
      final MapEntry(key: id, value: last) = device;
      for (var seq = (covers[id] ?? 0) + 1; seq <= last; seq++) {
        if (id == me && waiting.contains(seq)) continue;
        if (!_folder.hasOps(id, seq)) return true;
      }
      return false;
    });

    if (!isLost(const {})) return false;
    final newest = _folder.snapshots.firstOrNull;
    if (newest == null) return true;
    final covers = await _journal.coversOf(newest.name);
    // Only a newer version of the app knows, if this one doesn't.
    return covers != null && isLost(covers);
  }

  /// Goes by the times of the service, as the clock here may be wrong.
  bool _isTimeForSnapshot() {
    final last = _folder.snapshots.firstOrNull?.addedAt;
    final since = [
      for (final files in _folder.ops.values)
        for (final file in files.values)
          if (last == null || file.addedAt.isAfter(last)) file.addedAt,
    ]..sort();
    if (since.isEmpty) return false;
    return since.length >= _filesPerSnapshot ||
        since.last.difference(last ?? since.first) >= _timePerSnapshot;
  }

  // From this device

  Future<void> _push() async {
    // Without what is changed from now on, or this might never end while someone
    // is writing.
    final last = await _journal.lastWaiting() ?? 0;
    final all = await _journal.countWaiting(last);
    do {
      final left = await _journal.countWaiting(last);
      if (all > 0) {
        _onProgress?.call((isSending: true, part: 1 - left / all));
      }
      for (final seq in await _journal.uploads()) {
        final name = SyncFileName.ops(await _journal.deviceId(), seq);
        await _write(name, await _journal.uploadFile(seq));
        await _journal.haveUploaded(seq);
      }
    } while (await _journal.sealNext(_sealer, last: last));
  }
}

/// [SyncEngine.stop] has ended it.
final class SyncStopped implements Exception {
  const SyncStopped();

  @override
  String toString() => 'SyncStopped';
}
