# PrivatiumReworked
An overhaul of privatium, a self checkout journal keeping software I made over a year ago

The app itself is still called **Privatium**: a private, local-first journal for Android and macOS, built with Flutter. Entries are encrypted on the device and synced as sealed files to a hidden Google Drive app folder. There is no AI, no analytics and no server.

The old Next.js app in `cnhy-nero-diskard/privatium` stays as a read-only reference.

The build plan, with the architecture, data model, sync format, key handling and milestones, is in [docs/MVP_PLAN.md](docs/MVP_PLAN.md).

## Your password and recovery code

Setting up Privatium takes three steps, and the top of the page says which one you are on:

1. **Password:** choose one of at least 10 characters.
2. **Recovery code:** 24 words that you only see this once. Write them on paper, in order, and keep them apart from your phone and your Mac.
3. **Three words:** the app asks for three of the 24, to be sure that you have them. "Show the words again" goes back a step.

Nothing is kept until the last step is done. If the app closes before that, you start again, with other words.

| What you have | What you can do |
| --- | --- |
| Your password | Open the journal. In the settings under Security, change the password or get a new recovery code |
| Only the recovery code | Press "Forgot your password?" and type the 24 words. Then press "Forgot your password?" on the home page, and choose a new one |
| Neither of them | **Nobody can open the journal again, not even you.** There is no way to reset it |

There is nobody to ask for help with that. The key to your journal only exists locked up, once with your password and once with your recovery code. The app has no server, and what is in Google Drive is just as unreadable without one of the two.

A fingerprint, face or Touch ID only saves you typing. It opens the journal on the one device where you turned it on, until its fingerprints or faces change, and it can't set a new password or recovery code. So if that is all you have left, copy out what you want to keep while it still works.

All your devices share one password and one recovery code. To add one, connect Google Drive on the device that has your journal first, in Settings > Sync. Then choose "I have a journal on another device" on the new one.

## Find your way in the settings

On a phone, the settings are behind the gear at the bottom of the home page. On a Mac, they are at the bottom of the sidebar, and ⌘, opens them in any window.

| Group | What is in it |
| --- | --- |
| Security | When the journal locks by itself, unlocking with a fingerprint, face or Touch ID, "Change password" and "New recovery code" |
| Journal | "Sync" and "Import" |
| Preferences | "Appearance", and on a Mac "Keyboard shortcuts" |
| About | The version that you have, and whether there is a newer one. On a Mac, also "Send update" |

Folders and tags aren't in there, but where you use them: press the pencil next to their names in the filters.

## Choose how the journal looks

In Settings > Appearance, you choose how the journal looks on the device you are on. A made-up sample there shows every choice at once.

| Choice | At first | What it does |
| --- | --- | --- |
| Theme | System | System goes with the device, also while the app is open. Light and Dark stay, whatever the device does |
| Font of entries | Serif | Changes an open entry, and its title also in the list. Code always stays monospaced, and quick notes, the lines below a title and buttons sans serif |
| Text size of entries | Standard | Has five steps, from 88% to 150% of the standard size. The text size of the device still counts on top of that |

This only changes how entries are shown, and never what is in them. The fonts are those of the system, so nothing is downloaded. The title bar of the window on a Mac and the first moment while the app starts on Android always go with the device.

The three choices stay on the device, in the file `appearance.json` next to the folder with the journal. They aren't synced, so your phone and your Mac can look different. The file isn't encrypted, because the page that asks for your password already needs it, and it has nothing in it but these three choices. If it is missing, or something in it can't be read, the app uses what it had at first.

## Write in your journal

There is no button to save. What you write is saved two seconds after you start, and also when you leave the page, lock the journal or quit. The top of the page says "Saving…", "Saved" or "Not saved". If it isn't saved, the page says why and has "Try again", and the app asks before anything is lost.

| To | Do this |
| --- | --- |
| Write an entry | Press "New entry" and type. It already has the date and the time, and the title can stay empty |
| Write down a thought in the middle of something | Press "New quick note", type, and press "Done". That also works while an entry is open, which is then as you left it, with the cursor at the same place |
| Change the date, the time, the folder, the mood or the tags | Press the line below the text that says what they are. Press it again to close them |
| Make a quick note longer | Press "Turn into an entry". It stays the same item, with its date, folder, mood and tags. The thought becomes the title, and there is room to write below it |
| See nothing but the writing | Press "Focus mode" at the top. "Leave focus mode", Escape on a Mac or Back on a phone brings the rest back |

