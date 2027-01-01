# What shows that the specs are met

Every journal in here is made up. Pictures of the screens were looked at and not kept.

## Before the first change

Recorded on 2026-12-30 at commit `c41b60d`, for task 1.1.

### The checks from the README

| Check | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed .` | passed |
| `flutter analyze` | no issues |
| `flutter test` | 1,314 passed, 1 skipped |
| `flutter build apk --debug`, for arm64 | built, with the `.debug` id |
| `flutter build macos --debug` | built, in a copy with an id of its own |

So nothing was failing before this change.

### How the app looked and behaved

The journal for this had an entry with every kind of formatting, an untitled entry, two quick notes on the same day as an entry, and a folder, a tag and a title with long names. Its pages were drawn at the size of a phone (400 by 860) and of a Mac window (1000 by 760), each in light and dark. The debug build was also started in an emulator with Android 17.

| Surface | Android | macOS |
| --- | --- | --- |
| Colors | Pale green page and teal actions, made from one seed color. Nearly black page in dark | The same |
| Theme | Follows the device, with no choice in the app | The same |
| Type | Roboto for everything, also for headings and entries | The system font for everything |
| Reading size | 16 for the text of an entry, times the text size of the device | The same |
| Timeline | Grouped by month. Each item repeats its day and weekday, also three on one day | The same, next to a sidebar with the filters |
| Quick note in the list | A bold title like that of an entry. Only a small icon below it says that it is a note | The same |
| Quick note while writing | A whole page with a date, a time, a folder, moods and tags, and one line for the thought | The same |
| Entry | Date, time, folder, moods and tags take about a quarter of the page before the text begins | The same, with the formatting at the top |
| Long names | A folder is cut off at the edge of its chip, without dots. A title in the list ends with dots after two lines | The same in the sidebar. The page of the entry has room for the folder |
| Settings | One list without groups | The same |
| Keyboard focus | Only a slightly different shade, and hard to see on buttons that are filled | The same |
| Reduced motion | Pages and dialogs open at once, but what shows that the app is working goes on turning | Not known to the app, as Flutter doesn't pass the setting on |
| Touch feedback | None for a choice | Doesn't apply |

## Phase 1: the design foundation

Recorded on 2026-12-30, for tasks 1.2 to 1.6. Tests are named by the first word or two of their file:

| Short | File |
| --- | --- |
| app | `test/app_test.dart` |
| appearance page | `test/screens/appearance_test.dart` |
| folders page | `test/screens/folders_and_tags_test.dart` |
| private_binding | `test/private_binding_test.dart` |
| settings | `test/appearance/appearance_settings_test.dart` |
| shared parts, theme, rich text, marked text | `test/widgets/` |

### The specs that this phase meets

| Scenario | Shown by |
| --- | --- |
| A device changes to dark mode | app: "goes with the device while someone writes" and "of what is open above a page goes with it"; rich text: "the menu of the editor goes with it", in both themes and on both platforms |
| An explicit choice | app: "that someone has chosen stays"; appearance page: "a theme shows at once, and stays" |
| Trying a larger sans serif size | appearance page: "the sample goes with the font and the size", "nothing of the journal is on the page", "entries look like the sample, and stay as they are", "quick notes stay as they are, also with a text" and "it comes on top of the text size of the device" |
| Opening the app offline | settings: "a choice is there again after a restart"; app: "is there before the journal is unlocked". Also tried on both platforms, see below |
| A preference cannot be saved | settings: "if it cannot be written, the last one is back"; appearance page: "says so if a choice cannot be kept" |
| Missing or invalid choices | settings: "before anything is chosen, it is as the device has it" and "what is missing or wrong is as if it was never chosen" |
| Local, and not synced | app: "is no business of the journal or of sync"; settings: "the file has the three choices, and nothing else" |
| Reduced feedback | shared parts: "shows just as well without that, and at once", "nothing turns or goes back and forth" and "a Mac says so, now and later"; private_binding: "a Mac can ask for less motion"; app: "has less motion on every page if a Mac asks" |

### What the later phases build on

These requirements are about pages that phases 2 to 5 still change, so they aren't met yet. The shared parts for them are tested:

| Part | Shown by |
| --- | --- |
| Readable contrast | theme: "all words can be read" and "edges and icons can be seen"; folders page: "every color can be told apart, on light and on dark"; marked text: "marks it", in both themes; shared parts: "all can be read and pressed" |
| Focus and hover | theme: "a ring shows what has the focus", "the segment with the focus is underlined" and "nothing is ringed on a screen to tap on"; shared parts: "a pointer and the focus show" |
| Spoken labels | shared parts: "screen readers find the headings and the news"; appearance page: "a keyboard and a screen reader get everywhere" |
| Large text in a small window | appearance page: "large text fits on a small screen", at 320 by 568 on Android and at 360 by 400 on macOS; shared parts: "has its answers in reach in large text" and "a sheet in large text has room for all of it" |
| Touch feedback | shared parts: "can be felt on a phone" and "cannot be felt on a Mac" |

### The README, tried on both platforms

Both were debug builds with a made-up journal, and without a network connection for the restart in the emulator.

| What the README says | Android 17, in an emulator | macOS, in a copy with an id of its own |
| --- | --- | --- |
| At first, it is System, serif and the standard size | Yes, also after an update from the version before this change, which wrote no file | Yes |
| A theme stays, whatever the device does | Dark on a light device, also on the unlock page after a restart. The icons of the system bars go with it | Light on a dark device, also on the unlock page after a restart |
| The fonts are those of the system | Noto Serif, and a monospaced font for code | Charter, and a monospaced font for code |
| `appearance.json` is next to the folder with the journal and has only the three choices | Yes | Yes |

The app keeps its pages out of screenshots. So on Android the unlock page after the restart was only seen through the icons of the system bars, and the pictures of the Appearance page were drawn by the app itself.

### The checks from the README

| Check | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed .` | passed |
| `flutter analyze` | no issues |
| `flutter test` | 1,377 passed, and 1 skipped as before |
| `flutter build apk --debug`, for arm64 | built, with the `.debug` id |
| `flutter build macos --debug` | built, in a copy with an id of its own |
| `openspec validate --strict` | valid |

