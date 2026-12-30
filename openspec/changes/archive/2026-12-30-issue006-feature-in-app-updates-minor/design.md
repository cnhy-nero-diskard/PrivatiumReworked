# Design

## Context

See proposal.md for why this is needed, and the specs for what it has to do. This is what the design has to work with:

- **Sync is the app's only way to the internet.** `SyncStorage` (`lib/sync/storage.dart`) knows files by their names, and reads and writes them whole, in memory. `Sync` keeps the sign-in to itself and closes its storage when the journal locks. The app has never deleted a file in the folder so far.
- **A sync goes step by step** (`SyncEngine.sync()`). A keyring from a newer version ends it at the second step, right after the folder was listed.
- **All sealed files share one format version**, `FileSealer._version`.
- **1.0.0 and 1.0.1 are out there.** They leave out files whose names they don't know (`SyncFolder.add`), and read only `name` and `platform` from a device record.
- **Locking throws every page away**, as the vault's status is the key of the `MaterialApp`. What stays is `PrivatiumApp`, where saving, locking and quitting come together (`_leave` and `_finish`).
- **Android ends an app to update it, and never goes back** to a lower build number without uninstalling, which deletes the journal.
- A release APK has about 29 MB.
- The project is about to rest for a while, so the next release can be far off.

## Goals / Non-Goals

**Goals:**

- An old version always finds its way to a new one, whatever the new one has changed.
- There is no moment in which an update can cost something that was written.
- Everything but Android's installer can be tested without a phone.
- No new package, no new host, and nothing that somebody has to look after while the project rests.

**Non-Goals:**

- Putting the copy of the journal back from inside the app. The README says how to do that on a Mac. On the phone it would take a release that does it.
- A choice of versions, or more than the newest update in the folder.
- APKs for other processors than arm64, or split APKs.
- Updates for a device that doesn't sync.

## Overview

```
 Mac                                Drive folder            Phone
 ----------------------------       --------------          ----------------------------
 tool/release.sh
   checks, builds, tags
   keeps the APK
        |
        v
 Settings > Send update
   reads the APK
   1. sends it              ----->  update.<build>.apk
   2. writes the note       ----->  update.enc      ----->  sync, step 2: a newer version
   3. removes older APKs                                    card: Update / Later
                                                                 | tap
                                                                 v
                                                            may the app install?
                                    update.<build>.apk ---> download to a file
                                                            check it
                                                            write it to Android's session
                                                            save all, lock, send the rest
                                                            Android asks, and installs
                                                            next unlock: what's new
```

## Decisions

### 1. One sealed note next to an APK that isn't sealed

The folder gets `update.enc`, which is replaced with each update, and `update.<build>.apk` with 12 digits like the ops files. A device only needs the newest update, and the MD5 in the listing tells whether the note has changed.

The APK is no secret, as the source is public. Its SHA-256 is in the note, which nobody can make without the journal's key, and Android checks its signature. Sealing it would take a new format for streams, because `FileSealer` works on whole files in memory.

*Instead of:* properties of the APK in Drive, which Google can read and change, and which `SyncStorage` knows nothing about. Or a list of all versions, which nobody needs.

### 2. Each kind of sealed file has a format version of its own, and the note's stays 1

`SealedType` gets a `version`, and `FileSealer` uses that in place of `_version`. The note is `update(5)`:

| Field | Holds |
| --- | --- |
| `version` | What people see, such as 1.2.0 |
| `build` | The build number, which decides what is newer |
| `size` | The size of the APK in bytes |
| `sha256` | The SHA-256 hash of the APK, in hex |
| `news` | What's new, as plain text out of the changelog |
| `android` | The oldest Android that the APK runs on, as an API level. Optional, from 1.1.1 on |

The first five never change. More can be added, like `android`, but stays optional for good, because the Mac app that sends an update is the version before it. A sample made without the app's code, like `test/sync/sealed_ops.json`, keeps a test on that.

The plan's rule that a field may only be added with a new format version is about records that other devices write again. A note and a device record are only written by whoever made them, so an older app can ignore what it doesn't know. The plan has to say so.

Replacing the data key is planned for later. A note under a new key would be unreadable for a phone that doesn't have it yet, so that change has to keep the note under the old key until every device has updated. That goes into the plan too.

### 3. The check is the second step of a sync

Right after `_look()`, the engine compares the note's MD5 with the one it knows, reads and opens the note if that has changed, stores the result, and reports it before the next step starts. It swallows what goes wrong with the note, but not `SyncStopped`. A sync for someone who is leaving skips it.

A note with another key is only taken for a damaged one if the files next to it are this journal's. If they aren't, another journal has taken the folder, which is what the next step says, and there is no update for this one.

