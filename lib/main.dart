import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/widgets.dart' show runApp;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'appearance/appearance_settings.dart';
import 'private_binding.dart';
import 'sync/google_account.dart';
import 'sync/sync.dart';
import 'sync/sync_account.dart';
import 'updates/app_installer.dart';
import 'updates/github_releases.dart';
import 'updates/update_download.dart';
import 'updates/updater.dart';
import 'vault/auto_lock.dart';
import 'vault/biometric_seal.dart';
import 'vault/lock_alarm.dart';
import 'vault/vault.dart';
import 'vault/vault_crypto.dart';
import 'widgets/motion.dart';

Future<void> main() async {
  PrivateBinding();
  await start(
    Platform.isAndroid
        ? const AndroidGoogleAccount()
        : DesktopGoogleAccount.ofThisBuild(),
  );
}

/// Starts the app, with [account] as the way to the folder that devices share, and
/// [releases] as the one to GitHub.
Future<void> start(
  SyncAccount account, {
  GithubReleases Function() releases = GithubReleases.new,
}) async {
  final appFolder = await getApplicationSupportDirectory();
  final appearance = await AppearanceSettings.load(
    File('${appFolder.path}/appearance.json'),
  );
  final vault = await Vault.open(
    folder: Directory('${appFolder.path}/vault'),
    crypto: await VaultCrypto.load(),
    biometrics: const DeviceBiometricSeal(),
  );
  AutoLock(vault, alarm: Platform.isAndroid ? const LockAlarm() : null).start();
  final sync = Sync(vault, account)..start();
  final cache = await getTemporaryDirectory();
  final updater = Updater(
    vault,
    sync,
    UpdateDownload(Directory('${cache.path}/updates')),
    isEnabled: kReleaseMode,
    installer: Platform.isAndroid ? const AndroidInstaller() : null,
    releases: Platform.isAndroid && kReleaseMode ? releases : null,
  );
  unawaited(updater.start());
  unawaited(followMotionSetting());
  runApp(
    PrivatiumApp(
      vault: vault,
      sync: sync,
      updater: updater,
      appearance: appearance,
    ),
  );
}
