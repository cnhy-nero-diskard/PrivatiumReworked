# update-installation Specification

## Purpose

Lets the owner install a newer version on the phone from inside the app, while the journal stays at least as safe as with an update over a cable.

## Requirements

### Requirement: Nothing is downloaded or installed without a tap

The app SHALL start to download an update only after someone has tapped "Update". Android's own question before an install SHALL stay in place.

#### Scenario: An update is noticed

- **WHEN** a sync finds an update
- **THEN** the app shows it, and downloads nothing

#### Scenario: An update is wanted

- **WHEN** someone taps "Update"
- **THEN** the app downloads and checks it, and Android asks once more before it installs it

### Requirement: An update that this Android can't run isn't downloaded

The update note SHALL say which version of Android the update needs, if its APK does. If the phone has an older one, "Update" SHALL say so in place of downloading anything.

#### Scenario: Android is too old

- **WHEN** an update needs a newer Android than the one on the phone, and someone taps "Update"
- **THEN** the app says that, and neither downloads anything nor leads to the setting for installs

### Requirement: Someone can see and stop a download

The app SHALL show the size of an update before it is downloaded, and how far the download is. It SHALL be possible to cancel it at any time.

#### Scenario: Cancelling

- **WHEN** someone cancels a download
- **THEN** what has arrived is deleted, and the update is offered as before

### Requirement: A download goes on from where it stopped

After a lost connection, a lock or the end of the app, a download that wasn't cancelled SHALL go on from what is already there. It SHALL do so with the next sync, or when someone tries again. If it comes from GitHub, it SHALL do so after the next unlock in place of the next sync.

#### Scenario: The connection is lost

- **WHEN** the connection is lost halfway, and someone tries again once it is back
- **THEN** only the missing part is downloaded

#### Scenario: The journal locks

- **WHEN** the journal locks during a download, and someone unlocks it later
- **THEN** the download goes on by itself, from where it was

#### Scenario: The APK is gone from the folder

- **WHEN** the folder has the note of an update, but not its APK any more
- **THEN** the app says so, and that it may have to be sent again from the Mac
- **AND** once it is there again, the download goes on by itself with the next sync

#### Scenario: A newer update in the meantime

- **WHEN** an even newer version is sent before the download is done
- **THEN** what has arrived of the older one is deleted, and the newer one is offered

#### Scenario: The Mac sends it in the meantime

- **WHEN** a part has arrived from GitHub, and then the Mac sends the same APK through Google Drive
- **THEN** the rest comes from Google Drive, and nothing is downloaded twice

### Requirement: Only the announced update reaches Android

Before the app hands an APK to Android, it SHALL confirm that it has the size and checksum from the update note, that it is this app and signed with its key, and that its build number is the one from the note and higher than the installed one. If any of this is wrong, it MUST delete the APK and say so. What it says to do about that SHALL work on the Mac, which only sends another APK if that has a higher build number.

#### Scenario: A damaged APK

- **WHEN** the APK that has arrived doesn't have the checksum from the note
- **THEN** it is deleted, Android never sees it, and the app offers to download it again
- **AND** if that ends in the same way, sending the same APK again from the Mac helps

#### Scenario: Another app

- **WHEN** the APK belongs to another app, such as a debug build
- **THEN** it is deleted, and Android never sees it

#### Scenario: Another signing key

- **WHEN** the APK is signed with a key that isn't the one of the installed app
- **THEN** it is deleted, and the app says that this update wasn't built with the right key, to build one with that key and a higher build number, and not to uninstall the app for it

#### Scenario: Not a newer version

- **WHEN** the APK has the build number of the installed app, or a lower one
- **THEN** it is deleted, and Android never sees it

### Requirement: The app asks for the permission to install only when it is needed

If Android doesn't let the app install anything yet, "Update" SHALL lead to that setting before anything is downloaded, and say why. Once it is allowed, the update SHALL carry on, also if Android has closed the app in between.

#### Scenario: Android closes the app

- **WHEN** Android closes the app because the setting has changed, and someone opens and unlocks it again
- **THEN** the update carries on without another tap on "Update"

#### Scenario: Someone says no

- **WHEN** someone comes back without having allowed it
- **THEN** nothing is downloaded or changed, and the update is offered as before

### Requirement: The journal is saved and locked before an install

Before Android is asked to install an update, the app SHALL save everything that is open, lock the journal and close its file. Android ends the app during an install, and nothing of the journal SHALL depend on when that happens.

#### Scenario: An entry is still open

- **WHEN** an entry has text that isn't saved yet, and an update is about to be installed
- **THEN** the text is in the journal after the update

#### Scenario: The other devices are behind

- **WHEN** there are changes that weren't sent yet
- **THEN** the app sends them before the install, but waits no longer than when it quits, and the rest goes with the next sync

### Requirement: Nothing is installed while something isn't saved

If something that is open can't be saved, if the journal can't be closed, or if unsaved changes are only in memory, the app SHALL NOT start the install, and SHALL say why.

#### Scenario: The storage is full

- **WHEN** an open entry can't be saved because the storage is full
- **THEN** nothing is installed, the entry stays open, and the app says what is in the way

