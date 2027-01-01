# journal-management Specification

## Purpose

Guides the owner through opening, organizing and maintaining a private journal across their devices.

## Requirements

### Requirement: Setup makes recovery preparation explicit

Creating a journal SHALL show progress through password creation, recording the recovery code and checking three requested words. The first screen SHALL keep the existing option to join another device's journal when available.

#### Scenario: Creating a journal

- **WHEN** the owner enters matching passwords of at least ten characters and continues
- **THEN** the next step shows 24 ordered words and explains the consequences of losing both credentials
- **AND** the final step offers to show the words again and requires all three answers to be correct

#### Scenario: Setup times out

- **WHEN** an unfinished setup expires
- **THEN** the first step explains that it restarted and that the previous words must be discarded

### Requirement: Unlock offers the available ways back in

The branded lock screen SHALL provide password unlock, recovery code entry and the enabled device biometric option without showing journal content. It SHALL retain guidance for failed unlocks, missing or damaged journals and required manual updates.

#### Scenario: Switching to recovery

- **WHEN** the owner chooses Forgot your password
- **THEN** the screen explains how to enter the 24 words and offers a return to password entry

#### Scenario: Locking deliberately

- **WHEN** the owner locks the journal manually with biometrics enabled
- **THEN** the screen offers biometric unlock without immediately prompting or exposing the last page

### Requirement: Settings groups related actions

Settings SHALL group security, journal, preferences and app information. The existing password, recovery, biometric, automatic lock, sync, import, version and platform-specific update controls SHALL remain accessible under their existing availability rules.

#### Scenario: Finding the automatic lock duration

- **WHEN** the owner opens Security settings
- **THEN** the selected background delay and the choices of 1, 5 and 15 minutes are clear

#### Scenario: Personalizing the journal

- **WHEN** the owner opens Preferences
- **THEN** Appearance is reachable and the Mac also offers a keyboard shortcut reference

### Requirement: Organization preserves entries

Folder and tag management SHALL show item counts, offer creation and renaming, and require confirmation before deletion. Folder editing SHALL include a labeled color choice with a visible selection indicator.

#### Scenario: Changing a folder on a phone

- **WHEN** the owner edits a folder from Manage in Filters
- **THEN** a sheet shows its name and selected color with Save and Cancel actions
- **AND** saving updates its appearance in filters and the timeline

#### Scenario: Removing a used tag

- **WHEN** the owner asks to delete a tag with entries
- **THEN** the confirmation explains which tag is affected and that entries will remain
- **AND** confirming removes the tag from active filters without deleting entries

### Requirement: Import remains reviewable

The import flow SHALL distinguish selecting the source, reviewing what will be added, and completion for Diaro and the old Privatium.

#### Scenario: Some records may be duplicates

- **WHEN** a preview contains uncertain entries and unreadable rows
- **THEN** the owner can review the reasons, select uncertain entries and see the resulting count before adding anything

### Requirement: Maintenance shows progress and next actions

Sync and update pages SHALL distinguish unavailable, idle, active and failed operations, with progress when known and the actions available for that state.

#### Scenario: Sync is running

- **WHEN** the owner opens Sync during a transfer
- **THEN** the page reports progress, avoids starting a second sync and retains device and version information

#### Scenario: A download is interrupted

- **WHEN** the owner returns to a partially downloaded update
- **THEN** the page identifies the incomplete download and preserves the applicable resume and cancel actions
