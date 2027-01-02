# Design

## Context

See proposal.md for why, and the specs for what it has to do. This is what the design has to work with:

- **`Updater` (`lib/updates/updater.dart`) has the state, and only knows what sync has found.** `update` is the note in `Sync.update`, `isConnected` is `Sync.isOn`, and a download that someone wanted goes on after a sync that got through.
- **`UpdateDownload.get` reads from a `SyncStorage`.** It lists the folder, asks for `update.<build>.apk` from a byte on, and keeps what has arrived after a `StorageException`. A part is named after the build number and the hash, so it doesn't matter where the rest comes from.
- **The checks of an APK are on the phone.** `UpdateDownload` compares size and hash with the note. `AppUpdate.kt` compares the app id, the build number and the signing key before Android gets anything.
- **`GoogleClient` is the pattern for connections:** a fixed list of hosts, HTTPS only, no redirects, a plain user agent, and time limits. `test/privacy_rules_test.dart` holds the whole code to a list of hosts.
- **`tool/release.sh`** keeps the APK, tags the commit, and publishes after a yes. Its test has a stand-in for GitHub.

How GitHub answers someone who isn't signed in was tried on Jan 2, 2027, with release 1.2.0:

| Asked for | Answer |
| --- | --- |
| `github.com/<repo>/releases/latest/download/<file>` | 302 to `/releases/download/v1.2.0/<file>` on `github.com`, then 302 to `release-assets.githubusercontent.com`, then the file |
| The same, from a byte on | 206 with only that part |
| A file that the release doesn't have | 404 |
| `api.github.com/repos/<repo>/releases/latest` | 403, as the 60 requests an hour for this IP address were used up |

## Goals / Non-Goals

**Goals:**

- One way through download, checks and install, wherever an update comes from.
- GitHub gets to know as little as a download needs.
- Nothing that GitHub says, or doesn't say, can cost anything of the journal.

**Non-Goals:**

- Other sources, or a choice between versions.
- Hiding from GitHub that this IP address has Privatium. That would take a server in between.

## Overview

```
 Mac                            GitHub release              Phone
 ------------------------       ------------------          --------------------------------
 tool/release.sh
   confirms the APK
   makes the note out of it
   keeps both
   asks, then publishes  ---->  Privatium-<v>+<b>.apk
                                update.json         ---->   after an unlock, once a day,
 Settings > Send update                                     or "Check now"
   update.enc, the APK   ---->  Google Drive        ---->   sync
                                                                   |
                                                            the higher build number counts,
                                                            Google Drive if they are the same
                                                                   |
                                                            as before: card, tap, download,
                                                            checks, lock, Android asks
```

## Decisions

### 1. A file at a fixed address, and not GitHub's API

Each release gets `update.json`, and the app asks for `https://github.com/cnhy-nero-diskard/PrivatiumReworked/releases/latest/download/update.json`. GitHub sends that on to the newest release. The API allows 60 requests an hour for an IP address, which a phone shares with others in its mobile network. The file came while the API refused the same address. If GitHub limits it too, that is no answer like any other. And the format is the project's own.

It has the fields of `UpdateNote.toJson()`, so `UpdateNote.fromJson` reads both kinds. The same promise holds for it: what is there now never changes or goes, and what is added is optional.

*Instead of:* the API, which also has no field for the build number or the oldest Android. Or reading the page of the release, which can change at any time.

### 2. The release command makes the note and keeps it

After the APK is confirmed, `tool/release.sh` writes `Privatium-<version>+<build>.json` next to it. The version, build number and oldest Android come from `aapt2`, which it asks already. The size and hash come from the file, and what's new from `CHANGELOG.md` at that commit. `jq` makes the JSON, and comes with macOS 15 and later. For GitHub, it is copied to the name `update.json`.

What's new goes in as it is in the changelog. The app makes plain text out of it with what `Changelog` does for its own, which leaves plain text alone. So there is one place that knows how.

Both files go up with the same `gh release create`, so the release only becomes public once both are there. Afterwards the command asks for the very address that the app asks.

Release 1.2.0 has no note. If there is none next to a kept APK, the command says so and only compares the APK.

*Instead of:* a small program in Dart that uses `Apk.read`. `dart run` can't load it, as what it needs imports Flutter. A test shows that both say the same.

### 3. A client of its own, with its own list of hosts