### Not tried

- A real phone, and with that what the touch feedback feels like.
- "Reduce motion" turned on in the settings of a Mac. The app asks macOS and gets an answer, and the tests stand in for the setting being on.
- TalkBack and VoiceOver. The tests check what the app tells them.

## Phase 2: journal browsing

Recorded on 2026-12-30, for tasks 2.1 to 2.8. The names of the files are as short as before, with these in addition:

| Short | File |
| --- | --- |
| browse | `test/screens/browse_test.dart` |
| calendar | `test/screens/calendar_test.dart` |
| empty | `test/screens/empty_test.dart` |
| layout | `test/screens/layout_test.dart` |
| panes | `test/screens/panes_test.dart` |
| browse queries | `test/data/browse_test.dart` |
| calendar data | `test/data/journal_calendar_test.dart` |
| row focus | `test/widgets/row_focus_test.dart` |

### The specs that this phase meets

| Scenario | Shown by |
| --- | --- |
| Loading more in the middle of a day | browse: "has one date for all of a day" and "goes on with a day that was only read halfway" |
| Browsing an untitled entry | browse: "has an entry without a title by its text" |
| A day contains two notes and a full entry | browse: the group "a quick note in the list", in both themes, and "show only entries, or only quick notes" |
| Finding an older day | calendar: "a date that was never scrolled to is found, and the list is as it was after that", with 450 entries; calendar data: "looks at one day, and leaves the list as it is"; browse queries: "are found by the very same rules as the list" and "are as many as asked for, however far down the list" |
| A day with no matches | calendar: "a day with nothing on it says so, and leads back" and "the search and the filters still count, and stay" |
| Searching both kinds | browse: "narrows to the quick notes that it found" and "goes together with the filters" |
| Clearing filters | browse: "stays when the filters are cleared, unlike with everything" |
| Searching on a small phone | layout: "there is something to see when it lies on its side", "every filter can be reached when it lies on its side" and "everything to press is where a thumb gets to" |
| Resizing during an edit | panes: "nothing changes while the window does", "the filters can be open meanwhile" and "large text needs more room" |
| Moving through search results by keyboard | panes: "go from the search to an entry and back to its row", in all three layouts, "never get to what is hidden", "go to the nearest row when one is gone" and "go from row to row, and each can be seen" |
| First sync | empty: "one that is on its way is not called empty" and "nor is one that did not get here" |
| No search results | empty: "a search without a result leads back to everything" |
| Reading the list fails | empty: "what cannot be read is no empty journal, and quotes nothing"; browse: "tries again when asked, if it could not be read" and "does not say there are none when entries cannot be read"; calendar: "a failed read on a chosen day is not called empty" |