*Instead of:* a check at the end, which wouldn't run just when an update is needed most. Or one of its own next to sync, which would list the folder twice.

### 4. An updater that lives above the pages

`Updater` (`lib/updates/updater.dart`) is a `ChangeNotifier` that `main.dart` makes and gives to `PrivatiumApp`, next to the vault and sync. It listens to both and has the state. The pages only show it, so a lock doesn't end an update.

```
 none --> available --> downloading --> ready --> installing --> (Android ends the app)
              ^            |    ^         ^            |
              |          stopped|         |            |
              +---- cancel -+---+         +-- not installed, or unlocked --+
```

What has to outlive the app is in the `meta` table, which needs no change of the tables:

| Row | Holds | Goes |
| --- | --- | --- |
| `sync.update` | The MD5 of the note, and what was in it or that it can't be read | With the note. Joining another journal deletes all `sync.` rows |
| `update.later` | For which build "Later" was tapped, and until when | When it is replaced |
| `update.wanted` | For which build "Update" was tapped | On cancel, once the APK is there and checked, with a newer note, or if another try would have to start over |
| `update.seen` | The version that this journal was last opened with | When it is replaced |

Why the last install didn't work is only in memory, for the unlock screen. There is nothing private in it.

### 5. Long transfers get a way to the folder of their own

`Sync.openFolder()` opens another storage with the sign-in of the session, which closes it when the journal locks or sync is turned off. The session's own storage isn't fit for this: it keeps the ids of the files from its last listing, and a sync that is stopped closes it. Syncs go on during a download.

### 6. The storage can pass on files in parts

`SyncStorage` gets `download(name, from:)`, which returns the bytes as they arrive, and `upload(name, file, onProgress:)`, which reads from a `FileBytes`. That interface moves out of `lib/imports/zip.dart`, as it isn't only for imports any more.

For Drive, a download that goes on uses `PartialDownloadOptions` of the package. The package compares the length of the answer with the range, so the request has to ask for `accept-encoding: identity`. Otherwise `dart:io` asks for gzip. If the answer still isn't the part that was asked for, the download starts over, once. An upload uses resumable parts of 4 MiB, as `write` does for large files.

The APK goes to `updates/` in the app's cache folder, under a name with the build number and the start of its hash. So a part is only ever continued with the same file. Android may empty that folder, and then the download starts over. The hash is taken over the whole file at the end, on another isolate. Until then the name ends in `.part`, so a file without that is one that has passed.

*Instead of:* Android's DownloadManager, which would get the app's token for Drive, and shows notifications.

### 7. The Mac app reads the APK itself

An APK is a ZIP archive, and the app has a reader for those that only reads the parts it needs. `lib/updates/apk.dart` takes the app id, the version, the build number and the oldest Android that it runs on out of the binary `AndroidManifest.xml`, and what's new out of `assets/flutter_assets/CHANGELOG.md`. This was tried on the APK of 1.0.1: the manifest has 10 KB, and the result is the same as from `aapt2`.

So the note says what Android will see. *Instead of:* a second file from the release script, which could belong to another build. Or `pubspec.yaml` as an asset, which `--build-number` can overrule.

The Mac app doesn't look at the signing key. The release script does, and so does the phone.

### 8. The APK first, the note last, and one place that deletes

`UpdateSender` lists the folder, and sends nothing if the keyring in there is another journal's. Then it reads the note, and refuses a build number that isn't higher than the one in there. That leaves two ways to repair an update. The very same APK can go again if the one in the folder is gone or damaged, and a damaged note doesn't count. A note with another key is only taken for a damaged one if the keyring is this journal's. Without a keyring that can be read, it could be another journal's update.

An APK that was built again is another file, and the Mac only sends that with a higher build number. So wherever the phone asks for another APK, it says so.

It sends the APK, unless the very same file is there already from a try that was cut off. Then it compares the size and MD5 that Drive reports with those of the file that was shown to the owner. The SHA-256 for the note was taken in the same go, so what has arrived is what the note is about. Only then does it write the note.

After that it deletes older APKs. The function for that takes build numbers and makes the names itself, so it can't be given the name of another file. Its test uses a folder with every kind of file, and fails if anything else is deleted or changed.

### 9. The APK is checked twice

| Where | What |
| --- | --- |
| `lib/updates/` | Size and SHA-256, against the note |
| `AppUpdate.kt` | App id, build number and signing key, against the installed app and the note |

Android refuses an older build or another key by itself. But it would install another app next to this one without a word, and its errors say little. `SessionParams.setAppPackageName` makes sure of the app id once more.

The key is right if the installed app's certificate is in `getSigningCertificateHistory()` of the APK. That also allows a new key that the old one vouches for, as in M6. An APK in which no certificate is found is refused. Older versions of Android may only read the certificates of a file if `GET_SIGNATURES` is asked for too, so the code asks for both.