A quick note is a sheet over the page on a phone, and a small window in front of the journal on a Mac. Closing it in any way saves it, and an empty one leaves nothing behind. A note that says more than the one thought, such as one from another app, opens as a whole page and stays a note until you turn it into an entry.

At the bottom of an entry are the number of its words and characters, and about how long it takes to read, at 200 words a minute. That follows what you type, and leaves out the title. The app works it out on the device. Spaces count as characters, and the ends of lines don't. In Chinese and Japanese, each character also counts as a word.

If a phone has too little room above its keyboard, such as when it lies on its side, the bottom of the entry comes back when you close the keyboard.

On a Mac, there are keys for most of this, such as ⌘N for an entry, ⇧⌘N for a quick note, ⌘↵ to be done with it, and ⇧⌘F for focus mode. ⌘/ shows all of them. That page is also in the settings, and behind the keyboard next to them.

## Find something in your journal

The list has the newest day first. Quick notes are the amber cards between the entries of their day.

| To see | Do this | To go back |
| --- | --- | --- |
| Something by its words | Search. Every word has to be in it, and the start of a word is enough | Clear the search, or press Escape on a Mac |
| Only some of it | Open the filters. Folder, mood, dates, tags, and entries or quick notes all count together, also with a search | "Clear filters" takes all of them away and keeps the words of the search. Each one can also go on its own, next to the number of entries |
| One day | Press the calendar next to the name of a month. A dot is below each day that has something on it. The arrows go to another week, and a press on the dates in the middle to any day | "Back to all entries" or "Back to results" goes to where you were in the list. The × closes the calendar |
| Everything again | Press "Show everything" when nothing was found | It takes away the search, the filters and the day |

The calendar goes by the search and the filters too, so its dots are only for days with something that they let through.

On a Mac, a wide window has the filters, the list and the open entry next to each other. In a smaller one the filters make way for the entry, and are behind the button next to the search. In a narrow one there is either the list or the entry. An entry stays open while you change the size of the window, and what you type in it is saved before another one takes its place.

## Keep folders and tags in order

Press the pencil next to "Folders" or "Tags" in the filters. The page shows all of them, with the number of entries that each one has.

| To | Do this |
| --- | --- |
| Make a new one | Press "New folder" or "New tag". You can also add a tag while you write |
| Change its name, or the color of a folder | Press it. Two folders can't have the same name, and neither can two tags |
| Delete it | Press the bin next to it. The app first says how many entries it is on. They all stay in your journal, only without it |

If you were looking at only that folder or tag, the list goes back to what the other filters let through.

## Bring in entries from elsewhere

Settings > Import reads a backup or a CSV file from Diaro, or the Supabase project of the old Privatium. If your entries went from Diaro to the old Privatium, start with Diaro, because the old Privatium lost their times.

There are three steps: **Source**, **Review** and **Done**. Nothing is added until you press the button for it at the end of the review. There you see:

- **To add:** what is new, with its first and last day.
- **Not sure:** what may be in your journal already. Nothing of this is added unless you choose it in the list below. What you leave unchecked is not added, and the review still shows it as "Not sure" after the import, not as skipped.
- **Repeated in the file:** extra copies of the same row, which are ignored. Each distinct row is checked once.
- **Skipped:** what is in your journal already, or was imported before.
- **Left out:** what can't be imported, each with the reason.

You can import the same again later, and only what is new is added. Photos and other files aren't imported, so keep the backup for them.

## If something goes wrong

What needs you is at the top of the home page, with the most urgent first: changes that aren't saved, then sync, then news and updates. While you search or filter, only what isn't saved stays there, and the rest comes back afterwards.

- **"Your journal is missing":** the app has your key, but the file with your entries is gone or empty. It never makes a new one by itself. Put the file back where it says, such as from a backup, and try again. If you have none, start with an empty journal, and turn on sync in the settings to get back what was in Google Drive.
- **"Your last changes still aren't saved":** the journal locked while the storage was full or not working. What you had written is kept on the device, encrypted. Free some space, and tap it to try again. If it says to leave the app open, there was no room to keep them on the device either, so don't close the app before they are saved.
- **"Some of your last changes are lost":** what was kept of them is damaged, so nothing can bring them back. What was saved before that is still in your journal.
- **"Couldn't sync":** tap it to see why, and what to do. Until it works again, what you write stays on that device. If Google Drive can't be reached, there is nothing to do: the app tries again whenever you come back to it.
- **Another device says that something is damaged:** on the device that still has it, go to Settings > Sync and press "Send everything again", below "If something is wrong". "Stop syncing this device" is there too. It keeps your journal on the device and in Google Drive.
- **A new version has a mistake in it:** before a version changes the tables that your journal is in, it keeps a copy of the journal on the device for 30 days. If there is no room for that, it changes nothing, and says so. On a Mac, you can go back to the copy yourself, as described below. On a phone, nobody gets to the app's files, so a newer version without the mistake has to put things right. Don't uninstall the app to get rid of a version, as that deletes the journal and the copy.