What changes quickly is covered by calendar data: "ends up with the last of what is asked in a hurry", and by panes: "only the last of what is asked in a hurry is opened". An entry that can't be saved is covered by panes: "what cannot be saved stays, unless someone gives up on it".

### The database

Looking for the days with something on them adds a query and nothing else. A dump of the schema is the same as `drift_schemas/journal/drift_schema_v4.json`, so its version stays 4 and nothing has to be migrated. With 5,000 entries, that query is held to the same time as the search, in browse queries.

### The checks from the README

| Check | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed .` | passed |
| `flutter analyze` | no issues |
| `flutter test` | 1,463 passed, and 1 skipped as before |
| `flutter build apk --debug`, for arm64 | built, with the `.debug` id |
| `flutter build macos --debug` | built, in a copy with an id of its own |
| `openspec validate --strict` | valid |

### In the running app

Debug builds with a made-up journal of about 300 entries, in an emulator with Android 17 and on macOS, in a copy with an id of its own:

- **Android:** the calendar and a day from 601 days ago, Back out of the day, the calendar and the search, "Clear filters" with a search, a new quick note, light and dark, sideways, double text size, and locking.
- **macOS:** the three layouts with one entry open and typed in all along, the keys from the search to an entry and back to its row, "Clear filters" with a search, the calendar and the same place in the list after it, light and dark, and locking while something is typed.

This found a bug from phase 1. While light turns into dark, the ink and the paper are nearly the same for a moment. Looking for a shade in which a folder can be seen on that never came to an end, and the app hung. Now it ends with the ink itself. Shown by `test/screens/folders_and_tags_test.dart`: "a folder is still there after light turned into dark".

### Not tried

- A real phone. Task 5.1 goes through the pages on both platforms again.
- TalkBack and VoiceOver. The tests check what the app tells them.


## Phase 3: writing experience

Recorded on 2026-12-30, for tasks 3.1 to 3.9, and on 2026-12-31 for task 3.10. The names of the files are as short as before, with these in addition:

| Short | File |
| --- | --- |
| entry | `test/screens/entry_test.dart` |
| writing | `test/screens/writing_test.dart` |
| notes | `test/screens/notes_test.dart` |
| drafts | `test/screens/drafts_test.dart` |
| update | `test/screens/update_test.dart` |
| shortcuts | `test/screens/shortcuts_test.dart` |
| reading time | `test/data/reading_time_test.dart` |
| word count | `test/widgets/word_count_test.dart` |

### The specs that this phase meets

| Scenario | Shown by |
| --- | --- |
| Starting a new entry | writing: "a new entry starts in its text, without anything to fill in" |
| Reading an existing entry | writing: "opens to read it, with its details in short" and "keeps the text, the cursor and every change while the details open and close", which removes the time |
| Details of a long entry | writing: "is below its words, however long they are", which also shows that nothing is between the title and the text |
| Returning to the timeline layout | writing: "leaves only the writing, and then all is as it was", "ends with the keys for something else" and "is the first to go back from on a phone" |
| Formatting a paragraph | word count: "leaves out how it looks" |
| An empty body | reading time: "nothing takes no time" and "counts characters as someone sees them"; word count: "follows what is typed" |
| Typing during a save | writing: "only once the last change is too"; entry: "when a change is taken back while it is saved" |
| Switching entries after a failed write | panes: "what cannot be saved stays, unless someone gives up on it"; notes: "one that cannot be saved keeps an entry from opening" and "nor does an entry that cannot be saved go after the note"; writing: "and can try again" |
| A quick note is open above an entry | drafts: "both are hidden at once and come back" and "one comes back even if the other still cannot" |
| Manual lock during focus mode | layout: "and hide everything at once, while it is saved" and "and ask first if it cannot be saved"; writing: "ends with the keys for something else"; drafts: "the keys to lock hide both, and ask" |
| A thought wraps onto several lines | notes: "is a thought and nothing else, above the keyboard" |
| An existing note has a formatted body | notes: "has a whole page if it says more, and stays as it is" |
| A thought interrupts a longer entry | notes: "it goes on at the same place when the note is there" |
| Dismissing an empty sheet | notes: "leaves nothing if it says nothing", for every way to close it |
| A save fails during dismissal | notes: "stays when it cannot be saved, whatever someone does" and "goes only if someone gives up on it" |
| Converting a note from filtered results | notes: "and stays the same one", with and without a body, and "while it is still being written" |

An entry and a note in front of it are also covered when someone quits, in drafts: "quitting asks once, and saves both if it can", and when an update is installed, in update: "nothing is, until an entry and a note in front of it are saved".

The two seconds of the autosave are in writing: "and saves two seconds after the first change". What another device changes meanwhile stays in entry, in the group "when another device changes it, an open entry".

### The details and the counts below the text

At first, the details were between the title and the text, as in the first version of the design. Task 3.10 moved them to the bottom, together with the counts. Above the keyboard of a phone this is shown by writing: "stays there while someone writes on a phone" and "leaves room to add a tag", on a small phone, with large text and on its side.

### One writer for each entry

An entry and a quick note are saved by the same code, in `lib/screens/entry_session.dart`. When a note becomes an entry, the very same writer moves to its new place on the screen, so there is never a second one. The database is as it was, still at version 4.

### The keys

Shortcuts presses every key that its page names, on the app itself. It also reads the menu of the Mac app: the only keys that are in both are those for the search, undo and redo, which mean the same there. In notes, "a letter that is not finished keeps its keys" covers an input method that needs Escape or Enter for itself, and "Escape ends a letter first, and then the note" covers an accent on a Mac.

### The checks from the README

| Check | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed .` | passed |
| `flutter analyze` | no issues |
| `flutter test` | 1,560 passed, and 1 skipped as before |
| `flutter build apk --debug`, for arm64 | built, with the `.debug` id |
| `flutter build macos --debug` | built, in a copy with an id of its own |
| `openspec validate --strict` | valid |

