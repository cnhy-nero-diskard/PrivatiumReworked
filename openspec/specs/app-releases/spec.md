# app-releases Specification

## Purpose

Lets the owner build a version of the app on their Mac that the installed ones accept as an update, send it to their other devices without a cable or a server, and offer it as a download on GitHub.

## Requirements

### Requirement: A release is built from a clean, merged main

The release command SHALL build a release only if the current branch is `main`, the working copy has no changes or new files, and `main` is the same as on GitHub. Otherwise it MUST stop before it builds anything, and say what is wrong.

#### Scenario: Something isn't committed

- **WHEN** a file in the working copy was changed or added and the owner runs the release command
- **THEN** it stops and names the file
- **AND** nothing is built or tagged

#### Scenario: Something isn't merged

- **WHEN** `main` has a commit that GitHub doesn't have, or the other way round
- **THEN** it stops and says which of the two is behind

#### Scenario: Another branch

- **WHEN** the owner runs the release command on any other branch
- **THEN** it stops and says that a release is made from `main`

### Requirement: Every release has a version and build number of its own

The release command SHALL NOT build a version that has a tag already. If the tag has another build number, it SHALL stop. Otherwise it SHALL only go on with publishing that release. It SHALL refuse a build number that isn't higher than that of every earlier release, and a version for which the changelog doesn't say what's new.

#### Scenario: The build number wasn't raised

- **WHEN** the version is new, but its build number is the one of the last release
- **THEN** the command stops and names both build numbers

#### Scenario: Nothing says what's new

- **WHEN** the changelog has no section for the version
- **THEN** the command stops and says so

#### Scenario: Only the build number was raised

- **WHEN** the version has a tag, and the build number of that release is another one
- **THEN** the command stops and says that the version has to be raised

### Requirement: The project's checks pass before a release is built

The release command SHALL run every check that the README requires before a commit. It MUST stop at the first one that fails.

#### Scenario: A test fails

- **WHEN** one of the checks fails
- **THEN** the command stops and shows which one
- **AND** no release is built and nothing is tagged

### Requirement: Both apps are confirmed before the commit is tagged

The release command SHALL build the apps for Android and macOS, and confirm that both are the app with the real journal and have the version and build number of the source. It SHALL confirm that the APK is signed with the same key as the last release. Only then SHALL it tag the commit with the version.

#### Scenario: Everything is right

- **WHEN** both apps are confirmed
- **THEN** the commit has the tag `v<version>`
- **AND** the command says what is left to do, in the order to do it

#### Scenario: Another signing key

- **WHEN** the APK is signed with another key than the last release
- **THEN** the command stops, says that phones would refuse this update, and makes no tag

#### Scenario: There is no earlier release to compare with

- **WHEN** no APK of an earlier release was kept
- **THEN** the command shows the fingerprint of the signing key, and goes on only after the owner has confirmed it

### Requirement: A release leaves this Mac only after a yes

After all checks and builds have passed, and the release is kept and tagged, the release command SHALL ask whether to put it on GitHub. Without a yes, it SHALL NOT push or upload anything, and no answer counts as a no. It SHALL NOT send an update through the Drive folder or install anything. Those steps are left to the owner.

#### Scenario: After a release

- **WHEN** the release command is done and the owner hasn't said yes
- **THEN** GitHub, the Drive folder and the installed apps are as they were before
- **AND** the release stays kept and tagged on this Mac, and the command says how to publish it later

#### Scenario: After a yes

- **WHEN** the release was made and the owner says yes
- **THEN** it is on GitHub, and the Drive folder and the installed apps are as they were before

### Requirement: The APK of every release is kept

The release command SHALL keep the APK of each release in a folder outside the repository, by its version and build number. It is what the next release is compared with, what is sent, and what the owner can back up next to the signing key.

#### Scenario: The build folder is emptied

- **WHEN** a release was made and the build folder of the repository is deleted
- **THEN** the APK of that release is still there

