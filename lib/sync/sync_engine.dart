import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:flutter/foundation.dart' show debugPrint;

import '../updates/update_note.dart';
import '../vault/keyring.dart';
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
  /// password. Throws an [OtherJournal] if that isn't for this journal, and a
  /// [KeyringUnreadable] if it doesn't say which one it is for.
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

/// A file of a device can't be used. If it has changes, the ones after it wait.
final class UnreadableChanges extends SyncProblem {
  const UnreadableChanges(
    super.deviceId,
    this.reason, {
    this.isSnapshot = false,
  });

  final SealedFileProblem reason;

  /// Whether it is a snapshot. Then nothing waits, but there may have been
  /// changes in it that are nowhere else in the folder.
  final bool isSnapshot;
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
    this._onUpdate,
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

  /// Whether someone is leaving, so that there may not be much time.
  final bool _isLeaving;

  /// Whether someone has asked for a new snapshot.
  final bool _sendsAll;
  final void Function(SyncProgress progress)? _onProgress;

  /// Gets what there is about the newest version of the app, if that isn't what
  /// it was the last time. It is null if there is nothing any more.
  final void Function(KnownUpdate? update)? _onUpdate;
  final DateTime Function() _now;

  bool _stopped = false;

  /// What is in the shared folder, as of when this has looked, and with what it
  /// has uploaded since.
  late SyncFolder _folder;

  /// Whether this device has never synced with it, or it has been emptied since.
  late bool _isNewThere;

  /// Snapshots can take a while, so they wait if someone is leaving. But without
  /// them, no device can find its way back into a folder that was emptied.
  bool get _leavesSnapshots => _isLeaving && !_isNewThere;

  /// What there is to say about each device.
  final _clocks = <String, WrongClock>{};
  Map<String, SyncProblem> _stuck = {};

  /// A snapshot that only a newer version of the app can read.
  UnreadableChanges? _tooNew;

  /// Makes [sync] end before its next step, with a [SyncStopped].
  void stop() => _stopped = true;

  void _checkStopped() {
    if (_stopped) throw const SyncStopped();
  }

