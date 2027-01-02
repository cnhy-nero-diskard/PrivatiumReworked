# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: The release command only changes this Mac`
- TO: `### Requirement: A release leaves this Mac only after a yes`

## MODIFIED Requirements

### Requirement: A release leaves this Mac only after a yes

After all checks and builds have passed, and the release is kept and tagged, the release command SHALL ask whether to put it on GitHub. Without a yes, it SHALL NOT push or upload anything, and no answer counts as a no. It SHALL NOT send an update through the Drive folder or install anything. Those steps are left to the owner.

#### Scenario: After a release

- **WHEN** the release command is done and the owner hasn't said yes
- **THEN** GitHub, the Drive folder and the installed apps are as they were before
- **AND** the release stays kept and tagged on this Mac, and the command says how to publish it later

#### Scenario: After a yes

- **WHEN** the release was made and the owner says yes
- **THEN** it is on GitHub, and the Drive folder and the installed apps are as they were before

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

## ADDED Requirements

### Requirement: A release can be downloaded from GitHub

A release on GitHub SHALL have the tag of the version, the very APK that was kept, what's new in that version, how to install it without losing the journal, and the checksum of the APK. Nobody else SHALL see a new release there before all of its APK has arrived.

#### Scenario: Publishing a release

- **WHEN** the owner has said yes
- **THEN** the release is on GitHub under its tag, with the APK that was kept
- **AND** the command says where it is, and that the app only announces an update that was sent from the Mac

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

After publishing, the release command SHALL download the APK from GitHub without signing in, and compare it with the one that was kept. Only if they are the same SHALL it report success. For a release that is on GitHub already, it SHALL do only that, without a question.

#### Scenario: Another file arrives

- **WHEN** what can be downloaded isn't the APK that was kept
- **THEN** the command fails, and says how to take the release down

#### Scenario: The download doesn't work

- **WHEN** the APK can't be downloaded without signing in
- **THEN** the command fails, and running it again only tries the download again
