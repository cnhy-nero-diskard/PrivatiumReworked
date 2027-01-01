# journal-writing Specification

## Purpose

Keeps writing and reading central to the editor while protecting unsaved work across navigation and locking.

## Requirements

### Requirement: The editor starts with writing space

The full editor SHALL put an optional title directly above the body. A compact summary of the date and details SHALL stay at the bottom of the page, below the body. Details SHALL expose the date, optional time, folder, mood and tags on demand. Rich formatting SHALL be reachable above the Android keyboard and at the top on Mac.

#### Scenario: Starting a new entry

- **WHEN** the writer starts a new entry
- **THEN** they can type directly into the body without filling in a title or details
- **AND** the current date and time are supplied automatically

#### Scenario: Reading an existing entry

- **WHEN** an existing entry opens on a phone
- **THEN** the keyboard stays closed until the reader chooses to edit
- **AND** expanding and closing Details retains the text, selection and changes including a removed time

#### Scenario: Details of a long entry

- **WHEN** an entry is longer than the page
- **THEN** its summary and its counts are in view at the bottom without scrolling
- **AND** nothing stands between its title and its text

### Requirement: Focus mode preserves the writing session

Focus mode SHALL hide surrounding navigation and secondary controls while keeping writing, save failures, a way out and immediate locking available.

#### Scenario: Returning to the timeline layout

- **WHEN** the writer enters focus mode, types and exits focus mode
- **THEN** the previous layout and browsing context return with the same editor, insertion point and new text

### Requirement: Reading statistics stay local

The editor SHALL show a word count, a character count and an estimated reading time below the body, derived locally from the current body and excluding formatting markup. They SHALL stay in view while someone types, unless the keyboard of a phone leaves too little room.

#### Scenario: Formatting a paragraph

- **WHEN** the writer changes only a paragraph's styling
- **THEN** the counts and the reading estimate stay the same

#### Scenario: An empty body

- **WHEN** the body is empty
- **THEN** both counts are zero and no positive reading time is shown

### Requirement: The editor reports actual save state

The app SHALL distinguish pending, saved and failed changes. It SHALL start autosave within two seconds of a change and flush pending work when leaving, becoming inactive, locking or quitting. An empty new entry SHALL leave no record.

#### Scenario: Typing during a save

- **WHEN** a save completes while newer edits are pending
- **THEN** the app withholds Saved until the newer edits have also succeeded

#### Scenario: Switching entries after a failed write

- **WHEN** a different item is selected and the current changes cannot be saved
- **THEN** the writer can retry or stay with the draft
- **AND** the app requires explicit confirmation before abandoning unsaved work

### Requirement: Locking protects all writing surfaces

Locking SHALL hide every editor and overlay immediately, including during transitions. Automatic lock SHALL preserve unsaved work through the existing encrypted draft recovery process. Manual lock and quit SHALL keep the journal covered while resolving a failed save.

#### Scenario: A quick note is open above an entry

- **WHEN** automatic lock occurs with both drafts pending and saves fail
- **THEN** neither draft is visible or accessible while locked
- **AND** after unlock the app attempts recovery for each draft and reports unresolved failures

#### Scenario: Manual lock during focus mode

- **WHEN** Command-L is pressed during an edit that cannot be saved
- **THEN** the journal disappears immediately and any decision about leaving is presented over the cover