### 10. Write the session, lock, then commit

1. With the journal still open, `AppUpdate.kt` checks the APK and writes it into a `PackageInstaller` session. If there is no space, it shows now.
2. `PrivatiumApp._leave(Goal.install)` covers the pages and saves them. If that fails, or the vault has drafts that are only in memory, it says why, gives up the session and stays. Unlike for locking and quitting, there is no "anyway". If someone has pressed the keys to lock the journal meanwhile, the app goes on with that, before anything of it is on the screen again.
3. `_finish` does what it does for `quit`: it locks, waits for the file to be closed, and gives what is still to be sent 5 seconds. If the journal can't be closed, it stops here.
4. Then it commits the session in place of ending the app. Android reports `STATUS_PENDING_USER_ACTION` with its question, which the activity shows while it is in front, or else when it is again.

The intent for the results names the receiver, which isn't exported, and is mutable, because `commit` refuses any other from API 35 on. The app never asks for an install without a question (`USER_ACTION_REQUIRED`).

*Instead of:* committing first and saving when Android asks. Android doesn't say when it will end the app.

### 11. Unlocking takes the install back

Android's question can be left open for as long as someone likes, and answering it while the journal is open would end the app in the middle of a sentence. So the updater abandons the session as soon as the vault unlocks, and goes back to "ready". The APK is still there, so trying again costs nothing. Android also takes its question away without an answer, when someone goes to the home screen and comes back by the app's icon. It doesn't say so, and the unlock screen can't tell. So it says there what to do if the question is gone, which is to unlock the journal. Sessions that are left over from before are abandoned when the app starts, as each takes as much space as the APK.

### 12. The permission comes first, and the wish is remembered

If `canRequestPackageInstalls()` is false, "Update" says why Android has to allow it first, with the button "Open the setting". That one saves what is open, writes `update.wanted` and opens the setting for this app. Android 11 was reported to end the app when that changes. After the next unlock, the updater goes on if the wish is still there and Android allows it by now. If not, it forgets the wish and doesn't open the setting by itself. A download that was cut off goes on by the same row.

The wish only reaches as far as "ready". From there, the app goes on to the install by itself only while the page of the update is on screen, which it never is right after an unlock. Otherwise someone who says no to Android and unlocks the journal would be locked out and asked again.

Asking before the download means that nobody downloads 29 MB for nothing. For the same reason, the updater first compares the Android that the note asks for with the one on the phone, as the setting wouldn't help there. Once the APK has arrived, nobody could tell any more: `getPackageArchiveInfo` returns nothing for one that needs a newer Android, just as for one that is damaged.

### 13. What Android says, and what the app makes of it

| Android's status | In words |
| --- | --- |
| `ABORTED` with `DEVELOPER_VERIFICATION_FAILURE_REASON` | The developer couldn't be verified: the registration with Google, or no connection to check it |
| `ABORTED` with a message that begins with `INSTALL_FAILED_VERIFICATION_` | The same as for `BLOCKED` |
| `ABORTED` | Nothing was installed. Try again at any time |
| `BLOCKED` | Android or Play Protect has blocked it |
| `STORAGE`, or no room for the session | Free some space |
| `INCOMPATIBLE` | This version needs a newer Android |
| Anything else | Android's own message, and how to update by hand |

An app that targets API 36 gets the verification reason only as an extra of `ABORTED`, after the question. So looking at the status alone would call it cancelled. The constant is from API 36.1 and the app is compiled against 36, so its text goes into the code: `android.content.pm.extra.DEVELOPER_VERIFICATION_FAILURE_REASON`.

Play Protect looks at the APK after someone has answered Android's question with yes. If it hasn't seen it before, it asks whether to scan it, and opening another app then counts as a no. Android's documentation has `BLOCKED` for a no from there. The rehearsal on Android 17 got `ABORTED`, as if the owner had cancelled it, and only the message tells the two apart.

`explain()` keeps its words for a journal from a newer version. The unlock screen adds how to update by hand. The notices about sync get a flag that says whether an update would help, and then lead to the page of the update.

### 14. A device record says which version it is from

`DeviceInfo` gets `version` and `build`, both optional. `_meetDevices()` writes the own record again if it isn't what was sent last, and reads another one again if its MD5 has changed. The MD5 is kept in the `sync.device.<id>` rows that are there already. As a side effect, a device that was renamed tells the others its new name.

### 15. The journal is copied by the step that would change it

Drift calls `onUpgrade` after it has opened the file and before any transaction, so the file is complete and nothing is being written. There, `JournalDatabase.open` first calls a function that the vault has given it, and only then changes anything. The copy is made under another name, flushed, and then renamed to `journal.v<tables>.<day>.db`, next to the journal. The names have all that is needed to find and delete it later, even if the journal doesn't open.

