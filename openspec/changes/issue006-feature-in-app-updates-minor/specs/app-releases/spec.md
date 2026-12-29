# Spec Delta

## Purpose

Lets the owner build a version of the app on their Mac that the installed ones accept as an update, and send it to their other devices without a cable or a server.

## ADDED Requirements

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

The release command SHALL refuse a version that has a tag already, and a build number that isn't higher than that of every earlier release. It SHALL also refuse a version for which the changelog doesn't say what's new.

#### Scenario: The build number wasn't raised

- **WHEN** the version is new, but its build number is the one of the last release
- **THEN** the command stops and names both build numbers

#### Scenario: Nothing says what's new

- **WHEN** the changelog has no section for the version
- **THEN** the command stops and says so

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

### Requirement: The release command only changes this Mac

The release command SHALL NOT push, upload or install anything. Those steps are left to the owner.

#### Scenario: After a release

- **WHEN** the release command is done
- **THEN** GitHub, the Drive folder and the installed apps are as they were before

### Requirement: The APK of every release is kept

The release command SHALL keep the APK of each release in a folder outside the repository, by its version and build number. It is what the next release is compared with, what is sent, and what the owner can back up next to the signing key.

#### Scenario: The build folder is emptied

- **WHEN** a release was made and the build folder of the repository is deleted
- **THEN** the APK of that release is still there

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

The app SHALL refuse an APK that it can't read, one of another app, and one whose build number isn't higher than that of the last update that was sent. A debug build counts as another app.

#### Scenario: A debug build

- **WHEN** the owner chooses the APK of a debug build
- **THEN** the app says that this isn't the app with the real journal, and sends nothing

#### Scenario: Sent before

- **WHEN** the APK has the same build number as the last update that was sent, or a lower one
- **THEN** the app says which version was sent last, and nothing in the folder changes

#### Scenario: The last note is damaged

- **WHEN** the note in the folder can't be read, and the owner chooses the APK that it was about
- **THEN** the app sends that update again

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
