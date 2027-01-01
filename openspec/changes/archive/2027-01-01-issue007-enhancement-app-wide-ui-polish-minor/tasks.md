# Tasks

## 1. Design foundation

- [x] 1.1 Record the current Android and macOS behavior with fictional entries, notes and long labels. Run the README checks and record any baseline failures before editing.
- [x] 1.2 Define shared light and dark colors, typography, spacing, targets and focus states in the app theme and Quill bridge. Add widget tests for both themes, selected controls, code and editor menus.
- [x] 1.3 Introduce device-local appearance storage and load it before unlock. Test fresh startup, restart, invalid fields, failed writes and the absence of journal content or synced changes.
- [x] 1.4 Build Appearance with System, Light, Dark, reading size, font choice and fictional preview. Verify live changes, OS scaling and unchanged rich text in widget tests.
- [x] 1.5 Share accessible form, sheet, dialog, section, notice and progress styles. Test semantic labels, contrast, hover, keyboard focus, reduced motion and disabled haptics.
- [x] 1.6 Document the appearance defaults and local scope in the README. Verify the documented choices against both platforms.

## 2. Journal browsing

- [x] 2.1 Group the existing incrementally loaded list by date within pinned months. Extend browse tests with a day spanning two batches, equal times, missing times, untitled entries and accurate month totals.
- [x] 2.2 Give notes a distinct amber card, icon and accessible description alongside open entry rows. Test two notes on one day, both themes, long text and the Quick notes filter.
- [x] 2.3 Add a date-bounded matching-day query reusing the list predicates and regenerate affected Drift output. Compare results with filtered timeline fixtures beyond the first 100 items and verify no schema change.
- [x] 2.4 Add a week strip, direct date picker and return to the previous results. Test empty dates, month boundaries, rapid query changes, retained filters and restoration of scroll position.
- [x] 2.5 Refine Android bottom actions, search highlights, removable filters and the filter sheet. Test combined criteria, result counts, Clear filters versus Show everything, landscape keyboard insets and touch targets.
- [x] 2.6 Separate the selected item and editor lifetime from pane layout. Exercise wide, medium and narrow Mac layouts in layout tests with an existing editor, an open drawer, a filtered list and pending text.
- [x] 2.7 Restore focus by item ID after navigation and exclude hidden panes. Verify Command-F, arrows, Enter, Tab, Escape, Command-[ and focus fallback after a result disappears.
- [x] 2.8 Distinguish first use, initial sync, no results and read failure. Test the correct message and action for each and document calendar navigation and filter clearing.

## 3. Writing experience

- [x] 3.1 Share save, lifecycle and draft handling across full entries and notes while keeping one writer per ID. Test overlapping saves, two-second autosave, blank entries, remote changes and failed switching in the entry and drafts suites.
- [x] 3.2 Focus the body of new entries, keep existing entries in reading mode on open and collapse details into a summary. Test optional titles, date and time edits, mood, folder, tag suggestions and selection restoration.
- [x] 3.3 Adapt formatting controls and focus mode to both platforms. Verify the keyboard never hides editing actions, rich paste rules survive and leaving focus mode restores the caret and panes.
- [x] 3.4 Add local word count and reading time. Test empty, styled, multiline and non-ASCII bodies and verify formatting-only changes leave the counts unchanged.
- [x] 3.5 Add the Android note sheet and Mac popover with a focused private text field, optional Details and Done. Test wrapping, keyboard insets, Command-Shift-N, Command-Enter and narrow-window placement.
- [x] 3.6 Route dismissal through the save check. Test back, swipe, outside click, Escape, failed writes, empty notes and returning to an interrupted entry with its text and selection intact.
- [x] 3.7 Convert notes in place and open legacy notes with bodies in the full editor. Assert one ID, preserved creation time, user date, optional time, rich body, title, mood, folder and tags across reload and filter changes.
- [x] 3.8 Exercise simultaneous entry and note drafts across lock, quit and update installation. Extend lock-cover, draft and update tests to verify immediate concealment, recovery, explicit discard and blocked installation on failure.
- [x] 3.9 Add a Mac shortcut reference and update usage documentation for capture, conversion and focus mode. Check labels against actual bindings and test menu and input-method precedence.
- [x] 3.10 Move the summary and Details from between the title and the body to the bottom of the page, and add a character count. Test long entries, typing on a phone, the tag field above the keyboard, large text and a phone on its side.

## 4. Supporting screens

- [x] 4.1 Apply the three-step setup layout and existing app mark. Test password validation, the 24-word display, loss warning, three-word check, timeout and joining an existing journal.
- [x] 4.2 Refresh unlock, biometric enrollment, password and code replacement, joining, missing and damaged journal screens. Verify recovery switching, manual lock, safe retry, failed-install guidance and upgrade errors in screen tests.
- [x] 4.3 Group Settings into Security, Journal, Preferences and About. Test all automatic lock choices, biometric availability, Appearance, Mac shortcuts, installed version and platform-specific update actions.
- [x] 4.4 Apply shared folder and tag management with counts, color selection and safe confirmations. Test creation, rename collisions, cancellation, deletion with entries and removal of stale filters.
- [x] 4.5 Refresh both import paths and preview. Verify uncertain row choices, skipped-row reasons, progress, failure and final counts with import fixtures.
- [x] 4.6 Apply shared status and progress views to sync, device lists, update installation and Mac sending. Exercise disabled, interrupted, cancel, retry, successful and release-only states in sync and update tests.
- [x] 4.7 Prioritize draft failures, sync issues and routine notices. Test simultaneous notices, memory-only warnings, retry, release news, seven-day deferral and links from update-required messages.
- [x] 4.8 Update README navigation, recovery and maintenance guidance for changed labels. Walk through the documented paths from a fresh setup and an existing test journal.

## 5. Final polish and verification

- [x] 5.1 Review the complete unlock, browse, search, write, capture, settings and lock journey with fictional content on Android and Mac in both themes. Record visual differences from the design and verify fixes on the affected surfaces.
- [x] 5.2 Check one-handed phone use, landscape with keyboard, 320 by 568 phone and 360 by 400 Mac at double text size, plus live resizing across pane boundaries. Record that all actions remain reachable without clipped content or lost drafts.
- [x] 5.3 Walk the same journey with TalkBack, keyboard only, reduced motion and haptics disabled. Confirm focus order, contrast, spoken dates, error announcements and immediate lock concealment across overlays. VoiceOver was planned too but not tried, which the owner accepted on 2027-01-01.
- [x] 5.4 Exercise an existing encrypted test journal offline and after sync, including a formatted legacy note and an interrupted draft. Verify unchanged content, local-only preferences and matching results against the 5,000-entry search baseline.
- [x] 5.5 Run the README checks including formatting, analysis, the full Flutter test suite and Android and macOS debug builds. Verify debug identities if native projects changed and record results before completion.