If that day is still to come at an unlock, the clock was ahead when the copy was made, or it is behind now. Then the name gets today's date too, as in `journal.v4.2030-01-01.2026-12-30.db`, and the 30 days count from the first day in the name that has come. *Instead of:* putting today's date in the place of the other one. Then a clock that is behind at a single unlock would take days away from the copy, or all of them.

It is a copy of the encrypted file, so it has the same key. Checking its age is part of a successful unlock, and `_join()` deletes it once the journal has another key.

30 days is long enough to notice a bad release and fix it, and short enough that deleted entries don't live on for good. *Instead of:* keeping it until the next upgrade, which could be years.

### 16. What's new comes from `CHANGELOG.md`

One file with a section per version, bundled as an asset. The Mac app reads it out of the APK for the note, and an updated app reads its own for the time after. A test demands a section for the version in `pubspec.yaml`, so the pull request that raises the version has to write it.

If `update.seen` isn't there, the app writes it and shows nothing. So neither a new journal nor the first version with the updater greets anyone with news.

### 17. A release script that only touches this Mac

`tool/release.sh` goes through the requirements in the order of the spec and stops at the first problem. It finds earlier build numbers in the tags and in the folder of kept APKs, `~/Privatium-releases`. It compares the certificate of the new APK with the last one in there (`apksigner verify --print-certs`), and the identity with `tool/check_identity.sh`. A test compares its checks with the ones in the README, so that the two can't drift apart. It also stops if `android/key.properties` or `.env.google` isn't there, as a Mac app that was built without the second one can't sync.

The tag is a lightweight one, because an annotated tag would publish the owner's name and address once more. The script ends with what is left to do: push the tag, send the APK with the installed Mac app, and only then replace that app. If a release changes the sync format, the Mac would otherwise write it before the phone has anything to update to.

### 18. Only release builds take part

`Updater` gets `isEnabled`, which is `kReleaseMode` in `main.dart`. Without it, there is no card, no page and nothing to send, but the own version and those of the devices are still shown. Tests turn it on.

### 19. How it is tested

- **On any computer:** the sender, the check, the download and the updater run against the storages in memory and over HTTP that the tests have already, with a stand-in for the installer.
- **In emulators:** an entry point outside `lib` starts the app with a folder on the device in place of Google Drive. So two release builds can go through a whole update with a made-up journal and without a Google account. They are built in a clone of the repository, with a signing key made for this and another bundle id on the Mac. Nothing of that can be installed over the real app.
- **On the phone:** one real update by the owner. Only that shows what the phone's own version of Android does.

## Risks / Trade-offs

- **[A phone blocks installs that are started by an app, as reported for some Xiaomi phones]** → The app shows Android's error and how to update by hand, and `adb install -r` works as before. The real update comes before the project rests.
- **[Google's verification starts before the app is registered]** → Registering needs no code and can be done first. Until then, `adb` is not affected.
- **[A release with a mistake gets on the phone, which can't go back]** → A newer release fixes it, and the copy of the journal has what was there before. The rehearsal and the release script make it less likely.
- **[Two things are only known from documentation: how Drive answers a request for a part of a file, and what becomes of Android's question once its session is abandoned]** → The first only shows after a lost connection in real use, where the worst case is a download that starts over. The rehearsal has tried the second: whoever still answers with yes installs nothing.
- **[The copy takes as much space as the journal, and a full phone can't open the journal after an update]** → The unlock screen says so, and nothing has changed. Changing tables without a copy would be worse.
- **[Entries that were deleted live on in the copy]** → For 30 days at most, encrypted, and the README says so.
- **[A clock that jumps ahead deletes the copy early]** → Accepted. The copy is only a safety net.
- **[29 MB in someone's Google storage]** → Only the newest APK stays.
- **[Android ends the app while sealed changes are still being sent]** → They are in the journal, and the next sync sends them.

## Migration Plan

1. The owner registers the app with Google. This doesn't depend on any code.
2. Everything is merged and rehearsed in emulators.
3. Version 1.1.0 is the first one from `tool/release.sh`. It goes on the phone with `adb install -r`, as 1.0.1 can't update itself, and on the Mac by hand. The tables and the sync format stay the same, so the order doesn't matter this time, and no copy of the journal is made.
4. The next version, 1.1.1, is sent from the Mac and installed from inside the app. It can be any small change.

**Rollback:** The updater can be left alone at any point, as `adb install -r` goes on working. A release that turns out bad is replaced by one with a higher build number, which can have the older code in it. Update files can be deleted from the folder without harm.

## Open Questions

- Is 30 days right for the copy of the journal, and 7 days for "Later"? Both are the choice of this plan, and each is one number in the code.
