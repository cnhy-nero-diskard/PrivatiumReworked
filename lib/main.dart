import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'vault/auto_lock.dart';
import 'vault/biometric_seal.dart';
import 'vault/lock_alarm.dart';
import 'vault/vault.dart';
import 'vault/vault_crypto.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appFolder = await getApplicationSupportDirectory();
  final vault = await Vault.open(
    folder: Directory('${appFolder.path}/vault'),
    crypto: await VaultCrypto.load(),
    biometrics: const DeviceBiometricSeal(),
  );
  AutoLock(vault, alarm: Platform.isAndroid ? const LockAlarm() : null).start();
  runApp(PrivatiumApp(vault: vault));
}
