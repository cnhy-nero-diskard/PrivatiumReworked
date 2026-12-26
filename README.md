# PrivatiumReworked
An overhaul of privatium, a self checkout journal keeping software I made over a year ago

The app itself is still called **Privatium**: a private, local-first journal for Android and macOS, built with Flutter. Entries are encrypted on the device and synced as sealed files to a hidden Google Drive app folder. There is no AI, no analytics and no server.

The old Next.js app in `cnhy-nero-diskard/privatium` stays as a read-only reference.

The build plan, with the architecture, data model, sync format, key handling and milestones, is in [docs/MVP_PLAN.md](docs/MVP_PLAN.md).

## Run the required checks

Run these from the repository root before every commit, once the Flutter app exists (milestone M0 in the plan). The OpenSpec autoship skill runs this section's checks before each checkpoint.

```sh
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build apk --debug
```

On a Mac, also run `flutter build macos --debug`.