### In the running app

Debug builds with a made-up journal, in an emulator with Android 17 and on macOS, in a copy with an id of its own:

- **Android:** a new quick note with the keyboard open, a long one, an empty one, and closing it with Back and by swiping. Reading an entry, writing in it with the toolbar above the keyboard, a note in between and back to the same place, focus mode and Back out of it, the details, and turning a note into an entry. Then the dark theme, double text size, sideways, a moment with the screen off, and locking. The app doesn't allow pictures of its screen there, so this was checked by what it tells a screen reader, and nobody looked at it.
- **macOS:** a new entry, a note in front of an entry and each way to close it, an unfinished accent in a note and in an entry, turning a note into an entry, focus mode, the keys for formatting, the details, the page with the keys, windows of 1280, 500 and 400 wide, locking with a note open, and the dark theme.

After task 3.10, both were used again: the details and the counts while reading and writing, above the real keyboard of the emulator, a tag with its suggestions, sideways, and focus mode.

This found five things that the tests had missed. All are fixed:

| What was wrong | Shown by |
| --- | --- |
| On a Mac, Escape during an unfinished accent closed the note | notes: "Escape ends a letter first, and then the note" |
| On a Mac, a click on something in the details took the cursor out of the text | writing: "keeps the text, the cursor and every change while the details open and close" |
| A screen reader on Android took the name of the mood for a part of the field for a tag | writing: "opens to read it, with its details in short" |
| A screen reader on Android took the counts for the name of the whole page | writing: "is below its words, however long they are" |
| A Mac showed the sign for the Return key as a colored picture | only by looking at the page with the keys |

### Not tried

- A real phone. Task 5.1 goes through the pages on both platforms again.
- TalkBack and VoiceOver. The tests check what the app tells them.
- An input method for a language such as Japanese in the running app. The tests stand in for one.

## Phase 4: supporting screens

Recorded on 2026-12-31, for tasks 4.1 to 4.8. The names of the files are as short as before, with these in addition:

| Short | File |
| --- | --- |
| setup | `test/screens/setup_test.dart` |
| unlock | `test/screens/unlock_test.dart` |
| settings | `test/screens/settings_test.dart` |
| folders and tags | `test/screens/folders_and_tags_test.dart` |
| import | `test/screens/import_test.dart` |
| sync | `test/screens/sync_test.dart` |
| small windows | `test/screens/small_windows_test.dart` |

### The specs that this phase meets

