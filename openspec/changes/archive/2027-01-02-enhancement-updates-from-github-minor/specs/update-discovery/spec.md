# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: Looking for updates needs no other connection`
- TO: `### Requirement: Only Google Drive and GitHub are asked about updates`

## MODIFIED Requirements

### Requirement: Only Google Drive and GitHub are asked about updates

The app SHALL look for updates in the journal's Drive folder as part of a sync, and on a phone also in the releases of Privatium on GitHub. It MUST NOT connect to any other host for that, or look while the journal is locked or the app is closed. On a Mac, it MUST NOT connect to GitHub.

#### Scenario: Which hosts are used

- **WHEN** a device looks for an update, downloads one or sends one
- **THEN** it connects to the hosts of Google that any other sync uses, and on a phone to `github.com` and the host under `githubusercontent.com` that has the files of its releases
- **AND** if it is sent on to any other host, it doesn't follow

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

### Requirement: The unlock screen says how to update by hand

When a journal can't be opened because a newer version of the app has changed it, the unlock screen SHALL say how to update by hand, as nothing looks for updates while the journal is locked. On the phone, it SHALL name the browser and the cable, and warn that uninstalling the app deletes the journal.

#### Scenario: An older app on the phone

- **WHEN** someone tries to unlock a journal that a newer version has changed
- **THEN** the journal stays closed and unchanged
- **AND** the unlock screen says how to install the newer version from GitHub or from the Mac, and not to uninstall the app

## ADDED Requirements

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
