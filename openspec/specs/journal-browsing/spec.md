# journal-browsing Specification

## Purpose

Helps readers find a day, entry or quick note in a shared chronological timeline on either platform.

## Requirements

### Requirement: One timeline groups items by journal day

The timeline SHALL group entries and notes under one date per day in the existing newest-first order, with a pinned month and matching item count. Every item SHALL have an accessible date even when its visual date is shared.

#### Scenario: Loading more in the middle of a day

- **WHEN** the next batch starts on the last visible day
- **THEN** the additional items continue that day without a repeated date, skipped item or duplicate
- **AND** the month count includes matching items beyond the loaded batch

#### Scenario: Browsing an untitled entry

- **WHEN** a full entry has no title
- **THEN** its body excerpt identifies it without styling it as a quick note

### Requirement: Calendar navigation reaches days beyond the loaded list

The calendar SHALL let the reader move by week or pick a date directly. It SHALL mark days with matching items and let the reader view a chosen day while retaining the previous search and filters.

#### Scenario: Finding an older day

- **WHEN** the reader selects a marked day outside the loaded batch
- **THEN** the timeline shows that day's matching items and makes the chosen date visible
- **AND** leaving the day view restores the previous results and position

#### Scenario: A day with no matches

- **WHEN** the reader chooses an unmarked date
- **THEN** the app names the date, explains there are no matches and offers to return to the previous results

### Requirement: Search and filters work together

The app SHALL combine highlighted text search with All, Entries or Quick notes, one folder, any selected mood, all selected tags and an inclusive date range. It SHALL show the matching count and removable active filters.

#### Scenario: Searching both kinds

- **WHEN** a word matches a full entry and a quick note in the selected folder
- **THEN** both show the highlighted match in context with distinct item styles
- **AND** choosing Quick notes narrows the count and list to the matching note

#### Scenario: Clearing filters

- **WHEN** the reader chooses Clear filters
- **THEN** the search words remain and the results reflect the cleared filters
- **AND** clearing the search separately removes the words

### Requirement: Phone actions stay within reach

Android SHALL keep settings, lock, filters, search, quick note and new entry accessible from the bottom toolbar. Search SHALL stay above the keyboard and the filter sheet SHALL keep its results action reachable.

#### Scenario: Searching on a small phone

- **WHEN** the keyboard opens in landscape
- **THEN** the query remains editable and matching items can still be reached
- **AND** the filter sheet can scroll to every choice and show the current matching count

### Requirement: The Mac layout adapts without losing context

The Mac SHALL show sidebar, timeline and selected entry together when space permits, hide the sidebar first as space shrinks, then show one main view at a time. Filters, lock, sync when enabled and settings SHALL remain reachable.

#### Scenario: Resizing during an edit

- **WHEN** the writer narrows a wide window and widens it again
- **THEN** the same entry, selection, draft, query, filters and timeline position survive
- **AND** no duplicate editor opens

#### Scenario: Moving through search results by keyboard

- **WHEN** the reader searches with Command-F, navigates with arrows, opens a result with Enter and goes back
- **THEN** focus returns to that item in the filtered timeline
- **AND** a hidden sidebar or notice cannot receive focus