  /// Gets what the other devices have changed, and then sends what this one has.
  Future<List<SyncProblem>> sync() async {
    try {
      await _look();
      // Before all that a newer version of the app can be in the way of.
      if (!_isLeaving) await _findUpdate();
      await _syncKeyring();
      await _checkName();
      await _meetDevices();
      await _pull();
      // What is changed here can go on from something that is only in there.
      final repairs = !_leavesSnapshots && await _needsSnapshot();
      if (repairs) await _writeSnapshot();
      await _push();
      if (!_leavesSnapshots && !repairs && (_sendsAll || await _isDue())) {
        await _writeSnapshot();
      }
      return [..._stuck.values, ?await _unreadSnapshot(), ..._clocks.values];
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

  // The app itself

  /// Finds out whether another version of the app was sent. Whatever goes wrong
  /// with that, the journal counts for more, and the next sync tries again.
  Future<void> _findUpdate() async {
    try {
      final file = _folder.update;
      final known = await _journal.update();
      if (known?.md5 == file?.md5) return;
      final update = file == null ? null : await _readUpdate(file);
      // There was none before either.
      if (update == known) return;
      await _journal.rememberUpdate(update);
      _onUpdate?.call(update);
    } on SyncStopped {
      rethrow;
    } catch (error) {
      debugPrint('${error.runtimeType}');
    }
  }

  /// What [file] says, without a note if it is damaged. Null if it is for the
  /// devices of another journal, which has taken the folder.
  Future<KnownUpdate?> _readUpdate(StoredFile file) async {
    final sealed = await _read(file.name);
    UpdateNote? note;
    try {
      note = UpdateNote.open(_sealer, sealed);
    } on SealedFileException catch (error) {
      // Version 1.1.0 could leave one in the folder of another journal, where it
      // is as good as damaged.
      final isOther = error.problem == SealedFileProblem.otherKey;
      if (isOther && !await _isOurs()) return null;
    }
    return (note: note, md5: file.md5);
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
    if (there == null) {
      if (await _isOurs()) return;
      throw const KeyringUnreadable('missing in the shared folder');
    }
    if (there.md5 == _hash(_keyring.sharedKeyring())) return;
    final file = await _read(SyncFileName.keyring);
    try {
      await _keyring.mergeKeyring(file);
    } on KeyringUnreadable catch (error) {
      // If it is only damaged, the one from here takes its place.
      if (error.isNewer || !await _isOurs()) rethrow;
    }
  }

  /// Whether the journal in the folder is this one, or there is none, going by
  /// the files next to the keyring. If all of them are damaged, nobody can tell,
  /// and then it may be someone else's.
  Future<bool> _isOurs() async {
    final SyncFolder(:devices, :ops, :snapshots) = _folder;
    // Mostly the first one is enough, and these are the smallest.
    final files = [
      for (final file in devices.values) (file.name, SealedType.device),
      for (final some in ops.values)
        for (final file in some.values) (file.name, SealedType.ops),
      for (final file in snapshots) (file.name, SealedType.snapshot),
    ];
    for (final (name, type) in files) {
      final file = await _read(name);
      try {
        _sealer.openEncoded(name, type, file);
        return true;
      } on SealedFileException catch (error) {
        if (error.problem != SealedFileProblem.damaged) return false;
      }
    }
    return files.isEmpty;
  }

  static String _hash(Uint8List file) => '${md5.convert(file)}';

  // Which devices there are

  /// Finds out whether another copy of this journal goes by the same name. See
  /// [JournalSync.becomeNewDevice].
  Future<void> _checkName() async {
    final me = await _journal.deviceId();
    final there = _folder.ops[me] ?? const {};
    final last = (await _journal.cursors())[me] ?? 0;
    _isNewThere = !_folder.devices.containsKey(me);
    // Another copy may have used the name before the folder was emptied, and
    // then nothing in there says how far it got. So this always takes a new one.
    var isTaken = _isNewThere || there.keys.any((seq) => seq > last);
    for (final seq in (await _journal.uploads()).reversed) {
      final file = there[seq];
      if (file == null) continue;
      if (file.md5 == _hash(await _journal.uploadFile(seq))) {
        // That upload was only cut off after all of it had arrived. And each is
        // only sent when those before it have, so if one of them isn't there,
        // the folder was emptied in between. Then a snapshot makes up for it.
        await _journal.haveUploaded(seq);
        break;
      }
      isTaken = true;
    }
    if (isTaken) await _journal.becomeNewDevice(_sealer);
  }

  /// Tells the others what this device calls itself and which version it has,
  /// and learns the same about them.
  Future<void> _meetDevices() async {
    final me = await _journal.deviceId();
    final known = await _journal.knownDevices();
    // Again after an update of the app, or if the device has got a new name.
    if (known[me]?.info != _device ||
        known[me]?.md5 != _folder.devices[me]?.md5) {
      await _write(SyncFileName.device(me), _device.seal(_sealer, me));
      final StoredFile(:md5) = _folder.devices[me]!;
      await _journal.rememberDevice(me, _device, md5: md5);
    }
    for (final id in known.keys) {
      if (!_folder.devices.containsKey(id)) await _journal.forgetDevice(id);
    }
    for (final MapEntry(key: id, value: file) in {..._folder.devices}.entries) {
      if (id == me || known[id]?.md5 == file.md5) continue;
      final bytes = await _read(file.name);
      try {
        final info = DeviceInfo.open(_sealer, id, bytes);
        await _journal.rememberDevice(id, info, md5: file.md5);
      } on SealedFileException {
        // That is only a name. What matters is checked where it is used.
      }
    }
  }

  // From the other devices

  Future<void> _pull() async {
    if (!_leavesSnapshots) {
      // A new device gets everything at once that way. The others only need what
      // they can't get from files any more. The files that are there go on from
      // that, so it comes first.
      final isNew = _isNewThere || (await _journal.cursors()).isEmpty;
      await _addSnapshot(onlyWhatIsGone: !isNew);
    }
    await _pullChanges();
    if (_stuck.values.any((problem) => problem is MissingChanges)) {
      // Someone may be uploading right now, and what is there was listed when
      // only the later one of two files had shown up.
      await _look();
      await _pullChanges();
    }
    // It can also help with a file that is damaged.
    if (!_leavesSnapshots && await _addSnapshot()) await _pullChanges();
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
        _checkClock(await _journal.addOps(batch), from: id);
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

  /// [from] is the device whose file it was in, if that has only its changes.
  void _checkClock(Hlc? newest, {String? from}) {
    final ahead = newest?.aheadOf(_now()) ?? Duration.zero;
    if (ahead <= Hlc.mostAhead) return;
    var id = newest!.deviceId;
    // It may have had another name when it wrote that.
    if (!_folder.devices.containsKey(id)) id = from ?? id;
    if ((_clocks[id]?.ahead ?? Duration.zero) < ahead) {
      _clocks[id] = WrongClock(id, ahead);
    }
  }

  // Snapshots

  /// Adds what is in the snapshots, the newest first, if they have changes that
  /// this device hasn't read. With [onlyWhatIsGone], only if some of them are in
  /// no file. Returns whether any has.
  ///
  /// Nothing else may show that there are such changes: when the folder has been
  /// emptied, there is no gap where a device has no files left. So every snapshot
  /// is looked at once. Mostly the newest one has all that is in the others, but
  /// whoever wrote it may not have been shown one that had just been uploaded.
  Future<bool> _addSnapshot({bool onlyWhatIsGone = false}) async {
    Future<bool> hasNews(Map<String, int> covers) async {
      final cursors = await _journal.cursors();
      return covers.entries.any((device) {
        final MapEntry(key: id, value: last) = device;
        for (var seq = (cursors[id] ?? 0) + 1; seq <= last; seq++) {
          if (!onlyWhatIsGone || !_folder.hasOps(id, seq)) return true;
        }
        return false;
      });
    }

    var hasAdded = false;
    var hasNewer = false;
    final known = await _journal.snapshots();
    for (final file in _folder.snapshots) {
      if (known.containsKey(file.name)) {
        final covers = known[file.name];
        if (covers != null) hasNewer = true;
        // It is damaged, or there is nothing new in it.
        if (covers == null || !await hasNews(covers)) continue;
      }
      final snapshot = await _readSnapshot(file, hasNewer: hasNewer);
      if (snapshot != null) hasNewer = true;
      if (snapshot != null && await hasNews(snapshot.covers)) {
        await _addAll(snapshot);
        hasAdded = true;
      }
    }
    return hasAdded;
  }

  Future<void> _addAll(Snapshot snapshot) async {
    final me = await _journal.deviceId();
    if ((snapshot.covers[me] ?? 0) > ((await _journal.cursors())[me] ?? 0)) {
      // As in _checkName: the next number for a file is taken.
      await _journal.becomeNewDevice(_sealer);
      await _meetDevices();
    }
    _checkClock(
      await _journal.addSnapshot(snapshot, checkStopped: _checkStopped),
    );
  }

  /// Null if it can't be used. Then the others have to do, and the files with
  /// changes.
  ///
  /// If one is damaged that [hasNewer] ones after it, someone may have settled for
  /// that long ago. So a device that comes across it now doesn't bring it up.
  Future<Snapshot?> _readSnapshot(
    StoredFile file, {
    required bool hasNewer,
  }) async {
    final bytes = await _read(file.name);
    Snapshot? snapshot;
    try {
      snapshot = await Snapshot.open(_sealer, file.name, bytes);
    } on SealedFileException catch (error) {
      if (error.problem == SealedFileProblem.newerVersion) {
        // That one will want to look at it again, so it isn't remembered.
        _tooNew ??= UnreadableChanges(
          SyncFileName.deviceOfSnapshot(file.name),
          error.problem,
          isSnapshot: true,
        );
        return null;
      }
    }
    _checkStopped();
    await _journal.rememberSnapshot(
      file.name,
      snapshot?.covers ?? (hasNewer ? const {} : null),
    );
    return snapshot;
  }

  /// The newest snapshot that can't be read, or null if nothing can be missing
  /// because of that.
  ///
  /// There may have been something in it that only the device knows that wrote
  /// it. So this doesn't go away until that has sent another one, or someone has
  /// settled for what there is here.
  Future<UnreadableChanges?> _unreadSnapshot() async {
    if (_tooNew case final tooNew?) return tooNew;
    final known = await _journal.snapshots();
    final haveSentAnother = <String>{};
    for (final StoredFile(:name) in _folder.snapshots) {
      final id = SyncFileName.deviceOfSnapshot(name);
      if (!known.containsKey(name) || known[name] != null) {
        haveSentAnother.add(id);
      } else if (!haveSentAnother.contains(id)) {
        return UnreadableChanges(
          id,
          SealedFileProblem.damaged,
          isSnapshot: true,
        );
      }
    }
    return null;
  }

  Future<void> _writeSnapshot() async {
    final (:name, :file, :covers) = await _journal.sealSnapshot(
      _sealer,
      checkStopped: _checkStopped,
    );
    await _write(name, file);
    await _journal.rememberSnapshot(name, covers);
    // The devices that know more than this one see that, and add to it.
    if (_sendsAll) await _journal.settleForSnapshots();
  }

  /// Whether files are gone that this device has read or uploaded, and that the
  /// newest snapshot doesn't cover. A damaged one covers nothing.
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
    final known = await _journal.snapshots();
    // Only a newer version of the app knows, if this one doesn't.
    if (!known.containsKey(newest.name)) return false;
    return isLost(known[newest.name] ?? const {});
  }

  /// Whether it is time for a new snapshot. It goes by the times of the service,
  /// as the clock here may be wrong.
  Future<bool> _isDue() async {
    // This one wouldn't be complete.
    if (_stuck.isNotEmpty || await _unreadSnapshot() != null) return false;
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