| Scenario | Shown by |
| --- | --- |
| Creating a journal | setup: "makes a journal that the password and the code open", "says how far someone is, and what the words are for" and "needs all three words to be right" |
| Setup times out | setup: "starts over with new words after being left alone" |
| Switching to recovery | unlock: "opens with the recovery code, then takes a new password" |
| Locking deliberately | unlock: "leaves someone who pressed Lock alone" |
| Finding the automatic lock duration | settings: "changes the auto-lock time" |
| Personalizing the journal | settings: "are in groups, with what this kind of device has" and "every row leads to its page, and back" |
| Changing a folder on a phone | folders and tags: "folders can be made, changed and deleted", on both platforms |
| Removing a used tag | folders and tags: "tags can be made, renamed and deleted" and "one that is deleted is no longer filtered by" |
| Some records may be duplicates | import: "someone decides about rows that may be there" and "nothing is added that was not asked about" |
| Sync is running | sync: "it looks different while it syncs, and after that" |
| A download is interrupted | update: "what is left of it can go on later, or not" and "without a connection, it can be tried again" |
| A recovered draft cannot be saved | update: "what is not saved comes first, then sync, then the rest", and "nothing is, if changes are only in memory" for the warning to leave the app open; drafts: "what is not saved stays in view, whatever someone looks for" |
| Large text in a small window | small windows, for setup, the locked, missing and damaged journal, folders, sync and sending an update; "large text fits on a small screen" in sync, update and appearance |

### Notices

There can be several at once. They are in this order: what isn't saved or is lost, sync, news about this version, an update, and what someone may want to set up. The first kind also stays during a search and on the page of one day. Closing the notice about lost changes used to hide the one about changes that can still be saved, and another try used to hide what was lost. Both stay now until each is dealt with, which drafts shows in "what is lost and what is not saved are told apart". While a try goes on, the notice says so.

### The checks from the README

