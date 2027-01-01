# Design

## Context

See [the proposal](proposal.md) for the motivation. The current Flutter shell keys its navigation tree by vault status. Home owns a live EntryBrowser. Opening either kind of item pushes EntryScreen, which owns the controllers, save timer, version tracking and draft registration. The change lets a list, an entry and a new quick note coexist. Their lifetimes become the main design constraint.

## Goals / Non-Goals

- Preserve one source of truth for each open item across layout changes, interrupted saves and remote changes. Keep the two device layouts recognizable as one journal.
- Preserve rich text, keyboard privacy, immediate lock cover, recovery, existing ordering, update contracts and the on-disk and synced journal formats.
- A Quick notes view is a filtered timeline. A free-position board, automatic assembly of notes into entries, new synchronization semantics and a replacement brand icon are outside this change.

## Decisions

### 1. Share visual roles across both platforms

Extend the existing Material theme in `lib/app.dart` with semantic colors, text styles, spacing and control states. Screen-specific hard-coded palettes would drift between the app and Quill. Keep the compatibility bridge above routes and popovers. Use local platform faces with fallback glyphs and the existing app mark. Treat the approved mockups as layout guidance, with actual labels and actions taking priority.

| Element | Light | Dark |
| --- | --- | --- |
| Reading surface and ink | Ivory #FCF8F0, pine #123238 | Midnight #081E20, warm white |
| Actions and selection | Deep teal action, pale sage selection | Mint action, raised teal selection |
| Quick note | Pale parchment with ochre rule | Olive-teal wash with amber rule |
| Search hit | Dark ink on mint | Dark ink on mint |

Use the icon's amber #F0A63C as an accent. Pair it with a folded-note icon and a label for assistive technology. Keep full entries open on the page. Use a serif for display headings and default prose, sans serif for controls, excerpts and notes, and monospace for code. Start from 4/8/16/24 logical pixel spacing, 48-pixel Android targets and existing 400/560/720 maximum content widths for forms, management and reading. Allow type to grow and actions to wrap. Use the same structure in both themes.

### 2. Load appearance before unlock

Store only validated theme, reading size and font choices in a device-local settings file in the app support directory outside the vault. The encrypted journal's metadata is unavailable at the lock screen. Read once at startup, use safe defaults per invalid field and serialize changes through a temporary file and atomic replacement. Preview changes on a fixed fictional sample. Revert and announce a failed write. Exclude identities, journal data and navigation history from the file. Never sync these values. Apply reading size in addition to OS scaling, leaving stored Quill attributes alone.

### 3. Keep the timeline stable and the calendar bounded

Keep EntryBrowser's incremental reads, pinned month totals and stable row IDs. Within each month compare adjacent journal dates to decide when to draw a day label. Keep an empty gutter for subsequent rows, with a full spoken date on each. Use the existing date, optional time, creation time and ID sort. Show full notes on open and a wrapping preview in the list. Preserve highlighted snippets even when a hit lies beyond the first lines.

Use a calendar button on the month heading to reveal a week strip with matching-day marks and a date picker for direct jumps. Query only dates with matches in the visible interval using the list's predicates. Scanning loaded rows would omit older days. Keep a temporary day selection separate from the retained query, date range, filters and scroll anchor. Intersect the selection with active constraints and offer a return even for zero matches. Discard stale results when criteria change. Clear filters keeps search words. Show everything clears both and exits the temporary day.

### 4. Adapt the layout around stable sessions

Keep a single home owner for the browser, scroll anchor, filter state, focused item and selected editor. Reuse the same editor state across breakpoints. Recreating routes on resize risks double registration and a stale save. Start with these available-width targets, collapsing sooner when enlarged text needs room.

| Surface | Browsing and editing |
| --- | --- |
| Android | Bottom actions, search above keyboard, filter sheet and full-page editor |
| Mac under 720 | One main view with drawer and back navigation |
| Mac 720 to 1099 | Sidebar and timeline while browsing, timeline and editor with sidebar in drawer while editing |
| Mac 1100 and wider | Sidebar and timeline, plus editor when an item is open |
| Focus mode | Centered writing column, minimal exit, lock and save feedback |

