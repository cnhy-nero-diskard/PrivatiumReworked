# quick-notes Specification

## Purpose

Lets a writer capture a short thought without leaving the current page and find it again alongside full entries.

## Requirements

### Requirement: Notes have their own visual identity

Every quick note SHALL use a compact, tinted card with an amber edge, folded-note icon, sans serif thought and time when present. Its accessible name SHALL identify it as a quick note. It SHALL remain independently selectable in the timeline, search and Quick notes view.

#### Scenario: A day contains two notes and a full entry

- **WHEN** the reader views that day in either theme
- **THEN** each note has its own card under the shared date and the full entry keeps its editorial layout
- **AND** selecting Quick notes shows just the two cards for that day in their original order

### Requirement: Capture opens a lightweight composer

A new quick note SHALL open a focused plain text field in an Android bottom sheet or Mac popover. It SHALL need no separate title or formatting and offer optional date, time, mood, folder and tag controls under Details.

#### Scenario: A thought wraps onto several lines

- **WHEN** the writer enters a long thought on the phone
- **THEN** the text wraps and remains editable above the keyboard with Done reachable
- **AND** completing capture creates a single note without a separate body

#### Scenario: An existing note has a formatted body

- **WHEN** the reader opens a legacy note with additional body content
- **THEN** the full editor presents that content without silently changing its kind or discarding formatting

### Requirement: Finishing capture returns to the previous task

A quick note SHALL autosave independently. Done, Command-Enter on Mac and dismissal SHALL flush nonblank edits before closing, keep failed edits recoverable and leave no blank new note.

#### Scenario: A thought interrupts a longer entry

- **WHEN** the writer presses Command-Shift-N inside an entry, types a note and presses Command-Enter
- **THEN** one note is saved and focus returns to the original entry at the previous selection with its draft intact

#### Scenario: Dismissing an empty sheet

- **WHEN** the writer closes a new blank composer
- **THEN** the timeline and entry counts remain unchanged

#### Scenario: A save fails during dismissal

- **WHEN** the writer dismisses a nonempty composer and the write fails
- **THEN** the text remains available to retry and cannot be discarded silently

### Requirement: A note can grow into a full entry

Turn into entry SHALL open the same item as a full entry, keeping the thought as its editable title and preserving any body, journal date, optional time, creation timestamp, mood, folder and tags.

#### Scenario: Converting a note from filtered results

- **WHEN** the writer converts a note and the change is saved
- **THEN** it leaves the Quick notes results and appears once under Entries at its original journal date
- **AND** no duplicate or separate note remains
