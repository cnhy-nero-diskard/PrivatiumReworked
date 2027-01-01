# journal-appearance Specification

## Purpose

Lets each device present the journal in a comfortable theme and type size without changing any entry.

## Requirements

### Requirement: The journal has a consistent theme

Privatium SHALL offer System, Light and Dark on Android and macOS. System SHALL follow the device. Light uses ivory surfaces and deep teal text, Dark uses midnight teal surfaces and light text. Both use sage or mint for selection and amber for quick notes.

#### Scenario: A device changes to dark mode

- **WHEN** the device changes to dark mode with System selected
- **THEN** the open page, editor menus, sheets and dialogs follow the dark theme without losing focus or text

#### Scenario: An explicit choice

- **WHEN** Light is selected and the device changes to dark mode
- **THEN** the journal stays light

### Requirement: Reading preferences are visible before leaving Appearance

Appearance SHALL let the reader choose serif or sans serif and adjust reading size with a live sample. The choice SHALL apply to journal prose without replacing rich formatting, changing stored content or overriding system accessibility scaling.

#### Scenario: Trying a larger sans serif size

- **WHEN** the reader changes font and size
- **THEN** a fictional sample changes immediately without displaying personal writing
- **AND** existing entries use the new reading style while headings, emphasis and code remain distinct
- **AND** controls and quick notes retain their sans serif style

### Requirement: Preferences stay on this device

The app SHALL remember successful appearance choices locally across restarts, independently of sync. Missing or invalid choices SHALL fall back to System, serif and standard reading size for the affected settings.

#### Scenario: Opening the app offline

- **WHEN** the app restarts offline after Dark was chosen
- **THEN** the unlock screen and journal use Dark without fetching assets or opening another device's settings

#### Scenario: A preference cannot be saved

- **WHEN** storage refuses an appearance change
- **THEN** the previous saved choice remains in effect and the page explains that the choice was not saved