#### Scenario: Changes that are only in memory

- **WHEN** changes from an earlier lock couldn't be written to a file and are only in memory
- **THEN** nothing is installed, and the app says that they have to be saved first

#### Scenario: Someone wants to lock the journal meanwhile

- **WHEN** someone presses the keys to lock the journal while it is being saved for an install, and that is given up
- **THEN** nothing of the journal comes back on the screen
- **AND** it is locked, or the app asks whether to lock it without saving, as it does without an install

### Requirement: Android never installs while the journal is open

If someone unlocks the journal while Android still waits for an answer, the app SHALL take the install back, and offer the update again.

#### Scenario: Unlocking instead of answering

- **WHEN** Android's question was left unanswered, and someone unlocks the journal
- **THEN** answering the question installs nothing any more
- **AND** the update can be started again without another download

### Requirement: A finished download doesn't interrupt anyone

If the page of the update isn't on screen when a download is done, the app SHALL NOT lock the journal by itself. It SHALL offer to install the update instead.

#### Scenario: Writing in the meantime

- **WHEN** someone has gone back to an entry, and the download is done
- **THEN** they can go on writing, and the home screen says that the update is ready to install

### Requirement: The app says why an update wasn't installed

If an install doesn't happen, the app SHALL say why and what to do, already on the unlock screen. It SHALL have words of its own for an install that was cancelled, blocked, out of space, signed with another key, or whose developer Android couldn't verify. For anything else, it SHALL show what Android says, and how to update by hand.

#### Scenario: Cancelled

- **WHEN** someone answers Android's question with no
- **THEN** the app says that nothing was installed, and the update can be started again without another download
- **AND** it doesn't start again by itself when the journal is unlocked

#### Scenario: No space

- **WHEN** there isn't enough space for the download or the install
- **THEN** the app says so, and the journal is as it was

#### Scenario: Play Protect says no

- **WHEN** Play Protect doesn't let the update through, or nobody answers its question whether to scan it
- **THEN** the app says that the update was blocked, what Play Protect may have to do with it, and how to update by hand

#### Scenario: The developer isn't verified

- **WHEN** Android refuses the update because it couldn't verify the developer
- **THEN** the app says that this is about the registration with Google, and how to update by hand

#### Scenario: A reason that the app doesn't know

- **WHEN** Android fails with any other error, such as on a phone that blocks installs started by an app
- **THEN** the app shows the error, and how to update by hand

### Requirement: An update leaves the journal as it was

After an update from inside the app, the journal SHALL open with the same password, recovery code and biometric unlock, have every entry, and go on syncing.

#### Scenario: The first start after an update

- **WHEN** the phone was updated from inside the app, and someone unlocks the journal with a fingerprint
- **THEN** it opens with all entries, and syncs without another sign-in

### Requirement: The app says once what's new

The first time that a journal is opened after an update, the app SHALL show what's new in all versions since the last one. It SHALL NOT show this again, or if nothing says which version was there before.

#### Scenario: After an update

- **WHEN** someone opens the journal for the first time after an update
- **THEN** the app shows the new version and what's new in it
- **AND** it isn't there any more the next time

#### Scenario: A version was skipped

- **WHEN** a device goes from one version to the one after the next
- **THEN** the app shows what's new in both

#### Scenario: Nothing to compare with

- **WHEN** the journal is new, or was last open in a version that didn't have the updater yet
- **THEN** the app shows nothing, and remembers its version for the next time

### Requirement: An update leaves nothing behind

Once an update is installed or a newer one has taken its place, the app SHALL delete its APK. An install that was started but never finished SHALL be given up the next time that the app starts.

#### Scenario: After an update

- **WHEN** the app starts for the first time after an update
- **THEN** the APK is gone from the phone

### Requirement: Only release builds install updates

A debug or profile build SHALL NOT download or install an update, as the APK in the folder is another app than the one that runs.

#### Scenario: A debug build on the phone

- **WHEN** "Privatium debug" syncs with a folder that has an update in it
- **THEN** there is no way to download or install that

### Requirement: Updates take one more permission

For updates, the app SHALL ask Android for the permission to request installs and for no other.

#### Scenario: Comparing the permissions

- **WHEN** the permissions of the app are compared with the ones it had before
- **THEN** `REQUEST_INSTALL_PACKAGES` is the only new one

### Requirement: An update from GitHub is checked like any other

An update from GitHub SHALL only be downloaded after a tap, and SHALL pass the same checks as one from Google Drive before Android gets it. Where the app says what to do about a problem with it, that MUST work without sending anything from the Mac.

#### Scenario: Another signing key

- **WHEN** the APK of a release on GitHub is signed with a key that isn't the one of the installed app
- **THEN** it is deleted, Android never sees it, and the app says not to uninstall Privatium for it

#### Scenario: A damaged APK

- **WHEN** what has arrived from GitHub doesn't have the checksum from the note of the release
- **THEN** it is deleted, and the app offers to download it again

#### Scenario: The release is gone

- **WHEN** the release was taken down before the APK has arrived
- **THEN** the app says that it isn't on GitHub any more, and asks GitHub again for the newest one
