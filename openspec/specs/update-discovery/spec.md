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

Settings SHALL say whether the app is up to date or an update is available, also after "Later". It MUST NOT say that the app is up to date if it has no way to know. That is so while the device neither syncs nor looks on GitHub, or if it doesn't sync and GitHub has never answered.

#### Scenario: An update is available

- **WHEN** there is an update and someone opens Settings
- **THEN** it shows the version of the update, and leads to it

#### Scenario: Sync is off

- **WHEN** the device doesn't sync, and doesn't look on GitHub either
- **THEN** Settings says that it doesn't look for updates, and not that the app is up to date

#### Scenario: Only GitHub is asked

- **WHEN** a phone doesn't sync, and GitHub has answered that there is nothing newer
- **THEN** Settings says that the app is up to date

### Requirement: Messages that ask for an update lead to it

Where the open app says that it has to be updated, it SHALL offer the way to the update. If none was sent yet, it SHALL say how to send one, and how to update by hand.

#### Scenario: The update is there

- **WHEN** sync says that another device has a newer version, and someone taps that
- **THEN** the page with the update opens

#### Scenario: No update was sent yet

- **WHEN** sync says that another device has a newer version, but there is no update in the folder
- **THEN** the same page says how to send the update from the Mac, and how to update by hand

### Requirement: The unlock screen says how to update by hand

When a journal can't be opened because a newer version of the app has changed it, the unlock screen SHALL say how to update by hand, as nothing looks for updates while the journal is locked. On the phone, it SHALL name the browser and the cable, and warn that uninstalling the app deletes the journal.

#### Scenario: An older app on the phone

- **WHEN** someone tries to unlock a journal that a newer version has changed
- **THEN** the journal stays closed and unchanged
- **AND** the unlock screen says how to install the newer version from GitHub or from the Mac, and not to uninstall the app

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

### Requirement: Only Google Drive and GitHub are asked about updates

The app SHALL look for updates in the journal's Drive folder as part of a sync, and on a phone also in the releases of Privatium on GitHub. It MUST NOT connect to any other host for that, or look while the journal is locked or the app is closed. On a Mac, it MUST NOT connect to GitHub.

#### Scenario: Which hosts are used

- **WHEN** a device looks for an update, downloads one or sends one
- **THEN** it connects to the hosts of Google that any other sync uses, and on a phone to `github.com` and the host under `githubusercontent.com` that has the files of its releases
- **AND** if it is sent on to any other host, it doesn't follow

### Requirement: Only release builds show updates

A debug or profile build SHALL NOT show an update, even if it syncs with a folder that has one.

#### Scenario: "Privatium debug" in the same folder

- **WHEN** a debug build syncs with a folder that has an update in it
- **THEN** it shows its own version, and no update anywhere

### Requirement: A phone looks on GitHub once a day

After an unlock, a phone SHALL look on GitHub for a newer release, unless GitHub has responded within the last 24 hours. What it has found SHALL still be known without a connection. If GitHub can't be reached before it responds, the app SHALL try again after the next unlock, and say nothing about it in the meantime. A response without a readable note SHALL leave the last readable note unchanged, count toward the 24-hour interval, and not by itself count as an answer that the app is up to date.

#### Scenario: A newer release

- **WHEN** a release with a higher build number is on GitHub, and someone unlocks the journal the next day
- **THEN** the home screen offers it like an update from the Mac, and nothing is downloaded

#### Scenario: Looked already

- **WHEN** GitHub has answered an hour ago, and someone unlocks the journal again
- **THEN** the app doesn't connect to GitHub, and still knows what it has found

#### Scenario: No connection

- **WHEN** GitHub can't be reached before responding after an unlock
- **THEN** nothing gets in the way, sync goes on as usual, and the next unlock tries again

#### Scenario: No readable note

- **WHEN** GitHub responds, but the newest release has no readable note
- **THEN** the app keeps what it last found, and doesn't ask again for 24 hours
- **AND** if there was no readable note before, it doesn't say that the app is up to date

#### Scenario: The clock was wrong

- **WHEN** the last response seems to be from the future
- **THEN** the app looks again

### Requirement: Someone can look on GitHub at once

The page of the update SHALL have "Check now" on a phone that looks on GitHub. It SHALL look whenever it was last done, show that it is looking, and say what came of it, also if that didn't work.

#### Scenario: Right after a release

- **WHEN** the phone has looked this morning, a release is made, and someone taps "Check now"
- **THEN** the app shows the release

#### Scenario: It doesn't work

- **WHEN** someone taps "Check now" without a connection
- **THEN** the app says that it couldn't look on GitHub, and doesn't say that it is up to date because of that

### Requirement: Looking on GitHub can be turned off

A phone SHALL have a switch for looking on GitHub, which says what GitHub gets to see. It SHALL be on at first, and only count for this device. While it is off, the app MUST NOT connect to GitHub for anything.

#### Scenario: Turned off

- **WHEN** someone turns it off, and unlocks the journal on any later day
- **THEN** the app doesn't connect to GitHub, and updates from the Mac are found as before

#### Scenario: Turned off with an update from there

- **WHEN** someone turns it off while an update is offered or downloaded that is only on GitHub
- **THEN** the download ends, what has arrived is deleted, and the update isn't offered any more

### Requirement: GitHub learns nothing about the journal

What the app sends to GitHub SHALL be the same for everyone who has Privatium. It MUST NOT have the installed version, the device, an id, a cookie or a sign-in in it, or anything that depends on the journal.

#### Scenario: Two phones look

- **WHEN** two phones with other journals and other versions look on GitHub
- **THEN** their requests are the same

### Requirement: The newest version of both ways counts

If Google Drive and GitHub have an update, the app SHALL offer the one with the higher build number. If both have the same build number, the one from Google Drive SHALL count, and be downloaded from there.

#### Scenario: GitHub is ahead

- **WHEN** the Mac has sent a version, and a newer one is only on GitHub
- **THEN** the app offers the newer one

#### Scenario: The same in both

- **WHEN** a release is on GitHub and was sent from the Mac too
- **THEN** it is offered once, and downloaded from Google Drive

#### Scenario: "Later" counts for both

- **WHEN** someone has put off a version from GitHub, and the Mac sends the same one
- **THEN** it stays put off

### Requirement: A bad answer from GitHub changes nothing

If what GitHub answers is missing, too large, damaged or can't be true, the app SHALL take it for no answer. Nothing else in the app SHALL fail because of it. What is new in a release SHALL only be shown as plain text, without anything to open.

#### Scenario: A release without a note

- **WHEN** the newest release on GitHub has no note that the app can read
- **THEN** the app offers nothing from there, and keeps what it knew before

#### Scenario: A note with more in it

- **WHEN** the note of a release has fields that this version doesn't know
- **THEN** it ignores them, and offers the update
