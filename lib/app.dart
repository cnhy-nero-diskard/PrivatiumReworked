import 'package:material_ui/material_ui.dart';

import 'screens/damaged_screen.dart';
import 'screens/home_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/unlock_screen.dart';
import 'vault/vault.dart';

const _seedColor = Color(0xFF3B6A62);

/// The root of the app: its name, its themes, and the screen that goes with the
/// state of the vault.
class PrivatiumApp extends StatelessWidget {
  const PrivatiumApp({super.key, required this.vault});

  final Vault vault;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vault,
    builder: (context, _) => MaterialApp(
      // A new key throws away every open page and dialog, so nothing that shows
      // the journal can stay on top when it locks.
      key: ValueKey(vault.status),
      title: 'Privatium',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: switch (vault.status) {
        VaultStatus.empty => SetupScreen(vault: vault),
        VaultStatus.locked => UnlockScreen(vault: vault),
        VaultStatus.unlocked => HomeScreen(vault: vault),
        VaultStatus.damaged => DamagedScreen(vault: vault),
      },
    ),
  );
}

ThemeData _theme(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: _seedColor,
    brightness: brightness,
  ),
);
