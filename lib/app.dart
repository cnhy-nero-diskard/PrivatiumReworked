import 'package:material_ui/material_ui.dart';

const _seedColor = Color(0xFF3B6A62);

/// The root of the app: its name, its themes and the first screen.
class PrivatiumApp extends StatelessWidget {
  const PrivatiumApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Privatium',
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: const _StartScreen(),
    );
  }
}

ThemeData _theme(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: _seedColor,
    brightness: brightness,
  ),
);

/// Holds the place of the setup and unlock screens, which arrive in M1.
class _StartScreen extends StatelessWidget {
  const _StartScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Text(
          'Privatium',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
      ),
    );
  }
}