Allow the Mac sidebar to collapse. Keep Sync, Lock and Settings reachable from the drawer. A selected item remains open when an edit moves it out of the current results. Return focus by ID or to the nearest surviving row. Hide inactive panes from navigation and semantics. Route Escape to the innermost menu or sheet first, preserving IME composition and existing page shortcuts.

### 5. Share the save lifecycle across two writing experiences

Retain one editor session per open ID with one save timer, version watcher, draft registration and quit guard. Preserve the existing two-second save bound, inactive flush, conflict handling and encrypted fallback. Before replacing a session, await its save or resolve the existing leave decision. Prevent double activation during a pending transition. A pending write cannot mark later edits saved.

A new full entry focuses its body. Keep the title editable right above the writing, with nothing in between. Summarize selected metadata in a bar at the bottom of the page, above the counts, and expand the existing controls there, up to half of the page. While someone types on a phone they get a third, the summary is one line, and the bar makes way where the keyboard leaves too little room. Keep the toolbar at the top on Mac and above the phone keyboard. Focus mode hides surrounding panes without disposing them. Calculate body statistics from visible plain text after edits settle, with a local word-boundary count, a count of characters as a reader sees them, including spaces, and an estimate of 200 words per minute rounded up for nonempty prose. Label it as an estimate.

A new note has its own ID and private, wrapping, single-paragraph field backed by the existing title. Keep the phone sheet and anchored Mac popover inside the covered app tree. Constrain or center the popover in a narrow window. Route Done, Command-Enter, back, outside click and swipe through the same save check. Restore the interrupted selection on success. On failure retain the composer for retry or explicit discard. Empty new notes leave no row. Use the full editor for legacy notes with bodies.

Turn into entry changes kind in place. Keep the note's text as title and retain the original date, time, ID, body and classification. When another entry is underneath, first resolve its pending changes, then promote the note session without making a second writer. If the transition fails keep the note accessible. Never send note text through an external clipboard or another window.

### 6. Apply shared forms and feedback to management pages

Keep NarrowPage for access and recovery. Show three steps for new setup, including the full ordered code and loss warning between password and verification. Preserve the separate join flow, manual-lock biometric suppression, failed-install guidance and missing or damaged journal paths. Use grouped settings and shared labeled rows, progress, errors and destructive confirmations. Folder and tag management reuse a common form with an Android sheet or Mac dialog. Keep the count, consequences and cancellation visible.

Order notices by risk to writing, then sync problems, then routine information. Avoid a modal queue. Retain the existing update card content, Later behavior, first-open news, release gating, platform-specific actions and routes from sync errors. Keep private text out of logs and error details. Use short transitions and platform selection feedback only when enabled. The lock cover always wins synchronously, including over accessibility focus and overlays.

## Risks / Trade-offs

- **Concurrent drafts** → Exercise auto-lock, manual lock, quit and install with both writers active, failed storage and remote changes. Never bypass the install save gate.
- **Repeated calendar reads** → Share predicates, bound each request, cancel obsolete work and measure against the existing 5,000-entry search case.
- **Font and window variation** → Check both themes with real device fonts, long names, twice-normal text, keyboard insets and the Mac minimum size. Verify contrast and semantics alongside visual review.
- **Preferences outside the vault** → Restrict the file to three non-content choices. Reopening a locked journal must never restore a private view.

## Migration Plan

Deliver the five phases in tasks.md as one change. Reuse existing entry kinds, dates and rich bodies. Calendar reads add no tables. Existing installations start with system theme and default reading settings. Verify with a pre-change journal containing both note kinds and formatted content before release. To roll back the UI, revert the affected UI and query changes in a compatible newer build. Older UI can ignore the appearance file. No journal conversion or reverse migration is required.
