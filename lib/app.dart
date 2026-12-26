import 'dart:ui' show AppExitResponse;

import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:material_ui/material_ui.dart';

import 'screens/damaged_screen.dart';
import 'screens/home_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/unlock_screen.dart';
import 'vault/vault.dart';

const _seedColor = Color(0xFF3B6A62);

/// The root of the app: its name, its themes, and the screen that goes with the
/// state of the vault.
class PrivatiumApp extends StatefulWidget {
  const PrivatiumApp({super.key, required this.vault});

  final Vault vault;

  @override
  State<PrivatiumApp> createState() => _PrivatiumAppState();
}

class _PrivatiumAppState extends State<PrivatiumApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onExitRequested: _quit);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Locks first, which saves what is being written.
  Future<AppExitResponse> _quit() async {
    try {
      await widget.vault.lock();
    } catch (error, stack) {
      debugPrint('${error.runtimeType}\n$stack');
    }
    return AppExitResponse.exit;
  }

  @override
  Widget build(BuildContext context) {
    final vault = widget.vault;
    return ListenableBuilder(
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
