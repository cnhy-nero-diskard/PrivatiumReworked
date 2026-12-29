/// Shows how long this device needs to check a password, for a few Argon2id
/// settings. It should take 0.5 to 1 second on a mid-range phone.
///
///     flutter run --profile -t tool/argon2_timing.dart
///
/// Not with --release, which puts it in the place of the real app.
///
/// Put the settings that fit in [Argon2Settings.standard]. A journal that
/// already exists keeps the ones in its keyring.enc until its password changes.
library;

import 'package:material_ui/material_ui.dart';
import 'package:privatium/vault/vault_crypto.dart';

const _candidates = [
  Argon2Settings.standard,
  Argon2Settings(memoryKib: 64 * 1024, iterations: 3),
  Argon2Settings(memoryKib: 64 * 1024, iterations: 6),
  Argon2Settings(memoryKib: 128 * 1024, iterations: 3),
  Argon2Settings(memoryKib: 128 * 1024, iterations: 5),
  Argon2Settings(memoryKib: 256 * 1024, iterations: 3),
  Argon2Settings(memoryKib: 256 * 1024, iterations: 5),
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MaterialApp(home: _Timing(await VaultCrypto.load())));
}

class _Timing extends StatefulWidget {
  const _Timing(this.crypto);

  final VaultCrypto crypto;

  @override
  State<_Timing> createState() => _TimingState();
}

class _TimingState extends State<_Timing> {
  final _results = <String>[];

  @override
  void initState() {
    super.initState();
    _measure();
  }

  Future<int> _time(Argon2Settings settings) async {
    final watch = Stopwatch()..start();
    final key = await widget.crypto.passwordKey(
      'a made-up password',
      salt: widget.crypto.randomBytes(VaultCrypto.saltBytes),
      settings: settings,
    );
    key.dispose();
    return watch.elapsedMilliseconds;
  }

  Future<void> _measure() async {
    // The app is still starting, and a phone needs a moment to speed up. These
    // runs would come out too slow, so they don't count.
    for (var run = 0; run < 5; run++) {
      await _time(_candidates.first);
    }
    for (final settings in _candidates) {
      final times = [for (var run = 0; run < 3; run++) await _time(settings)]
        ..sort();
      final result =
          '${settings.memoryKib ~/ 1024} MiB, ${settings.iterations} '
          'iterations: ${times[1]} ms';
      debugPrint('argon2id $result');
      if (!mounted) return;
      setState(() => _results.add(result));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Argon2id timing')),
    body: ListView(
      children: [
        for (final result in _results) ListTile(title: Text(result)),
        if (_results.length < _candidates.length)
          const LinearProgressIndicator()
        else
          const ListTile(
            title: Text('Done. Pick the slowest one under 1000 ms.'),
          ),
      ],
    ),
  );
}
