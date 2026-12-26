import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/vault/auto_lock.dart';
import 'package:privatium/vault/lock_alarm.dart';
import 'package:privatium/vault/vault.dart';

import '../support/test_vault.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Vault vault;
  late DateTime now;

  const channel = MethodChannel('privatium/lock_alarm');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// What Android was asked for: a time in milliseconds, or "cancel".
  final alarm = <Object?>[];

  /// Has Android wake the app.
  Future<void> ring(WidgetTester tester) => tester.finish(() async {
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('due')),
      null,
    );
  });

  /// Starts watching an open journal, or [test] if it is given.
  Future<void> prepare(WidgetTester tester, {TestVault? test}) async {
    now = DateTime(2026, 1, 1, 12);
    vault = (test ?? await TestVault.withJournal(tester)).vault;
    alarm.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      alarm.add(call.method == 'set' ? call.arguments : call.method);
      return null;
    });
    final autoLock = AutoLock(vault, alarm: const LockAlarm(), clock: () => now)
      ..start();
    addTearDown(() {
      autoLock.stop();
      messenger.setMockMethodCallHandler(channel, null);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
  }

  void leave(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  void comeBack(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  /// Lets time pass, with the app's timers running.
  Future<void> wait(WidgetTester tester, Duration time) async {
    const step = Duration(seconds: 1);
    for (var passed = Duration.zero; passed < time; passed += step) {
      now = now.add(step);
      await tester.pump(step);
    }
  }

  testWidgets('locks in the background once the time is up', (tester) async {
    await prepare(tester);
    leave(tester);

    await wait(tester, const Duration(minutes: 4, seconds: 59));
    expect(vault.status, VaultStatus.unlocked);

    await wait(tester, const Duration(seconds: 11));
    expect(vault.status, VaultStatus.locked);
    expect(vault.lockedByHand, isFalse);
  });

  testWidgets('clears the page although the window is hidden', (tester) async {
    final test = await TestVault.withJournal(tester);
    await prepare(tester, test: test);
    await tester.pumpApp(test);
    leave(tester);
    expect(tester.binding.framesEnabled, isFalse);

    await wait(tester, const Duration(minutes: 5, seconds: 10));
    expect(find.text('Your journal is locked'), findsOneWidget);
  });

  testWidgets('goes by the time that was chosen', (tester) async {
    await prepare(tester);
    await tester.finish(
      () => vault.setAutoLockAfter(const Duration(minutes: 1)),
    );
    leave(tester);

    await wait(tester, const Duration(minutes: 1, seconds: 10));
    expect(vault.status, VaultStatus.locked);
  });

  testWidgets('never locks while the app is in use', (tester) async {
    await prepare(tester);

    await wait(tester, const Duration(minutes: 20));
    expect(vault.status, VaultStatus.unlocked);
  });

  testWidgets('starts counting afresh after coming back', (tester) async {
    await prepare(tester);
    for (var i = 0; i < 3; i++) {
      leave(tester);
      await wait(tester, const Duration(minutes: 4));
      comeBack(tester);
      await wait(tester, const Duration(seconds: 1));
    }

    expect(vault.status, VaultStatus.unlocked);
  });

  testWidgets('locks before showing anything if its timers never ran', (
    tester,
  ) async {
    await prepare(tester);
    leave(tester);
    now = now.add(const Duration(hours: 8));

    // The app can be on screen before it is resumed.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(vault.status, VaultStatus.locked);
  });

  testWidgets('drops the recovery code of a setup that was left alone', (
    tester,
  ) async {
    final test = await TestVault.empty(tester);
    await prepare(tester, test: test);
    await tester.finish(() => vault.prepare(testPassword));
    leave(tester);
    expect(alarm, [5 * 60 * 1000]);

    await wait(tester, const Duration(minutes: 5, seconds: 10));
    await tester.until(() => vault.newJournal == null);
    expect(alarm.last, 'cancel');
  });

  testWidgets('counts from the unlock, not from when the prompt opened', (
    tester,
  ) async {
    await prepare(tester);
    await tester.finish(vault.lock);

    // The fingerprint prompt is a window of the system, so the app is inactive
    // for as long as it is open.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    now = now.add(const Duration(minutes: 30));
    await tester.finish(() => vault.unlockWithPassword(testPassword));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(vault.status, VaultStatus.unlocked);
  });

  testWidgets('locks after an unlock that nobody came back for', (
    tester,
  ) async {
    await prepare(tester);
    await tester.finish(vault.lock);
    leave(tester);
    await tester.finish(() => vault.unlockWithPassword(testPassword));

    await wait(tester, const Duration(minutes: 5, seconds: 10));
    expect(vault.status, VaultStatus.locked);
  });

  group('the alarm on Android', () {
    testWidgets('is set on leaving, and off again on coming back', (
      tester,
    ) async {
      await prepare(tester);
      expect(alarm, isEmpty);
      leave(tester);
      expect(alarm, [5 * 60 * 1000]);
      comeBack(tester);
      expect(alarm, [5 * 60 * 1000, 'cancel']);
    });

    testWidgets('locks although every timer stood still', (tester) async {
      await prepare(tester);
      leave(tester);
      // The device's clock was set back in the meantime.
      now = now.add(const Duration(minutes: 1));

      await ring(tester);
      expect(vault.status, VaultStatus.locked);
      expect(alarm.last, 'cancel');
    });

    testWidgets('does nothing to someone who is back', (tester) async {
      await prepare(tester);
      leave(tester);
      comeBack(tester);

      await ring(tester);
      expect(vault.status, VaultStatus.unlocked);
    });

    testWidgets('is not needed for a journal that is locked', (tester) async {
      await prepare(tester);
      await tester.finish(vault.lock);
      leave(tester);

      expect(alarm, isEmpty);
    });
  });

  testWidgets('notices that a sleeping computer woke up', (tester) async {
    await prepare(tester);
    leave(tester);
    now = now.add(const Duration(hours: 8));

    await tester.pump(const Duration(seconds: 10));
    expect(vault.status, VaultStatus.locked);
  });

  testWidgets('locks when the clock was set back, even a little', (
    tester,
  ) async {
    await prepare(tester);
    leave(tester);
    await wait(tester, const Duration(minutes: 4));
    now = now.subtract(const Duration(minutes: 3));

    await tester.pump(const Duration(seconds: 10));
    expect(vault.status, VaultStatus.locked);
  });

  testWidgets('locks when the clock was set back to before', (tester) async {
    await prepare(tester);
    leave(tester);
    now = now.subtract(const Duration(hours: 1));

    comeBack(tester);
    expect(vault.status, VaultStatus.locked);
  });
}
