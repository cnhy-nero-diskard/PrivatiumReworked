---
name: run-on-device
description: Build, install, and launch Privatium in debug mode on a selected Android emulator or phone, or on this Mac. Use when asked to run or try out the app from the current checkout or a named Git worktree.
---

# Run on device

A debug build is an app of its own, "Privatium debug" (`io.github.cnhynerodiskard.privatium.debug`), with a journal of its own. It goes next to the real app. The real one, `io.github.cnhynerodiskard.privatium`, can have a real journal in it, on the phone and on the Mac, and nothing in this skill may touch that.

1. Use the current checkout unless a worktree was named. Resolve it with `git worktree list` and confirm its branch and `pubspec.yaml`. Run all build commands there; don't switch the original checkout.
2. Use `flutter devices` to find the requested target. Prefer an Android emulator when none is specified. Ask if the choice is ambiguous or only a phone is available. If a requested wireless phone is missing, use [`adb-wireless`](../adb-wireless/SKILL.md). Use the selected ID with `flutter run -d` and the verified serial with `adb -s`; never act on all devices.
   - If an emulator has to be started, start it with `-read-only` on a port of its own, so that nothing in it is changed for good. Don't use or stop one that is already running for something else.
3. On Android, run:

   ```sh
   flutter run -d "$device" --debug --no-resident
   ```

4. On the Mac, build first, and only start the app if the check passes:

   ```sh
   flutter build macos --debug
   tool/check_identity.sh debug build/macos/Build/Products/Debug/Privatium.app
   open -n build/macos/Build/Products/Debug/Privatium.app
   ```

   If a "Privatium debug" from this checkout is already running, ask the user to quit it before building. Never quit or replace the Privatium in `/Applications`.
5. Leave out Google Drive unless sync is what is being tried. The Mac needs `--dart-define-from-file=.env.google` for it, and Android an OAuth client for the debug key, as [Set up Google Drive](../../../README.md#set-up-google-drive) describes. If the file is missing, say so. Don't copy it between checkouts or print it. Signing in is the user's to do. To try sync or updates without an account, use the stand-in for Google Drive in `tool/rehearsal/`.
6. Use made-up entries only. Screenshots and logs are fine in an emulator with a made-up journal, but never of the user's phone or screen.
7. Wait for Flutter to finish building, installing, and launching before reporting success. If Android refuses the install, stop and report it.

**Never** run `flutter install`, `flutter run --release` or `adb uninstall`, or clear the data of an app on a phone: they can delete a real journal without asking. **Never** start a release build on the Mac, as it opens the real journal.

Report the checkout, branch, device, app id, and launch result. Stop only the emulators and apps that you started, when they are no longer needed.