`lib/updates/github_releases.dart` has the only way to GitHub. It allows HTTPS to `github.com` and to hosts that end in `.githubusercontent.com`, and nothing else. It follows up to five redirects itself, and checks each against that list. The second part is a pattern because GitHub has changed the name of that host before. An app that is out there can't be told about the next one.

- The user agent is `Privatium`, without a version. Cookies aren't kept, and `dart:io` sends none by itself.
- `accept-encoding: identity`, as for Google Drive, so that a part of a file is what it says.
- `update.json` is read up to 64 KiB. More than that isn't a note.
- The address of the APK is put together from the version and build number of the note, once both look like such. An address in the note would be ignored.
- It throws a `StorageException`, as `UpdateDownload` keeps a part for that one: `missing` for 404, `offline` for no connection, 403, 429 and 5xx, and `refused` for everything else.

`GoogleClient` stays as it is, so sync still can't get to GitHub.

### 4. `UpdateDownload` reads from a source

`get` takes an `UpdateSource` in place of a `SyncStorage`, with `open(note, from:)` and `close()`. There are two: the folder of sync, which does what `_getRest` does today, and the release on GitHub. Everything after that stays one way.

### 5. The updater puts both together

`update` is the note with the higher build number. At the same one, the note from Google Drive counts: it is sealed with the key of the journal, and Google is asked anyway. It also settles which source a download uses, so a part from GitHub goes on from Google Drive if the Mac sends the same file in between.

What has to outlive the app goes in the `meta` table, which needs no change of the tables:

| Row | Holds |
| --- | --- |
| `update.github` | The last readable note from GitHub, and when it was read |
| `update.githubCheckedAt` | When GitHub last responded, even if it had no readable note |
| `update.lookOnGitHub` | `no` if someone has turned it off |

Neither starts with `sync.`, so they stay when sync is turned off, and aren't sent to other devices. A response without a readable note keeps the last valid note but updates `update.githubCheckedAt`; a failure before a response changes neither.

The updater looks when a journal is open, its rows are read, the switch is on, and GitHub hasn't responded in the last 24 hours. A response time from the future counts as none, as for "Later". A download that was wanted from GitHub goes on after an unlock, without looking first.

Two things keep a download from Google Drive safe from a release on GitHub that is older. The updater compares nothing before sync has read from the journal whether it is on, and what it knows. That takes a small getter in `Sync`. And while sync is off, a part from Google Drive stays, as before, unless GitHub has an update too.

On a Mac and in a debug build there is no source for GitHub at all, as `main.dart` only makes one if there is an installer and the build takes part.

### 6. What the page says

`isConnected` becomes "has a way to hear of updates". The page gets "Check now" and the switch "Look for updates on GitHub", with: "Once a day, after you unlock your journal. GitHub sees the IP address of this phone, and that Privatium asks. So it can tell on which days you open your journal, but it sees nothing of what is in there." While it looks, the page says so.

"Up to date" needs an answer: a sync that is on, or one from GitHub. `updateProblem` gets to know where the update came from, as most of its advice is to send it again from the Mac. For GitHub, it is to try again, or to wait for the next version.

### 7. A note from GitHub isn't signed

The note in Google Drive can only be made with the key of the journal. Whoever can change a release on GitHub could write anything in `update.json`. That gets them no further than a wrong announcement: the APK has to be signed with the key of the installed app, be that app, and have a higher build number. What's new is shown as plain text, where nothing can be opened, and cut after 4,000 characters.

*Instead of:* signing the note with the key of the app. The app would have to check that by itself, for a gain that Android's own check makes small.

## Risks / Trade-offs

- [GitHub can tell on which days a journal was opened from an IP address] → The switch turns it off. The plan, the README and the page say so. Asking less often would tell less, but leave people on an old version for longer.
- [GitHub changes its addresses] → The app finds nothing there, and says so after "Check now". Google Drive, the browser and the cable still work.
- [The repository is renamed or made private] → GitHub sends the old name on to the new one on the same host. If it is private, there is no answer, as above.
- [An update from GitHub comes before the Mac has the new version] → The README has the phone first already, and a phone with a new sync format makes the Mac say that it has to be updated.
- [Someone is used to an app that only talks to Google] → What's new in that version says it first, and where the switch is.

## Migration Plan

1. The version with this is 1.3.0. It gets on the phone from the browser or from the Mac, as 1.2.0 doesn't look on GitHub.
2. It is the first release with a note, so there is nothing to find before the one after it.
3. If it goes wrong, the switch turns it off, and a later version comes in any of the other ways.
