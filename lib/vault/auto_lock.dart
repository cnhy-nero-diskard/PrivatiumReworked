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

  /// Keeps the app awake on Android, where the ticker would soon stop, and does
  /// the ticker's work when the whole phone sleeps.
  final LockAlarm? _alarm;

  final DateTime Function() _clock;

  /// When the app went to the background, or null while it is in front.
  DateTime? _leftAt;

  /// When the clock was last looked at since then.
  late DateTime _lookedAt;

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
    // Nothing may have run in the background, so check before anything is on
    // screen again. That can be before the app is resumed.
    _lockIfDue();
    if (state == AppLifecycleState.resumed) {
      _leftAt = null;
    } else if (_leftAt == null) {
      _countFromNow();
    }
    _watch();
  }

  void _onVaultChange() {
    final holdsKey = _vault.holdsKey;
    if (holdsKey && !_heldKey && _leftAt != null) {
      // The system's fingerprint prompt puts the app in the background. However
      // long it was open, someone has just shown they are here.
      _countFromNow();
    }
    _heldKey = holdsKey;
    _watch();
    if (_leftAt != null) {
      // Flutter doesn't draw in a hidden window by itself, so the last page
      // would still be there when the window shows again.
      WidgetsBinding.instance.scheduleForcedFrame();
    }
  }

  void _countFromNow() => _leftAt = _lookedAt = _clock();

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
    final now = _clock();
    // If the clock was set back, there is no telling how long it has been.
    final setBack = now.isBefore(_lookedAt);
    _lookedAt = now;
    if (setBack || now.difference(leftAt) >= _vault.autoLockAfter) {
      unawaited(_vault.lock());
    }
  }

  /// The alarm goes by a clock that nobody can set, so this one isn't asked.
  Future<void> _onAlarm() async {
    if (_leftAt != null) await _vault.lock();
  }
}
