# Proposal

Source issue: [#6 In-app update system](https://github.com/cnhy-nero-diskard/PrivatiumReworked/issues/6).
There are no prerequisite changes.

## Why

A new version only gets on the phone with a cable, the Mac and `adb install -r`, and the wrong command there deletes the journal. Neither app says which version it is, so a device that is behind is only noticed once sync stops and asks for an update.

It is due now because Google's developer verification reaches all certified Android phones during 2027. From then on, an app whose developer isn't registered can only be updated over `adb` or through Android's "advanced flow" for unverified apps.

## What Changes

**On the phone**

- A sync notices a newer version. The home screen shows it with what's new, "Update" and "Later", and Settings always shows the installed version and whether there is a newer one.
- "Update" downloads the app from the Google Drive folder that sync already uses, checks it, saves and locks the journal, and hands it to Android, which asks before it installs. Nothing is downloaded or installed without a tap.
- Messages that ask for an update lead to it, also when a newer format is what keeps sync from working.
- After an update, the app shows once what's new.

**On the Mac**

- "Send update" in the installed app puts a signed release into the Drive folder: the app first, then a small encrypted note about it. It removes older update files and can't remove anything else.
- The Mac app says when it is behind itself. It is still replaced by hand.
- One command builds a release: it stops unless `main` is clean and the build number is new, runs the checks, builds both apps, confirms their identity and signing key, and tags the commit.

**On both**

- Settings > Sync shows the version of each device.
- Before an update changes the tables of the journal, the app keeps an encrypted copy of the journal as it was, for 30 days.
- Only release builds send, show or install updates.

**Not in this change**

- A Mac app that replaces itself. macOS quarantines what a sandboxed app writes, and blocks an app in quarantine that isn't notarized.
- Installing without asking, notifications, and checking while the app is closed or locked.
- GitHub Releases as the source. The privacy rules only allow connections to Google.

Nothing here is breaking. Versions 1.0.0 and 1.0.1 ignore the new files in the folder and go on syncing.

## Capabilities

### New Capabilities

- `app-releases`: How a version of the app is built, checked and tagged on the Mac, and sent to the owner's other devices through their Drive folder.
- `update-discovery`: How a device learns that there is a newer version, where the app shows it, and which version each device has.
- `update-installation`: How the phone downloads, checks and installs an update without putting the journal at risk, and what it says when that doesn't work.
- `journal-upgrades`: What happens to the journal when a new version of the app changes its tables, including the copy that is kept from before.

### Modified Capabilities

None. The project has no specs yet.

## Impact

- **App code**: new `lib/updates/` for the update note, the check, the download and sending. Changes in `lib/sync/` (storage, engine, sealed files, device records), `lib/data/journal_database.dart` and `lib/vault/` (copy before an upgrade), `lib/app.dart` and `lib/main.dart`, and the home, settings, sync and unlock screens.
- **Android**: a new permission, `REQUEST_INSTALL_PACKAGES`, a receiver for the result of an install, and a native class that checks and installs an APK.
- **macOS**: no new entitlement. The APK is chosen in a file dialog, which the sandbox already allows.
- **Drive folder**: two new kinds of files, `update.enc` and `update.<build>.apk`. Device records gain a version and are written again after an update.
- **Dependencies**: no new package.
- **Tools and docs**: new `tool/release.sh` and `CHANGELOG.md`. `README.md` (releases) and `docs/MVP_PLAN.md` (Drive layout, file format, privacy rules) change with them.
- **For the owner only**: registering the app and its signing key with Google, tagging the commit of 1.0.1, and one real update on the phone at the end. The first version with the updater still has to be installed with `adb install -r`, because 1.0.1 can't update itself.