### Requirement: A release can be downloaded from GitHub

A release on GitHub SHALL have the tag of the version, the very APK that was kept, what's new in that version, how to install it without losing the journal, and the checksum of the APK. Nobody else SHALL see a new release there before all of its files have arrived.

#### Scenario: Publishing a release

- **WHEN** the owner has said yes
- **THEN** the release is on GitHub under its tag, with the APK that was kept
- **AND** the command says where it is, and that phones find it within a day, or at once with "Check now"

### Requirement: Publishing goes on where it stopped

If a release is kept and tagged, but not all of it is on GitHub, running the release command again SHALL go on with what is missing, after another yes. It MUST NOT build the release again, as that would be another file, and MUST NOT move or delete a tag.

#### Scenario: The tag wasn't pushed

- **WHEN** the tag couldn't be pushed and the command is run again
- **THEN** it pushes the tag and makes the release

#### Scenario: Only the tag was pushed

- **WHEN** GitHub has the tag but no release, and the command is run again
- **THEN** it makes the release

#### Scenario: The APK was cut off

- **WHEN** GitHub has an unpublished draft of the release, and the command is run again
- **THEN** it sends the whole APK and publishes that draft

#### Scenario: Something was merged since

- **WHEN** `main` has changed after the release was made, but not its version
- **THEN** what is published is what was released, and nothing of what came later

#### Scenario: The APK is gone

- **WHEN** the version has a tag, but its APK isn't in the folder of kept ones
- **THEN** the command stops and says which file is missing, and GitHub stays as it was

#### Scenario: Another tag

- **WHEN** GitHub has the tag on another commit, or the commit of the tag isn't in `main`
- **THEN** the command stops and says so, and GitHub stays as it was

### Requirement: What was published is confirmed as anyone gets it

After publishing, the release command SHALL download the APK and the note of the release from GitHub without signing in, and compare them with the ones that were kept. Only if they are the same SHALL it report success. For a release that is on GitHub already, it SHALL do only that, without a question.

#### Scenario: Another file arrives

- **WHEN** what can be downloaded isn't the APK that was kept
- **THEN** the command fails, and says how to take the release down

#### Scenario: The download doesn't work

- **WHEN** the APK can't be downloaded without signing in
- **THEN** the command fails, and running it again only tries the download again

#### Scenario: The note isn't where the app looks

- **WHEN** the address that the app asks doesn't have the note of this release
- **THEN** the command fails and says so, as no phone would find the release

### Requirement: The Mac app sends a release to the other devices

On a Mac that syncs, the app SHALL let the owner choose an APK and send it through the Drive folder that sync uses. Before it sends anything, it SHALL show the version, the build number, the size and what's new.

#### Scenario: Sending an update

- **WHEN** the owner chooses the APK of a new release and confirms that it should be sent
- **THEN** the app shows how far it is, and says when the update is there for the other devices

#### Scenario: Changing one's mind

- **WHEN** the owner cancels while the APK is being sent
- **THEN** no other device is told about the update

#### Scenario: Sync is off

- **WHEN** this Mac doesn't sync
- **THEN** the app says that updates are sent through sync, and offers no file to choose

### Requirement: Only a newer release of this app can be sent

The app SHALL refuse an APK that it can't read, one of another app, and one whose build number isn't higher than that of the last update that was sent. A debug build counts as another app. Only the APK of the last update itself SHALL be sent once more, if the one in the folder or its note is gone or damaged.

#### Scenario: A debug build

- **WHEN** the owner chooses the APK of a debug build
- **THEN** the app says that this isn't the app with the real journal, and sends nothing

#### Scenario: Sent before

- **WHEN** the owner chooses the APK of the last update, and the folder still has it as it was sent
- **THEN** the app says that it is there already, and nothing in the folder changes

#### Scenario: Not a higher build number

- **WHEN** any other APK has the same build number as the last update that was sent, or a lower one
- **THEN** the app says which version was sent last and that the next one needs a higher build number, and nothing in the folder changes

