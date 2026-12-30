# update-discovery Specification

## Purpose

Lets every device find out that there is a newer version of the app, even when that version has changed what is synced, and shows which version each device has.

## Requirements

### Requirement: The app shows its own version

Settings SHALL show the version and build number of the installed app on both platforms, as the system knows them.

#### Scenario: Opening the settings

- **WHEN** someone opens Settings
- **THEN** it shows the version and build number, such as "Version 1.1.0 (4)"

### Requirement: Every sync looks for an update

A sync SHALL look for an update note as soon as it has listed the folder, unless someone is just leaving the app. It SHALL only read the note if that has changed since the last time.

#### Scenario: A newer version was sent

- **WHEN** the Mac has sent a newer version and the phone syncs
- **THEN** the phone shows that there is an update

#### Scenario: Nothing has changed

- **WHEN** a device syncs and the note is the one that it has read before
- **THEN** it doesn't read the note again, and still knows about the update

#### Scenario: The update files are gone

- **WHEN** a device syncs with a folder that doesn't have the note any more
- **THEN** it offers no update

### Requirement: Looking for an update never holds up sync

An update note that is missing, damaged or can't be fetched SHALL NOT make a sync fail or keep any change from being synced.

#### Scenario: A damaged note

- **WHEN** a device syncs with a folder in which the note is damaged
- **THEN** everything else is synced as usual
- **AND** Settings says that the last update can't be read and has to be sent again

#### Scenario: The note of another journal

- **WHEN** another journal has taken the folder, and its note is in there
- **THEN** the app offers no update, and doesn't say that the last one has to be sent again

### Requirement: An update is found when the rest of sync can't go on

A device SHALL find an update also when a newer version of the app has changed the keyring or the format of the synced files, so that the rest of its sync fails.

#### Scenario: A newer keyring

- **WHEN** another device has written a keyring that this version can't read, and an update was sent
- **THEN** the sync fails as before, and the update is offered

#### Scenario: A newer format

- **WHEN** another device has sent changes in a format that this version can't read, and an update was sent
- **THEN** the app says that it has to be updated, and the update is offered

### Requirement: Every version with the updater can read every update note

A later version of the app SHALL write update notes that the first version with the updater can read. A note can get more in it, but what was in the first one MUST NOT be changed or left out, whatever happens to the format of the other files.

#### Scenario: A note with more in it

- **WHEN** a note has fields that this version doesn't know
- **THEN** it ignores them, and offers the update

#### Scenario: The sync format gets a new version

- **WHEN** the format of any other file in the folder gets a higher version number
- **THEN** the note keeps the format version that it has now

### Requirement: Only a higher build number is an update

A device SHALL offer a version only if its build number is higher than that of the installed app.

#### Scenario: The same version or an older one

- **WHEN** the note has the build number of the installed app, or a lower one
- **THEN** the app says that it is up to date

### Requirement: The home screen offers an update quietly

While there is an update, the home screen SHALL show a card with its version, what's new and "Later". On the phone, it SHALL have "Update" too. "Later" SHALL hide the card for 7 days, or until there is an even newer version.

#### Scenario: There is an update

- **WHEN** the phone knows about an update and someone opens the journal
- **THEN** the home screen shows the card, and nothing else gets in the way

#### Scenario: Later

- **WHEN** someone taps "Later"
- **THEN** the card is gone, Settings still shows the update, and the card is back after 7 days

#### Scenario: Another one after that

- **WHEN** someone has tapped "Later" and an even newer version is sent the next day
- **THEN** the card shows the newer version after the next sync

### Requirement: Settings always says whether there is an update

Settings SHALL say whether the app is up to date or an update is available, also after "Later". While sync is off, it SHALL say that updates come through sync.

#### Scenario: An update is available

- **WHEN** there is an update and someone opens Settings
- **THEN** it shows the version of the update, and leads to it

#### Scenario: Sync is off

- **WHEN** the device doesn't sync
- **THEN** Settings says that updates come through sync, and not that the app is up to date

### Requirement: Messages that ask for an update lead to it

Where the open app says that it has to be updated, it SHALL offer the way to the update. If none was sent yet, it SHALL say how to send one, and how to update by hand.

#### Scenario: The update is there

- **WHEN** sync says that another device has a newer version, and someone taps that
- **THEN** the page with the update opens

#### Scenario: No update was sent yet

- **WHEN** sync says that another device has a newer version, but there is no update in the folder
- **THEN** the same page says how to send the update from the Mac, and how to update by hand

### Requirement: The unlock screen says how to update by hand

When a journal can't be opened because a newer version of the app has changed it, the unlock screen SHALL say how to update by hand, as nothing syncs while the journal is locked. On the phone, it SHALL warn that uninstalling the app deletes the journal.

#### Scenario: An older app on the phone

- **WHEN** someone tries to unlock a journal that a newer version has changed
- **THEN** the journal stays closed and unchanged
- **AND** the unlock screen says how to install the newer version from the Mac, and not to uninstall the app

### Requirement: The Mac app says when it is behind

When an update has a higher build number than the Mac app, the Mac app SHALL show that, and how it is replaced by hand. It MUST NOT download or install anything itself.

#### Scenario: Right after sending an update

- **WHEN** the Mac app has sent a version that is newer than itself
- **THEN** it says that this Mac still has the older version, and how to replace the app

### Requirement: Settings shows the version of every device

Settings > Sync SHALL show the version of each device that shares the journal. A device SHALL tell the others about a new version the next time that it syncs. If a device has never said which version it has, the app SHALL show that this is unknown.

#### Scenario: The phone was updated

- **WHEN** the phone has synced after an update, and then the Mac syncs
- **THEN** the Mac shows the new version of the phone

#### Scenario: A device without the updater

- **WHEN** a device has version 1.0.1 or older
- **THEN** the other devices show that its version is unknown

### Requirement: Versions without the updater go on syncing

Update files and the version of a device SHALL NOT disturb devices that have version 1.0.0 or 1.0.1.

#### Scenario: An update in the folder of an older device

- **WHEN** a device with version 1.0.1 syncs with a folder that has update files and device records with a version in it
- **THEN** it syncs everything as before, and reports no problem

### Requirement: Looking for updates needs no other connection

The app SHALL look for updates only in the journal's Drive folder and only as part of a sync. It MUST NOT connect to any other host for that, or look while the journal is locked or the app is closed.

#### Scenario: Which hosts are used

- **WHEN** a device looks for an update, downloads one or sends one
- **THEN** it connects to the same hosts of Google as any other sync, and to nothing else

### Requirement: Only release builds show updates

A debug or profile build SHALL NOT show an update, even if it syncs with a folder that has one.

#### Scenario: "Privatium debug" in the same folder

- **WHEN** a debug build syncs with a folder that has an update in it
- **THEN** it shows its own version, and no update anywhere