### Go back to the copy of your journal

This is for a Mac. The copy is encrypted like the journal itself, and is never sent anywhere. It has all that was in there when the new version opened it for the first time. So it still has what you have deleted since then, until the 30 days are over.

1. Quit Privatium. If the version with the mistake is still in Applications, put another one there: the one before it, or a newer one. Otherwise it would change the copy in the same way.
2. In Finder, press Shift-Cmd-G and go to `~/Library/Containers/io.github.cnhynerodiskard.privatium/Data/Library/Application Support/io.github.cnhynerodiskard.privatium/vault`.
3. Move `journal.db` out of that folder, and also `journal.db-journal`, if there is one. Keep both until you are sure that nothing is missing.
4. The copy has a name like `journal.v4.2026-12-29.db`, with the version of its tables and the day that it was made. If the clock was wrong, there can be another day after that. Rename it to `journal.db`.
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

### Make a signing key, once

Android only takes an update that is signed with the same key as the app that is there. That is what tells your phone that an update really comes from you.

```sh
tool/android_key.sh
```

This asks you for a password, puts the key in `Privatium-key` in your home folder, and tells the build about it in `android/key.properties`, which Git ignores. It ends with the SHA-1 that the Android client in your Google Cloud project needs.

**Keep a copy of that folder and the password somewhere else.** Without them, the app on a phone can't be updated any more, only uninstalled together with its journal. Put the APK of your last release next to it, from `Privatium-releases` in your home folder. The next release is compared with that one, so that it can't get another key by mistake.

### Make a release

