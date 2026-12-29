# PrivatiumReworked
An overhaul of privatium, a self checkout journal keeping software I made over a year ago

The app itself is still called **Privatium**: a private, local-first journal for Android and macOS, built with Flutter. Entries are encrypted on the device and synced as sealed files to a hidden Google Drive app folder. There is no AI, no analytics and no server.

The old Next.js app in `cnhy-nero-diskard/privatium` stays as a read-only reference.

The build plan, with the architecture, data model, sync format, key handling and milestones, is in [docs/MVP_PLAN.md](docs/MVP_PLAN.md).

## Your password and recovery code

When you set up Privatium, you choose a password of at least 10 characters. Then it shows you a recovery code: 24 words that you only see this once. Write them on paper, in order, and keep them apart from your phone and your Mac. The app asks for three of them before it goes on.

| What you have | What you can do |
| --- | --- |
| Your password | Open the journal, change the password, and get a new recovery code in the settings |
| Only the recovery code | Press "Forgot your password?", type the 24 words, and choose a new password |
| Neither of them | **Nobody can open the journal again, not even you.** There is no way to reset it |

There is nobody to ask for help with that. The key to your journal only exists locked up, once with your password and once with your recovery code. The app has no server, and what is in Google Drive is just as unreadable without one of the two.

A fingerprint, face or Touch ID only saves you typing. It opens the journal on the one device where you turned it on, until its fingerprints or faces change, and it can't set a new password or recovery code. So if that is all you have left, copy out what you want to keep while it still works.

All your devices share one password and one recovery code. To add one, connect Google Drive on the device that has your journal first, in the settings under Sync. Then choose "I have a journal on another device" on the new one.

## If something goes wrong

- **"Your journal is missing":** the app has your key, but the file with your entries is gone or empty. It never makes a new one by itself. Put the file back where it says, such as from a backup, and try again. If you have none, start with an empty journal, and turn on sync in the settings to get back what was in Google Drive.
- **"Your last changes still aren't saved":** the journal locked while the storage was full or not working. What you had written is kept on the device, encrypted. Free some space, and tap it to try again.
- **A new version has a mistake in it:** before a version changes the tables that your journal is in, it keeps a copy of the journal on the device for 30 days. If there is no room for that, it changes nothing, and says so. On a Mac, you can go back to the copy yourself, as described below. On a phone, nobody gets to the app's files, so a newer version without the mistake has to put things right. Don't uninstall the app to get rid of a version, as that deletes the journal and the copy.

### Go back to the copy of your journal

This is for a Mac. The copy is encrypted like the journal itself, and is never sent anywhere. It has all that was in there when the new version opened it for the first time. So it still has what you have deleted since then, until the 30 days are over.

1. Quit Privatium. If the version with the mistake is still in Applications, put another one there: the one before it, or a newer one. Otherwise it would change the copy in the same way.
2. In Finder, press Shift-Cmd-G and go to `~/Library/Containers/io.github.cnhynerodiskard.privatium/Data/Library/Application Support/io.github.cnhynerodiskard.privatium/vault`.
3. Move `journal.db` out of that folder, and also `journal.db-journal`, if there is one. Keep both until you are sure that nothing is missing.
4. The copy has a name like `journal.v4.2026-12-29.db`, with the version of its tables and the day that it was made. Rename it to `journal.db`.
5. Open Privatium, and unlock it with your password.

If the Mac syncs, the next sync brings back what was synced since the copy was made. What wasn't is only in the files that you have moved.

## Packages

These are the fixed choices for the MVP. Adding or swapping one is a decision for the plan, not a side effect of another change. `test/dependencies_test.dart` fails if a package is missing from this table, or if a known telemetry, crash reporting, ads or AI package gets into the app, even through another package.

