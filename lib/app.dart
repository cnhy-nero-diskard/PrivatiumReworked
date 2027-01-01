import 'dart:async';
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/services.dart'
    show ServicesBinding, SystemUiOverlayStyle;
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:material_ui/material_ui.dart';

import 'appearance/appearance.dart';
import 'appearance/appearance_settings.dart';
import 'screens/damaged_screen.dart';
import 'screens/home_screen.dart';
import 'screens/joining_screen.dart';
import 'screens/missing_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/unlock_screen.dart';
import 'sync/sync.dart';
import 'updates/app_installer.dart';
import 'updates/updater.dart';
import 'vault/vault.dart';
import 'widgets/journal_theme.dart';
import 'widgets/lock_cover.dart';
import 'widgets/motion.dart';
import 'widgets/page_keys.dart';
import 'widgets/quit_guard.dart';

/// The root of the app: its name, its themes, and the screen that goes with the
/// state of the vault.
class PrivatiumApp extends StatefulWidget {
  const PrivatiumApp({
    super.key,
    required this.vault,
    required this.sync,
    required this.updater,
    required this.appearance,
    this.end = _end,
  });

  final Vault vault;
  final Sync sync;
  final Updater updater;
  final AppearanceSettings appearance;

  /// Ends the app without asking anyone. A test does something else here.
  final Future<void> Function() end;

  static Future<void> _end() =>
      ServicesBinding.instance.exitApplication(AppExitType.required);

  @override
  State<PrivatiumApp> createState() => _PrivatiumAppState();
}

