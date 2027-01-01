# Proposal

## Why

[Issue #7](https://github.com/cnhy-nero-diskard/PrivatiumReworked/issues/7) asks for UI polish before the project pauses. Today a passing thought opens much the same editor as a long entry, and the controls for organizing a page push the writing down, especially on a phone.

## What Changes

- Give Privatium a shared ivory and midnight teal design on Android and macOS, with adjustable reading size, journal typeface and theme.
- Group the timeline by day. Keep quick notes interleaved with full entries as recognizable amber notes, including in search results. Add calendar navigation and a quick-notes-only view.
- Keep actions within thumb reach on Android. Let a wide Mac window show filters, timeline and editor together and adapt as it narrows.
- Put writing first with compact details below the text, focus mode, word and character counts, reading time and discoverable shortcuts. Capture a quick note in a sheet or popover without losing the current entry.
- Carry the same design through setup, unlock, recovery, settings, folders, tags, imports, sync and updates. Prioritize saving problems, preserve privacy during transitions and support reduced motion.

## Capabilities

### New Capabilities

- `journal-appearance` covers theme, typography, reading preferences and preview.
- `journal-browsing` covers timeline, calendar, search, filters and adaptive navigation.
- `journal-writing` covers editing, focus, reading statistics and draft continuity.
- `quick-notes` covers lightweight capture, distinctive presentation and conversion.
- `journal-management` covers access screens, settings, organization and maintenance flows.
- `interaction-feedback` covers accessible controls, transitions, notices and recovery actions.

### Modified Capabilities

## Impact

One change with five implementation phases, targeting a compatible minor release. No prerequisite changes. The work spans the Flutter app shell, screens, shared widgets, local preference storage, calendar queries, editor lifecycle and tests. The existing release, upgrade and update requirements continue unchanged, including version visibility and update deferral.

Preserve existing entries, note kinds, rich text, encrypted drafts, lock behavior and sync compatibility. No new service, runtime font download, package, account permission, data format change or release operation is planned.
