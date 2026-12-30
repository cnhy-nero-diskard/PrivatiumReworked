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