| Check | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed .` | passed |
| `flutter analyze` | no issues |
| `flutter test` | 1,580 passed, and 1 skipped as before. With what the review added, 1,586 |
| `flutter build apk --debug`, for arm64 | built, with the `.debug` id |
| `flutter build macos --debug` | built, in a copy with an id of its own |
| `openspec validate --strict` | valid |

The screen tests also passed as on a computer that is 5 and 20 times as slow.

### In the running app

Debug builds with a made-up journal, in an emulator with Android 17 and on macOS, in a copy with an id of its own. Both followed the README:

- **A fresh setup, on both:** a password that is too short, the three steps, back to the words and on again, locking, the recovery code instead of the password, the offer on the home page to choose a new password, the groups of the settings, the pages for sync and import as they are at first, and a folder with a color, with a name that is taken, and deleted again. On Android also the button to save above the real keyboard, Back out of the sheet, and the dark theme with double text size.
- **An existing journal, on macOS:** the notice about lost changes, also during a search, deleting a folder that the list was filtered by, a journal file that is gone and comes back, and a new recovery code in the smallest window. The dark theme there too.

Nothing was found that the tests had missed. The Android app doesn't allow pictures of its screen, so that was checked by what it tells a screen reader, and nobody looked at it. The macOS copy was never the app in front, and macOS doesn't give the keys of its menu to any other. So ⌘, and ⌘A weren't tried there, only in the tests.

### Not tried

- A real phone. Task 5.1 goes through the pages on both platforms again.
- Google Drive, and sending and installing a real update. The tests use an account and an installer of their own.
- Choosing a file to import in the running app. The tests read made-up files.
- TalkBack and VoiceOver. The tests check what the app tells them.

## Phase 5: final polish and verification

Recorded on 2026-12-31, for tasks 5.1 to 5.5. This phase looked at the whole app again, with made-up journals only, in three ways:

- **Pictures:** a script went through 8 parts of the app, from the first password to the settings, in 7 sizes and both themes. In each of these 112 walks it also looked for anything that goes over an edge, errors, buttons without a name or smaller than 48 by 48, and anything out of reach.
- **On Android:** a debug build in an emulator with Android 17, with a journal that version 1.1.1 had written. It synced with a folder in place of Google Drive, and imported made-up files that were chosen in Android's own page for that.
- **On macOS:** a debug build in a copy with an id of its own, with a new journal and 60 entries.

### What differed from the design, and is fixed

| Found | Now | Shown by |
| --- | --- | --- |
| Icons were black or white instead of the colors of the theme, as the bridge for older widgets set its own | They have the theme's colors, below the bridge | app: "has no black or white icons" in both themes |
| Long names of folders and tags were cut off in chips, most of all with large text | They take up to three lines | chips: "is never cut off" and "a name without an end stops after three lines" |
| The bar at the top turned green when a page was scrolled | It keeps the color of the page | journal theme: "the bar at the top has a color of the page" |
| The heading of a chosen day could be out of view, or in the middle of the line | It scrolls into view and starts where the entries do | calendar: "the way back from a day is in view on a phone" |
| The message of an empty list was cut off on a phone on its side | It takes the room that it needs | empty: "all of that fits on a phone on its side" |
| A box in a checklist had no name for a screen reader, and was hard to hit | It says its line and whether it is ticked, and all of the space next to the words counts | rich text: "a box says what it is for, and whether it is ticked" |
| With large text on a small phone, the names of pages and fields lost their end, such as "Change passwo…" | They get a little smaller where they don't fit | small windows: "no page or field loses the end of its name" |
| Fields without a border were less than 48 high | They have room above and below | writing: "every place to write is large enough for a finger" |
| Tab went from "Entries" to "Lock" and "Settings", and only then to the other filters | It goes through the sidebar from top to bottom, then the list, then the entry | panes: "go through the sidebar with Tab, and then the list" |
| Tab went to the headings of months that were out of view, one after the other | It stops at what is in view, and at one row | row focus: "Tab only stops at what is in view, from top to bottom" |
| Nobody could leave the text of an entry with the keyboard, as Tab writes there, and Shift with Tab did too | Control with Tab goes on to the details, and Shift with Tab back to the title. The page about shortcuts has the first | shortcuts: "every key on it does what it says", rich text: "goes out of a list with Shift and Tab, without writing any" |
| An import of a single day was "From Jun 8, 2025 to Jun 8, 2025" | "On Jun 8, 2025" | import: "a row repeated in the file is not in the journal already" |

Each of these tests fails without its fix. The names that were cut off turned up when someone looked at the pictures, as the script only noticed what goes over an edge. One thing stays as it is: the box of a checklist is 32 by 24, because the lines are 24 apart. On a phone, the space next to it counts too.

### Sizes and hands

| Tried | Result |
| --- | --- |
| One hand on a phone of 411 by 914 | All six buttons of the home page are in its lowest fifth. The search, the tools for the text and "Done" are right above the keyboard |
| The same phone on its side, with the keyboard | The tools are above the keyboard, writing goes on where it was, and nothing is lost on the way back |
| A phone of 320 by 568 with double text size, in the dark, in the emulator | Everything in the home page, an entry, its details, the date picker, questions, folders, sync and the import can be reached, and nothing is outside of the screen |
| A window of 360 by 400 with double text size | The same, in the pictures and in small windows. macOS has no text size for apps, so the running copy was tried with normal text |
| A window that goes from 1280 to 360 wide and back in 26 steps, over every point where a pane comes or goes, with a letter typed at each | The same page stays open with the cursor in it, and all 26 letters are there |

### Without looking, without a mouse, without motion

| Tried | Result |
| --- | --- |
| TalkBack 17 in the emulator, by swiping and double-tapping | Every stop has a name, and says whether it is chosen, open or off. The order is that of the page. Days are read with their weekday, month and year. After Back, it is at the entry that was open. A wrong password and a folder name that is taken are said at once. After locking, it is in the field for the password |
| Only the keyboard, on macOS | From the locked page to a saved entry with its details. What has the focus can be seen in both themes, and is never out of view |
| No motion and no touch feedback, in the emulator | Everything works the same |
| Locking behind a draft, a question, the date picker, the menu of folders, the settings, the shortcuts and a quick note on macOS, and behind a question and a quick note after a minute in the background on Android | Only the locked page is there, on Android also for a screen reader. What was typed is kept |

### A journal from before the change

Version 1.1.1 wrote an encrypted journal with 5,000 generated entries, a formatted quick note, a folder, a tag and an entry that was interrupted while someone was writing. The new code then opened it in tests for both platforms, before and after a sync with an account of their own, and in the emulator:

- **Content:** all 12,561 rows of the database are the same as before, and so is its schema. The interrupted entry comes back with its last words. The formatted note opens as a page to read, and reading it changes nothing.
- **Search:** 21 searches and filters give the same 35,253 results in the same order.
- **Sync:** the entries are the same afterwards. A second device that joins gets those that were written in the app just as they are. The generated ones were put right into the database, so they aren't sent. The account only has the kinds of files that it had from 1.1.1.
- **Theme, font, text size, calendar and sidebar:** none of them changes the journal or gets into the account.

The median time of five kinds of search in it, in milliseconds:

| | 1.1.1 | Now |
| --- | --- | --- |
| All entries | 5.0 | 4.9 |
| "the" | 5.2 | 5.2 |
| "tide" | 0.6 | 0.7 |
| A folder | 1.4 | 1.4 |
| Words, folder, tag, mood and dates | 1.8 | 1.8 |

### The checks from the README

| Check | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed .` | passed |
| `flutter analyze` | no issues |
| `flutter test` | 1,609 passed, and 1 skipped as before |
| `flutter build apk --debug`, for arm64 | built, with the `.debug` id |
| `flutter build macos --debug` | built, in a copy with an id of its own |
| `openspec validate --strict` | valid |

