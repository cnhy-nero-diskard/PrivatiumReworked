# interaction-feedback Specification

## Purpose

Keeps controls, progress and recovery actions understandable with touch, a keyboard or assistive technology.

## Requirements

### Requirement: Urgent notices come first

The app SHALL put unsaved or lost work ahead of sync issues, release news, update offers and optional setup prompts. Routine notices SHALL leave writing uninterrupted.

#### Scenario: A recovered draft cannot be saved

- **WHEN** recovery fails while an update is available
- **THEN** the home page presents the failure first with a retry action and explains if the work exists only in memory
- **AND** the update remains available under the existing deferral rules

### Requirement: Empty and failed views offer relevant actions

Each view SHALL distinguish a first use, no matches, work in progress and an actual failure where applicable. Recoverable failures SHALL explain how to proceed without including raw private input.

#### Scenario: First sync

- **WHEN** the initial sync is still fetching the journal
- **THEN** the timeline indicates progress instead of declaring the journal empty

#### Scenario: No search results

- **WHEN** a search has no matches
- **THEN** the reader can clear the constraints and show everything without creating an entry

#### Scenario: Reading the list fails

- **WHEN** a read fails
- **THEN** the page offers retry and announces the error without echoing private text

### Requirement: Controls remain accessible

Interactive surfaces SHALL have accessible names, readable contrast, visible focus and selection cues beyond color. Android targets SHALL meet the 48 logical pixel touch guideline. Enlarged text SHALL leave every action reachable.

#### Scenario: Large text in a small window

- **WHEN** a reader uses double text size on a 320 by 568 phone or a 360 by 400 Mac window
- **THEN** content can wrap or scroll without obscuring required actions
- **AND** icon buttons, selected mood and folder colors have meaningful spoken labels

### Requirement: Keyboard interactions are discoverable

Mac users SHALL have a shortcut reference and visible hover and keyboard focus feedback. Escape SHALL dismiss the innermost active control first, respecting text composition and unsaved changes.

#### Scenario: Checking shortcuts

- **WHEN** the reader opens the shortcut reference
- **THEN** it describes search, entry creation, quick capture and completion, navigation, settings and lock with the same bindings as the controls

#### Scenario: A menu is open inside the editor

- **WHEN** the writer presses Escape with the folder menu open
- **THEN** the menu closes and the editor stays open with focus restored to its control

### Requirement: Motion and touch feedback respect device preferences

The app SHALL use brief transitions and optional Android haptic feedback for deliberate selections. It SHALL respect reduced motion and disabled haptics and communicate the outcome visually regardless of either setting.

#### Scenario: Reduced feedback

- **WHEN** a reader selects a mood with reduced motion and touch feedback disabled
- **THEN** the selection is visible without vibration or decorative animation
- **AND** locking never waits for a transition to finish
