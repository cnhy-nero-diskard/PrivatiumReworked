# journal-upgrades Specification

## Purpose

Keeps the journal safe when a new version of the app changes its tables, so that a release with a mistake in it can't cost anyone an entry.

## Requirements

### Requirement: The journal is copied before its tables change

Before a new version of the app changes the tables of a journal, it SHALL keep a complete copy of the journal as it was, on the same device. A version that doesn't change the tables SHALL NOT make a copy.

#### Scenario: A version with new tables

- **WHEN** a journal with older tables is unlocked for the first time by a version that changes them
- **THEN** there is a copy that has every entry, folder, tag and setting from before, with the older tables

#### Scenario: A version without new tables

- **WHEN** a journal is unlocked by a new version that has the same tables
- **THEN** no copy is made

### Requirement: Without a copy, nothing is changed

If the copy can't be made, the app MUST NOT change the tables. The journal SHALL stay locked and as it was, and the app SHALL say why and let someone try again.

#### Scenario: The storage is full

- **WHEN** there is no room for the copy
- **THEN** the journal stays locked and unchanged, and the unlock screen says that there is too little space for a copy

#### Scenario: Trying again

- **WHEN** someone has freed some space and unlocks the journal again
- **THEN** the copy is made, the tables are changed, and the journal opens

#### Scenario: Cut off while copying

- **WHEN** the app ends before the copy is complete
- **THEN** the unfinished copy never counts as one, and the next unlock makes a new one before it changes anything

### Requirement: The copy is as safe as the journal

The copy SHALL be encrypted with the same key as the journal, and SHALL NOT leave the device.

#### Scenario: Reading the copy without the key

- **WHEN** someone gets hold of the copy, but has neither the password nor the recovery code
- **THEN** they can read as little of it as of the journal itself

#### Scenario: Syncing

- **WHEN** a device that has a copy syncs
- **THEN** the copy isn't sent anywhere

### Requirement: The copy is only kept for a while

The app SHALL keep no more than one copy, and SHALL delete it the first time that the journal is opened after 30 days. Entries that someone deletes live on in it until then. While the day that it was made is still to come, as the clock was ahead then or is behind now, the 30 days SHALL count from the first time that the journal is opened like that.

#### Scenario: A month later

- **WHEN** the journal is opened more than 30 days after the copy was made
- **THEN** the copy is deleted

#### Scenario: The clock was ahead

- **WHEN** the clock was years ahead when the copy was made, and the journal is opened once it is right, and again more than 30 days later
- **THEN** the copy is still there the first time, and is deleted the second time

#### Scenario: The clock is behind for a while

- **WHEN** the journal is opened while the clock is behind, and again after it was put right
- **THEN** the copy stays until 30 days after it was made

#### Scenario: Two upgrades in a row

- **WHEN** another version changes the tables while there still is a copy
- **THEN** the new copy takes the place of the old one, once it is complete

#### Scenario: The journal becomes part of another one

- **WHEN** the journal on this device joins another journal and gets its key
- **THEN** the copy is deleted, as nothing could open it any more

### Requirement: The copy can take the journal's place

A copy that is put where the journal was SHALL open with the same password, like a journal from a backup.

#### Scenario: Going back

- **WHEN** the copy is put in the place of the journal, and someone unlocks it on a device that syncs
- **THEN** it has everything from before the upgrade
- **AND** the next sync brings back what was synced since then