#### Scenario: The last APK is gone or damaged

- **WHEN** the folder doesn't have the APK of the last update any more, or not as it was sent, and the owner chooses it again
- **THEN** the app sends it again, and the other devices can download it

#### Scenario: The last note is damaged

- **WHEN** the note in the folder can't be read, and the owner chooses the APK that it was about
- **THEN** the app sends that update again

### Requirement: Another journal's folder gets no update

If the folder has another journal in it, the app SHALL send nothing and say why. Neither the update of that journal nor anything else in there SHALL change, as its devices couldn't read a note from here.

#### Scenario: Another journal has taken the folder

- **WHEN** the owner sends an update, and the folder has the keyring of another journal
- **THEN** the app says that there is another journal in Google Drive, and nothing in the folder changes

#### Scenario: Only a note of another journal

- **WHEN** the folder has no keyring that can be read, and its note was written with another key
- **THEN** the app sends nothing either, and the note stays as it is

#### Scenario: What another journal has left in this one's folder

- **WHEN** the folder has the keyring of this journal and a note with another key, which version 1.1.0 could leave there
- **THEN** that note counts as damaged, and the next update replaces it

### Requirement: An update is announced only once it has arrived

The app SHALL send the APK first, confirm that the folder has exactly that file, and write the update note last. Until the note is there, no device SHALL see a new version.

#### Scenario: The connection is lost halfway

- **WHEN** the connection is lost while the APK is being sent
- **THEN** the other devices see no new version
- **AND** sending the same APK again works

#### Scenario: The file changes while it is being sent

- **WHEN** what has arrived isn't what was shown to the owner, such as after another build
- **THEN** no note is written, and the app asks for the file again

### Requirement: Sending can only remove older update files

Once the note is written, the app SHALL remove the APKs of older updates from the folder. It MUST NOT remove or change any other file there, as the journal of every device is in the same folder.

#### Scenario: A folder with a journal in it

- **WHEN** an update is sent to a folder with a keyring, device records, changes, snapshots and an older update
- **THEN** the older APK is gone, and every file of the journal is still there and unchanged

#### Scenario: Cleaning up fails

- **WHEN** an older APK can't be removed
- **THEN** the update counts as sent all the same, and the next one removes it

### Requirement: An update says nothing about the journal

The update note SHALL be encrypted with the key of the journal. Without that key, nobody can see more of an update than the app itself and the names, sizes and upload times of its files, and nothing of the journal.

#### Scenario: Someone looks at the folder without the key

- **WHEN** someone who doesn't have the journal's key reads the files of an update
- **THEN** they find the app and its build number, but not what is in the note, and nothing that was written in the journal

### Requirement: Only release builds send updates

A debug or profile build of the Mac app SHALL NOT offer to send an update.

#### Scenario: A debug build on the Mac

- **WHEN** someone opens the settings of "Privatium debug" on a Mac that syncs
- **THEN** there is nothing to send an update with

### Requirement: A release has a note that the app can read

The release command SHALL make a note out of the APK that it has confirmed, keep it next to that, and publish both together. The note SHALL have the version, the build number, the size and checksum of the APK, what's new, and the oldest Android that it runs on. What the first version that looks on GitHub reads in it MUST NOT be changed or left out later.

#### Scenario: Making a release

- **WHEN** a release was kept and tagged
- **THEN** its note is next to the APK, and says the same as the app on the Mac would about that APK

#### Scenario: Going on with it later

- **WHEN** a release is published in a later run
- **THEN** the note is the one that was kept with the APK, and isn't made again

#### Scenario: A required note was lost

- **WHEN** the tagged release includes phone update discovery, but its kept note is missing
- **THEN** the command stops before publishing and names the note file to restore

#### Scenario: A release predates phone update discovery

- **WHEN** the tagged release predates phone update discovery and has no note
- **THEN** the command can confirm and report the APK without a note