| For | Package | Notes |
| --- | --- | --- |
| Screens | `material_ui` | Flutter's Material widgets, now a separate package |
| Local database | `drift`, with `drift_dev` and `build_runner` to generate its code | Tables, migrations and queries |
| Database encryption | `sqlite3`, built as SQLCipher 4 | Set by `source: sqlcipher4` under `hooks` in `pubspec.yaml`. This replaces `sqlcipher_flutter_libs`, which has reached end of life |
| Rich text editor | `flutter_quill` | Stores entries as Quill Delta. It still uses the older `flutter/material.dart`, so the app must wrap it in `MaterialUiCompatibilityBridge` from `material_ui` |
| Biometrics check | `local_auth` | Says whether the device has a fingerprint, face or Touch ID set up. The prompt and the key behind it are the app's own code, in `BiometricSeal.kt` and `BiometricSeal.swift`: `flutter_secure_storage` keeps the key in memory after one fingerprint, and on macOS neither it nor `biometric_storage` can ask for Touch ID in a build without an Apple signing identity |
| Argon2id, XChaCha20-Poly1305 and HKDF-SHA256 | `sodium` | libsodium, compiled from the source inside the package. It also opens what the old Privatium had encrypted with AES-256-GCM, which is only for importing that |
| SHA-256 | `crypto` | For the checksum in the recovery code, for the ids of imported entries, and to check that an update of the app has arrived whole |
| Where files go | `path_provider` | Finds the app's own folder on each platform, and the one for files that may go at any time. An update is in there until it is installed |
| Native memory | `ffi` | To give SQLCipher the key in memory that can be wiped, and to use the parts of libsodium that `sodium` has no API for |
| Reading Diaro's backups | `xml` | They are XML in a ZIP file. The ZIP part is the app's own, in `lib/imports/zip.dart`, so that a backup with years of photos doesn't have to fit in memory |
| Google Drive | `googleapis` | The Drive client only |
| HTTP | `http` | What `googleapis` talks through. The app's own client in `lib/sync/google_client.dart` goes underneath, and refuses every host but the two of Google's that sync needs |
| Signing in to Google on Android | `com.google.android.gms:play-services-auth` | Google's own library, called from `GoogleAccount.kt`. It asks which account to use, and Google Play services on the phone keep the permission, so the app keeps nothing. On macOS that is the app's own code in `lib/sync/google_account.dart`: it opens the browser, and keeps the token that comes back in the encrypted journal |

Two of these add native code while the app is being built, never while it runs: `sqlite3` downloads its SQLCipher library from the package's GitHub release and checks it against a SHA-256 hash, and `sodium` compiles libsodium once for each CPU type, so the first Android build takes a few minutes.

Every plugin supports Swift Package Manager, so the macOS build doesn't need CocoaPods.

## Set up Google Drive

Sync needs a Google Cloud project of your own. Set it up in Personal mode: then only the account that made it can sign in, Google doesn't have to verify the app, and a sign-in doesn't end after 7 days. Turn on the Google Drive API in it, and make two OAuth clients:

- One of the type **Android**, for the package name `io.github.cnhynerodiskard.privatium` and the SHA-1 of the key that the app is signed with (see Release builds). Google knows the app by these two, so there is nothing to build in. A debug build is another app, so it needs one more client to sync: for `io.github.cnhynerodiskard.privatium.debug` and the SHA-1 of the debug key.
- One of the type **Desktop app**, for macOS. Put what it gives you in a file named `.env.google` in the root of this repository. Git ignores that file.

```sh
GOOGLE_DESKTOP_CLIENT_ID=...
GOOGLE_DESKTOP_CLIENT_SECRET=...
```

Then add `--dart-define-from-file=.env.google` to `flutter run` and `flutter build`. Without it, the app works but can't sync on a Mac.

The only scope that the app asks for is `drive.appdata`: a hidden folder of its own, and none of the other files in someone's Drive.

## Release builds

Use these for your real journal. A debug build is slower, and other programs on the computer can look into it while it runs. It is an app of its own, "Privatium debug", with a journal of its own. So you can try out a change next to the real one. `tool/check_identity.sh` checks that a build is the app that it should be, and so does CI.

**For Android**, make a key first, once. It is what tells your phone that an update really comes from you.

```sh
tool/android_key.sh
```