class _PrivatiumAppState extends State<PrivatiumApp>
    with WidgetsBindingObserver {
  /// Quitting doesn't wait longer than this for what is on its way to the other
  /// devices. The rest goes the next time.
  static const _sendWithin = Duration(seconds: 5);

  /// Done once the journal that was open last has closed.
  Future<void>? _closed;

  /// Set from the moment that someone wants to lock or quit, until that is done
  /// or they stay. Nothing of the journal can be seen in the meantime.
  Leaving? _leaving;

  @override
  void initState() {
    super.initState();
    // Who listens first gets Back first, and the pages do so later.
    WidgetsBinding.instance.addObserver(this);
    widget.vault.addListener(_onVaultChange);
    _onVaultChange();
    widget.updater.closeJournal = _closeForInstall;
  }

  @override
  void dispose() {
    widget.vault.removeListener(_onVaultChange);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onVaultChange() {
    if (widget.vault.status == VaultStatus.unlocked) {
      _closed = widget.vault.database.closed;
    } else if (_leaving case Leaving(
      goal: Goal.quit || Goal.install,
      problem: null,
    )) {
      // Nobody should start to unlock it again on the way out.
    } else if (_leaving != null) {
      _stay();
    }
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    // It ends by itself when it is ready. Until this has answered, Flutter would
    // take another Cmd+Q for a yes, and end the app at once.
    unawaited(_leave(Goal.quit));
    return AppExitResponse.cancel;
  }

  /// For Back on Android, which would go to a page that nobody can see.
  @override
  Future<bool> didPopRoute() async {
    if (_leaving == null) return false;
    if (_leaving?.problem != null) _stay();
    return true;
  }

  void _lock() {
    // Setup has something else to lose.
    if (widget.vault.status == VaultStatus.unlocked) _leave(Goal.lock);
  }

  /// Hides everything at once, saves what is open, and then locks or quits. If
  /// something can't be saved, it is up to who pressed the keys.
  Future<void> _leave(Goal goal) async {
    if (_leaving case final leaving?) {
      // It locks for an install as well, if that isn't given up.
      if (leaving.goal == Goal.install) {
        leaving.next = goal;
        return;
      }
      // Still saving, or asking. That doesn't start all over.
      return setState(() => leaving.goal = goal);
    }
    final leaving = Leaving(goal);
    setState(() => _leaving = leaving);
    final problem = await QuitGuard.saveAll();
    // It may have locked by itself in the meantime.
    if (!mounted || _leaving != leaving) return;
    if (problem == null) return _finish(leaving.goal);
    setState(() => leaving.problem = problem);
  }

  void _stay() => setState(() => _leaving = null);

  /// The journal closes after all that was started is written, such as a new
  /// password. To quit, this also waits for that if it was locking already.
  Future<void> _finish(Goal goal) async {
    // By hand, or the unlock screen would ask for a fingerprint right away.
    if (goal == Goal.lock) return widget.sync.lock();
    setState(() => _leaving?.problem = null);
    await _close();
    await widget.end();
  }

  /// Locks the journal, and gives what is on its way to the other devices a
  /// moment. Returns whether the file is closed.
  Future<bool> _close() async {
    try {
      await widget.sync.lock().timeout(patience);
      await _closed?.timeout(patience);
    } catch (error, stack) {
      debugPrint('${error.runtimeType}\n$stack');
      return false;
    }
    try {
      await widget.sync.sent.timeout(_sendWithin);
    } catch (error) {
      debugPrint('${error.runtimeType}');
    }
    return true;
  }

  /// Does what quitting does, so that the system can end the app to install an
  /// update. But this only goes on if nothing gets lost. Throws a [NotInstalled]
  /// if something is in the way.
  Future<void> _closeForInstall() async {
    // Someone locks it or quits, or it has locked by itself.
    const cancelled = NotInstalled(InstallProblem.cancelled);
    if (_leaving != null) throw cancelled;
    final leaving = Leaving(Goal.install);
    setState(() => _leaving = leaving);
    try {
      final unsaved = await QuitGuard.saveAll();
      if (widget.vault.status != VaultStatus.unlocked) throw cancelled;
      if (unsaved != null) throw NotInstalled(InstallProblem.notSaved, unsaved);
      if (widget.vault.hasDraftsOnlyInMemory) {
        throw const NotInstalled(InstallProblem.onlyInMemory);
      }
      if (!await _close()) throw const NotInstalled(InstallProblem.notClosed);
    } finally {
      if (mounted) {
        _stay();
        final next = leaving.next;
        // At once, so that nothing of the journal is on screen in between.
        if (next != null && widget.vault.status == VaultStatus.unlocked) {
          unawaited(_leave(next));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {lockKeys: _lock},
    child: ListenableBuilder(
      listenable: widget.appearance,
      builder: (context, _) => _app(widget.appearance.value),
    ),
  );

  Widget _app(Appearance appearance) {
    final vault = widget.vault;
    final light = journalTheme(Brightness.light, appearance);
    final dark = journalTheme(Brightness.dark, appearance);
    return ListenableBuilder(
      listenable: vault,
      builder: (context, _) => MaterialApp(
        // A new key throws away every open page and dialog, so nothing that
        // shows the journal can stay on top when it locks.
        key: ValueKey(vault.status),
        title: 'Privatium',
        debugShowCheckedModeBanner: false,
        theme: light,
        darkTheme: dark,
        themeMode: appearance.theme,
        localizationsDelegates: const [FlutterQuillLocalizations.delegate],
        builder: (context, page) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBars(Theme.of(context)),
          // flutter_quill still uses the Material widgets inside Flutter, which
          // get their colors and words from this. It is around every page, as
          // the menus of the editor open above the page that it is on.
          // ignore: deprecated_member_use
          child: MaterialUiCompatibilityBridge(
            // It also gives every icon the black or white of those.
            child: IconTheme(
              data: Theme.of(context).iconTheme,
              child: ValueListenableBuilder(
                valueListenable: macReducesMotion,
                builder: (context, reducesMotion, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations:
                        reducesMotion ||
                        MediaQuery.disableAnimationsOf(context),
                  ),
                  child: child!,
                ),
                child: LockCover(
                  leaving: _leaving,
                  onStay: _stay,
                  onLeave: _finish,
                  child: page!,
                ),
              ),
            ),
          ),
        ),
        home: switch (vault.status) {
          VaultStatus.empty => SetupScreen(
            vault: vault,
            sync: widget.sync,
            updater: widget.updater,
          ),
          VaultStatus.locked => UnlockScreen(
            vault: vault,
            updater: widget.updater,
          ),
          VaultStatus.unlocked => HomeScreen(
            vault: vault,
            sync: widget.sync,
            updater: widget.updater,
            appearance: widget.appearance,
            onLock: _lock,
          ),
          VaultStatus.joining => const JoiningScreen(),
          VaultStatus.damaged => DamagedScreen(vault: vault),
          VaultStatus.missing => MissingScreen(vault: vault),
        },
      ),
    );
  }
}
