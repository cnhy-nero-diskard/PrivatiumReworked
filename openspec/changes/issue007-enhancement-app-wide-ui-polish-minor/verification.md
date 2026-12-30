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
