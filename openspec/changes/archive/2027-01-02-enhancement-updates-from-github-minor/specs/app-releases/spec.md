# Spec Delta

## MODIFIED Requirements

### Requirement: A release can be downloaded from GitHub

A release on GitHub SHALL have the tag of the version, the very APK that was kept, what's new in that version, how to install it without losing the journal, and the checksum of the APK. Nobody else SHALL see a new release there before all of its files have arrived.

#### Scenario: Publishing a release

- **WHEN** the owner has said yes
- **THEN** the release is on GitHub under its tag, with the APK that was kept
- **AND** the command says where it is, and that phones find it within a day, or at once with "Check now"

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

## ADDED Requirements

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
