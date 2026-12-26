import 'dart:async';

import 'package:flutter/widgets.dart';

import 'lock_alarm.dart';
import 'vault.dart';

/// Locks the vault once the app has been in the background for
/// [Vault.autoLockAfter]. That goes for setup too, which shows the recovery
/// code.
///
/// "In the background" is any state but resumed. On macOS that includes a
/// window that is still visible while another app is being used.
final class AutoLock with WidgetsBindingObserver {
  AutoLock(this._vault, {this._alarm, this._clock = DateTime.now});

  /// How often to look at the clock while in the background. One long timer
  /// wouldn't do: timers stand still while a computer sleeps, and the clock
  /// doesn't.
  static const _interval = Duration(seconds: 10);

  final Vault _vault;

  /// Does the same as the ticker where that stops in the background.
  final LockAlarm? _alarm;

  final DateTime Function() _clock;

  DateTime? _leftAt;
  Timer? _ticker;
  bool _heldKey = false;

  void start() {
    WidgetsBinding.instance.addObserver(this);
    _vault.addListener(_onVaultChange);
    _alarm?.listen(_onAlarm);
    _onVaultChange();
  }

  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    _vault.removeListener(_onVaultChange);
    _leftAt = null;
    _watch();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Nothing may have run in the background, so check before the journal is
      // on screen again.
      _lockIfDue();
      _leftAt = null;
    } else {
      _leftAt ??= _clock();
    }
    _watch();
  }

  void _onVaultChange() {
    final holdsKey = _vault.holdsKey;
    if (holdsKey && !_heldKey && _leftAt != null) {
      // The system's fingerprint prompt puts the app in the background. However
      // long it was open, someone has just shown they are here.
      _leftAt = _clock();
    }
    _heldKey = holdsKey;
    _watch();
  }

  /// Starts or stops keeping an eye on the time.
  void _watch() {
    final needed = _leftAt != null && _vault.holdsKey;
    if (needed == (_ticker != null)) return;
    if (needed) {
      _ticker = Timer.periodic(_interval, (_) => _lockIfDue());
      unawaited(_alarm?.set(_vault.autoLockAfter));
    } else {
      _ticker!.cancel();
      _ticker = null;
      unawaited(_alarm?.cancel());
    }
  }

  void _lockIfDue() {
    final leftAt = _leftAt;
    if (leftAt == null) return;
    final away = _clock().difference(leftAt);
    // Less than no time means the clock was set back, so there is no telling
    // how long it has been.
    if (away.isNegative || away >= _vault.autoLockAfter) {
      unawaited(_vault.lock());
    }
  }

  /// The alarm goes by a clock that nobody can set, so this one isn't asked.
  Future<void> _onAlarm() async {
    if (_leftAt != null) await _vault.lock();
  }
}
