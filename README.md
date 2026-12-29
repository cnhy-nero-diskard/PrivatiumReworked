# PrivatiumReworked
An overhaul of privatium, a self checkout journal keeping software I made over a year ago

The app itself is still called **Privatium**: a private, local-first journal for Android and macOS, built with Flutter. Entries are encrypted on the device and synced as sealed files to a hidden Google Drive app folder. There is no AI, no analytics and no server.

The old Next.js app in `cnhy-nero-diskard/privatium` stays as a read-only reference.

The build plan, with the architecture, data model, sync format, key handling and milestones, is in [docs/MVP_PLAN.md](docs/MVP_PLAN.md).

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
| SHA-256 | `crypto` | For the checksum in the recovery code, and for the ids of imported entries |
| Where files go | `path_provider` | Finds the app's own folder on each platform |
| Native memory | `ffi` | To give SQLCipher the key in memory that can be wiped, and to use the parts of libsodium that `sodium` has no API for |
| Reading Diaro's backups | `xml` | They are XML in a ZIP file. The ZIP part is the app's own, in `lib/imports/zip.dart`, so that a backup with years of photos doesn't have to fit in memory |
| Google Drive | `googleapis` | The Drive client only |
| HTTP | `http` | What `googleapis` talks through. The app's own client in `lib/sync/google_client.dart` goes underneath, and refuses every host but the two of Google's that sync needs |
| Signing in to Google on Android | `com.google.android.gms:play-services-auth` | Google's own library, called from `GoogleAccount.kt`. It asks which account to use, and Google Play services on the phone keep the permission, so the app keeps nothing. On macOS that is the app's own code in `lib/sync/google_account.dart`: it opens the browser, and keeps the token that comes back in the encrypted journal |

Two of these add native code while the app is being built, never while it runs: `sqlite3` downloads its SQLCipher library from the package's GitHub release and checks it against a SHA-256 hash, and `sodium` compiles libsodium once for each CPU type, so the first Android build takes a few minutes.

Every plugin supports Swift Package Manager, so the macOS build doesn't need CocoaPods.

## Set up Google Drive

Sync needs a Google Cloud project of your own. Set it up in Personal mode: then only the account that made it can sign in, Google doesn't have to verify the app, and a sign-in doesn't end after 7 days. Turn on the Google Drive API in it, and make two OAuth clients:

- One of the type **Android**, for the package name `io.github.cnhynerodiskard.privatium` and the SHA-1 of the key that the app is signed with. Google knows the app by these two, so there is nothing to build in.
- One of the type **Desktop app**, for macOS. Put what it gives you in a file named `.env.google` in the root of this repository. Git ignores that file.

```sh
GOOGLE_DESKTOP_CLIENT_ID=...
GOOGLE_DESKTOP_CLIENT_SECRET=...
```

Then add `--dart-define-from-file=.env.google` to `flutter run` and `flutter build`. Without it, the app works but can't sync on a Mac.

The only scope that the app asks for is `drive.appdata`: a hidden folder of its own, and none of the other files in someone's Drive.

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

## Change the database

The tables and queries are in `lib/data/journal.drift`. After changing it, run `dart run build_runner build`.

A change to the tables also needs a new `schemaVersion` and a migration step in `lib/data/journal_database.dart`. Then run `dart run drift_dev make-migrations`, which saves a snapshot of the new tables in `drift_schemas`, and writes what the migration tests need. Never change the snapshot or the migration step of a version that someone has used.