No files of the Android or macOS project changed in this phase. The screen tests also passed as on a computer that is 5 and 20 times as slow. A test of installing an update had failed once on GitHub, after phase 4 was merged. It went on before the download had written its last note, which a busy computer takes longer for. It waits for that now.

### Not tried

- A phone with another keyboard than Google's. A real phone was tried after the review, see below.
- VoiceOver, as it talks and takes over the keyboard of the Mac it runs on. The tests check what the app tells it. The owner accepted this gap on 2027-01-01.
- Google Drive. An update and release builds were rehearsed after the review, see below.

## After the review of the whole change

Recorded on 2027-01-01 at commit `8235e25`. The review of the pull request into `main` (#27) led to five more commits, from `3190981` to `8235e25`. They change what happens to a tag that is typed but not added, how a page is left while another device's change is waiting, what ⌘N and ⌘[ do with the filter drawer and the calendar in front, and the count of entries that aren't read yet or can't be.

### The checks from the README

| Check | Result |
| --- | --- |
| `dart format`, `flutter analyze` and `flutter test` | passed on GitHub. 1,638 tests passed, and 1 skipped as before |
| `flutter build apk --debug` and `flutter build macos --debug` | built on GitHub, with the right ids |

### In the running app

A script drove debug builds with a made-up journal, in an emulator with Android 17 and on macOS, in a copy with an id of its own. It pressed the real Back key on Android, and sent real key events to a window that really changed its size on macOS. A change from another device was put in as sync does it, without a second device.

| Tried | Android | macOS |
| --- | --- | --- |
| A tag that is only typed is kept when a note is left | "Done", outside, Back | "Done", outside, ⌘↵, Escape, ⌘[ |
| The same when a note becomes an entry, and when the app locks with the entry open | Yes | Yes, with ⌘L |
| One press leaves an entry and a note with a change from another device waiting, and makes no copy | Back and "Done" | ⌘[ for both |
| Taking a typed tag back shows the other device's version | Yes | Yes |
| With a full disk, leaving asks first, and staying loses nothing | Yes | Yes |
| ⌘N closes the filter drawer, and the new entry can be used | | Yes |
| ⌘[ closes the drawer first, and then the calendar | | Yes |
| The drawer makes way for the sidebar in a wide window, and stays shut after that | | Yes |
| No frame says "No entries" for a day that isn't read yet or can't be | Yes | Yes |

If the keyboard is open on Android, the first Back closes that, as in every app. With a tag typed, Escape on macOS and a tap outside on Android took two presses.

### On a real phone

The owner did the two device checks of #27 with the debug build of `8235e25`, about the colors and sizes in both themes and the touch feedback, and said that they look good.

### An update from 1.1.1

Rehearsed on 2027-01-01 in an emulator with Android 17, with release builds of 1.1.1 and of this change as 1.2.0, a made-up key, and a folder in place of Google Drive. Both had a package name of their own. Version 1.1.1 wrote a journal with 300 entries, 60 of them quick notes, and synced it. It then found the update, downloaded it and had Android install it. Leaving Android's question counted as a no the first time, as the README says: the journal was locked, nothing was lost, and another try worked.

Version 1.2.0 opened that journal with the same password. All 300 entries and 60 quick notes were there, and the entry that was opened had its text, folder, mood and tag. It said once what is new, synced, and called itself up to date. The app for the Mac wasn't tried as a release build, as that one opens the real journal.