[Raise the version](#change-the-version) first, and get that into `main` with a pull request. Then run this on your Mac:

```sh
git switch main
git pull
tool/release.sh
```

It takes a few minutes, and stops at the first thing that is wrong. `main` has to be the same as on GitHub, and the version, the build number and the changelog have to be new. After [the required checks](#run-the-required-checks), it builds both apps. It confirms that they are the app with the real journal and have the new version, and that the APK is signed with the same key as the last one. Only then does it keep the APK in `~/Privatium-releases`, with a small note about it, and tag the commit.

If there is no earlier APK in there, it shows you the SHA-1 of the key. Compare that with the one of the Android client in your Google Cloud project, and type "yes" only if they are the same.

Then it asks whether to put the release on GitHub. Until you type "yes", nothing leaves your Mac. After that, it pushes the tag, and makes a [release on GitHub](https://github.com/cnhy-nero-diskard/PrivatiumReworked/releases) with the APK that it kept, what's new and the checksum. The note goes there too, as `update.json`, and is what phones go by. **Anyone can download the APK from then on, and phones with version 1.3.0 or later find it by themselves.** In the end, it downloads both files without signing in, and compares them with yours. This needs the [GitHub CLI](https://cli.github.com), signed in with `gh auth login`.

If you want to try the APK first, or if something goes wrong on the way, run `tool/release.sh` again later. It builds nothing then, and goes on with what isn't on GitHub yet. That works until you raise the version.

It doesn't send or install anything. That is left for you, and it ends with the commands for it. Keep to this order:

1. [Update your phone](#update-your-phone), from GitHub or from your Mac. For the second, open the Privatium that is still on your Mac, go to Settings > Send update, and choose the APK. The app shows the version, the build number, the size and what's new, and only then sends it.
2. Quit Privatium, and replace it with the new one.

If a version syncs in a new format, the Mac would otherwise use that before your phone has anything to update to.

**From version 1.3.0 on, your phone looks on GitHub for a new release by itself,** at most once a day, after you unlock your journal. Until it has that version, and for a release that isn't on GitHub, it only hears of an update that you have sent from your Mac. The app for the Mac never looks there. GitHub can tell from that on which days you open your journal, but sees nothing of what is in there. All that it sees is in the [privacy rules](docs/MVP_PLAN.md#privacy-rules).

The Mac refuses to send an APK of another app or of a debug build, and one whose build number isn't higher than that of the last one you sent. Only the newest APK stays in the folder that your devices sync with. It isn't encrypted, because it has nothing of your journal in it. If it is gone or damaged there, you can send the very same file again from `~/Privatium-releases`. One that you build again needs a higher build number.

The app for the Mac is signed without an Apple account, which is enough for the Mac that built it. A new version finds the journal of the last one.

### Update your phone

There are three ways, and all of them keep your journal: from inside the app, in the phone's browser, or with a cable.

From version 1.3.0 on, your phone finds a release on GitHub within a day, also if you don't sync. "Check now" on the page of the update, which is in Settings > About, looks at once. The switch "Look for updates on GitHub" on the same page turns that off. If you have sent the update from your Mac, your phone finds it with its next sync, which works from version 1.1.0 on. If it is in both places, it comes from your Google Drive.

Either way, the app says so on the home page and in the settings. After "Update", it downloads the APK and checks it, saves and locks your journal, and has Android ask you whether to install it. The first time, you also have to allow Privatium to install apps, in a setting that it leads you to.

"Later" hides the update on the home page for a week, but not in Settings > About. If the download stops halfway, what has arrived is kept. The rest comes after the next sync, or after the next unlock if it is from GitHub, or when you press "Resume" on the page of the update if it has only paused. If it stopped because the connection dropped, reconnect and press "Try again" there instead, and it goes on from what has arrived. "Cancel" deletes the part that has arrived, and gives up on it until you press "Update" again.

Google's Play Protect may then ask whether to scan the app, as it has never seen your build before. "Scan app" sends the app to Google, but nothing of your journal. "Install without scanning" is under "More details", and wants your fingerprint or PIN. Answer before you open Privatium again, or it counts as a no, and you have to start the update once more.

In the phone's browser, open [the newest release](https://github.com/cnhy-nero-diskard/PrivatiumReworked/releases/latest), download the APK and open it. The first time, you have to allow the browser to install apps. Android then asks whether to update Privatium, and Play Protect may ask the same as above.

With a cable, run this on the Mac:

```sh
adb install -r ~/Privatium-releases/Privatium-1.1.0+4.apk
```

**Use `adb install -r` for that, and nothing else.** `flutter install` uninstalls the app first, and `flutter run --release` does that when Android refuses the update. Both delete the journal on the phone, and don't ask.

If `adb` says `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, Privatium that the update has another signing key, or Android that the package conflicts with an existing one, uninstalling the app to get past that deletes the journal too. Build the update with the right key instead.

Some phones don't let an app install anything, whatever you allow. On a Xiaomi phone, F-Droid got `INSTALL_FAILED_INTERNAL_ERROR: Permission Denied`, until ["MIUI optimization" was turned off](https://gitlab.com/fdroid/fdroidclient/-/work_items/3409) in the developer options. If your phone has no such setting, or it doesn't help, use the browser or a cable.

### Register the app with Google

Android is beginning to ask who has made an app before it installs one. That started in Brazil, Indonesia, Singapore and Thailand on September 30, 2026, and the rest of the world is to follow in 2027. From then on, an app that nobody has registered only gets updates over `adb`, or through an "advanced flow" that takes a day to turn on.

A [limited distribution account](https://developer.android.com/developer-verification/guides/limited-distribution) is made for an app like this one. It is free, needs no ID and covers 50 devices, but it takes a Google account with 2-Step Verification and a Google payments profile. With that, register the package name `io.github.cnhynerodiskard.privatium` and the SHA-256 of your key in the Android Developer Console, and add your phone as a device. This shows the SHA-256, and asks for the password of the key:

```sh
"/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool" \
  -list -v -keystore ~/Privatium-key/privatium.jks | grep SHA256:
```

The console also wants an APK that proves that the key is yours, with a snippet in its `assets` folder. Put that into `android/app/src/main/assets`, and build the APK with `flutter build apk --release --target-platform android-arm64`. It is in `build/app/outputs/flutter-apk` then. Delete the snippet afterwards, as a release is only made if nothing was changed.

### Make a release after a long break

Everything around the app will have moved on, so go slowly:

1. See whether you still have `~/Privatium-key`, `android/key.properties`, `.env.google` and the last APK in `~/Privatium-releases`. Get back what is missing from your copy, and never make a new key for an app that is on a phone.
2. Install the version of Flutter that is in `.github/workflows/ci.yml`, and run [the required checks](#run-the-required-checks) on `main` before you change anything. What fails now isn't because of your change. A newer Flutter is a change of its own.
3. Look at whether the app is still registered with Google, and whether Android asks for anything new.
4. When `tool/release.sh` asks about GitHub, press Enter, and try the update in an emulator before you publish or send it. Install the last APK there, make a journal in it, and then do the same as for a phone, with the name that `adb devices` shows:

```sh
adb -s emulator-5554 install -r ~/Privatium-releases/Privatium-1.1.0+4.apk
```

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