This asks you for a password, puts the key in `Privatium-key` in your home folder, and tells the build about it in `android/key.properties`, which Git ignores. It ends with the SHA-1 that the Android client in your Google Cloud project needs. Keep a copy of that folder and the password somewhere else.

```sh
flutter build apk --release --target-platform android-arm64
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

**Update the app on your phone with `adb install -r`, and with nothing else.** `flutter install` uninstalls it first, and `flutter run --release` does that when Android refuses the update. Both delete the journal on the phone, and don't ask.

If `adb` says `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, the app on the phone was signed with another key. Uninstalling it to get past that deletes the journal too. Build it with the right key instead.

**For macOS**, quit Privatium, build it, and copy it to your Applications folder:

```sh
flutter build macos --release --dart-define-from-file=.env.google
ditto build/macos/Build/Products/Release/Privatium.app /Applications/Privatium.app
```

It is signed without an Apple account, which is enough for the Mac that built it. A new version finds the journal of the last one.

### Send an update to your phone

The app on your phone can also get a new version by itself, through the folder that it syncs with. Do it in this order:

1. Build both apps, as above.
2. Open the Privatium that is still on your Mac, go to Settings > Send update, and choose the APK. The app shows the version, the build number, the size and what's new, and only then sends it.
3. Replace Privatium on your Mac.

If a version syncs in a new format, the Mac would otherwise use that before your phone has anything to update to.

Your phone finds the update with its next sync. The Mac refuses an APK of another app or of a debug build, and one whose build number isn't higher than that of the last one you sent. Only the newest APK stays in the folder. It isn't encrypted, because it has nothing of your journal in it.

## Run the required checks

Run these from the repository root before every commit. The OpenSpec autoship skill runs this section's checks before each checkpoint.

```sh
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build apk --debug
```

On a Mac, also run `flutter build macos --debug`.

After a change to the native projects, check that a debug build still isn't the app with the real journal:

```sh
tool/check_identity.sh debug build/app/outputs/flutter-apk/app-debug.apk
tool/check_identity.sh debug build/macos/Build/Products/Debug/Privatium.app
```

## Change the version

The version and the build number are in `pubspec.yaml`, such as `1.0.1+3`. Raise both for a release: people see the version, and the build number decides what is newer.

Then add a section for the new version to the top of `CHANGELOG.md`. The app shows it as what's new, so write it for whoever uses the app, in plain sentences without formatting. `test/updates/changelog_test.dart` fails if a version has none.

## Change the icon

The icon is a folded letter: four flaps tucked under each other, with the words just visible inside. The drawings are in `docs/icon`.

- **Android** draws it from vectors, so there are no PNG files: `ic_launcher_foreground.xml` and `ic_launcher_monochrome.xml` in `android/app/src/main/res/drawable`, and the background color in `values/colors.xml`. The monochrome one is for themed icons.
- **macOS** needs a PNG for each size, in `macos/Runner/Assets.xcassets/AppIcon.appiconset`. Make them again from the root of this repository with `rsvg-convert` (`brew install librsvg`). The two smallest have drawings of their own, with less detail:

```sh
icons=macos/Runner/Assets.xcassets/AppIcon.appiconset
rsvg-convert -w 16 -h 16 -o $icons/app_icon_16.png docs/icon/privatium_macos_16.svg
rsvg-convert -w 32 -h 32 -o $icons/app_icon_32.png docs/icon/privatium_macos_small.svg
for size in 64 128 256 512 1024; do
  rsvg-convert -w $size -h $size -o $icons/app_icon_$size.png docs/icon/privatium_macos.svg
done
```

`privatium.svg` is the whole icon as a square, for anywhere else.

## Change the database

The tables and queries are in `lib/data/journal.drift`. After changing it, run `dart run build_runner build`.

A change to the tables also needs a new `schemaVersion` and a migration step in `lib/data/journal_database.dart`. Then run `dart run drift_dev make-migrations`, which saves a snapshot of the new tables in `drift_schemas`, and writes what the migration tests need. Never change the snapshot or the migration step of a version that someone has used.
