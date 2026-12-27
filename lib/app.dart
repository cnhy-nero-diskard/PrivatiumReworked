import 'dart:async';
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/services.dart' show ServicesBinding;
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:material_ui/material_ui.dart';

import 'screens/damaged_screen.dart';
import 'screens/home_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/unlock_screen.dart';
import 'vault/vault.dart';
import 'widgets/page_keys.dart';
import 'widgets/quit_guard.dart';

const _seedColor = Color(0xFF3B6A62);

/// The root of the app: its name, its themes, and the screen that goes with the
/// state of the vault.
class PrivatiumApp extends StatefulWidget {
  const PrivatiumApp({super.key, required this.vault, this.end = _end});

  final Vault vault;

  /// Ends the app without asking anyone. A test does something else here.
  final Future<void> Function() end;

  static Future<void> _end() =>
      ServicesBinding.instance.exitApplication(AppExitType.required);

  @override
  State<PrivatiumApp> createState() => _PrivatiumAppState();
}

class _PrivatiumAppState extends State<PrivatiumApp> {
  late final AppLifecycleListener _lifecycle;

  /// Done once the journal that was open last has closed.
  Future<void>? _closed;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        // It ends by itself when it is ready. Until this has answered, Flutter
        // would take another Cmd+Q for a yes, and end the app at once.
        unawaited(_quit());
        return AppExitResponse.cancel;
      },
    );
    widget.vault.addListener(_onVaultChange);
    _onVaultChange();
  }

  @override
  void dispose() {
    widget.vault.removeListener(_onVaultChange);
    _lifecycle.dispose();
    super.dispose();
  }

  void _onVaultChange() {
    if (widget.vault.status == VaultStatus.unlocked) {
      _closed = widget.vault.database.closed;
    }
  }

  /// Locks first, unless an open page says no. The journal closes after all that
  /// was started is written, such as a new password. This also waits for that if
  /// it was locking already.
  Future<void> _quit() async {
    if (!await QuitGuard.askAll()) return;
    try {
      // By hand, or the unlock screen would ask for a fingerprint on the way out.
      await widget.vault.lock(byHand: true).timeout(patience);
      await _closed?.timeout(patience);
    } catch (error, stack) {
      debugPrint('${error.runtimeType}\n$stack');
    }
    await widget.end();
  }

  /// For the keys that lock. There is nothing to read any more from the moment
  /// they are pressed. But an open page can say no, if it couldn't save what was
  /// written there.
  Future<void> _lock() async {
    // Setup has something else to lose.
    if (widget.vault.status != VaultStatus.unlocked) return;
    if (await QuitGuard.askAll(hide: true)) {
      await widget.vault.lock(byHand: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vault = widget.vault;
    final app = ListenableBuilder(
      listenable: vault,
      builder: (context, _) => MaterialApp(
        // A new key throws away every open page and dialog, so nothing that
        // shows the journal can stay on top when it locks.
        key: ValueKey(vault.status),
        title: 'Privatium',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        localizationsDelegates: const [FlutterQuillLocalizations.delegate],
        // flutter_quill still uses the Material widgets inside Flutter, which
        // get their colors and words from this. It is around every page, as
        // the menus of the editor open above the page that it is on.
        // ignore: deprecated_member_use
        builder: (_, page) => MaterialUiCompatibilityBridge(child: page!),
        home: switch (vault.status) {
          VaultStatus.empty => SetupScreen(vault: vault),
          VaultStatus.locked => UnlockScreen(vault: vault),
          VaultStatus.unlocked => HomeScreen(vault: vault),
          VaultStatus.damaged => DamagedScreen(vault: vault),
        },
      ),
    );
    return CallbackShortcuts(bindings: {lockKeys: _lock}, child: app);
  }
}

ThemeData _theme(Brightness brightness) {
  final colors = ColorScheme.fromSeed(
    seedColor: _seedColor,
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: colors,
    // Without this, a button that is on only has a slightly different color.
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.secondaryContainer
              : null,
        ),
      ),
    ),
  );
}
