# Tasks

Every task leaves the app working and the README's checks passing, so each can be a commit of its own. Nothing of this is tried on a real phone or in the installed Mac app, as there are real journals in both.

## 1. The note of a release

- [x] 1.1 Have `tool/release.sh` make the note of a confirmed APK and keep it next to that (design 2). Verify in `test/release_test.dart` that `UpdateNote.fromJson` reads it with every field right, also with quotes, line breaks and ⌘ in the changelog, and that a run that stops leaves none.
- [x] 1.2 Publish it as `update.json` together with the APK, also when going on after a cut-off, and compare both as anyone gets them, the note from the address that the app uses. Verify in the same file with the stand-in for GitHub, and that a release without a kept note is only checked for its APK.
- [x] 1.3 Say in the steps at the end, in `README.md` and in `.claude/skills/merge-pr/SKILL.md` that phones find a release on GitHub from 1.3.0 on. Verify that nothing there says any more that the app doesn't look.

## 2. Asking GitHub

- [x] 2.1 Add `lib/updates/github_releases.dart` with the client and its hosts, redirects, limits and errors (design 3). Verify with a stand-in for the connection in `test/updates/github_releases_test.dart`: each answer in the table of the design, a redirect to another host, to HTTP and in a circle, an answer that is too large, and that the whole request is the same whatever is installed.
- [x] 2.2 Write the exception into the privacy rules of `docs/MVP_PLAN.md` (Network and Metadata), with what GitHub sees. Verify with `test/privacy_rules_test.dart`, which gets the new hosts, and a new test there that only this one file names them.
- [x] 2.3 Give `UpdateDownload` a source in place of the storage (design 4). Verify that all its tests pass as they are for Google Drive, and the ones about a cut-off, a damaged and a too long file for GitHub too.

## 3. Finding an update

- [x] 3.1 Have the updater look after an unlock, at most once in 24 hours, and remember the answer (design 5). Verify in `test/updates/updater_test.dart` with a clock that is moved: a newer release, looked already, no connection, a wrong clock, a locked journal, without sync, and a bad answer that leaves what was known.
- [x] 3.2 Put both ways together, with the source of a download. Verify there: GitHub ahead, Google Drive ahead, the same in both, "Later" for both, and a part from GitHub that goes on from Google Drive.
- [x] 3.3 Add the switch and looking at once to the updater. Verify there that nothing connects to GitHub while it is off, that turning it off ends a download from there and drops the update, and that a Mac and a debug build never connect.

## 4. What someone sees

- [x] 4.1 Add "Check now" and the switch to the page of the update, and the states of design 6. Verify in `test/screens/update_test.dart`: looking, found, nothing newer, no connection, and never "Up to date" without an answer. In the smallest window and with the largest text, as `test/screens/small_windows_test.dart` does.
- [x] 4.2 Give problems of an update from GitHub words that work without the Mac, and name the browser in what is said about updating by hand, also on the unlock screen. Verify with tests for each problem, and that none of them asks to send something from the Mac.
- [x] 4.3 Draw before and after pictures of the page in light and dark with a made-up journal, for the pull request.

## 5. All of it together

- [ ] 5.1 Read the real release 1.2.0 with the client once, without publishing anything: the address of a note gives "missing", and the APK arrives whole when it is cut off and goes on. Verify with its SHA-256.
- [ ] 5.2 Rehearse it in an emulator with release builds, a package name and a signing key made up for it, and a stand-in for GitHub: from one version to the next without sync, with the connection cut off halfway, and with an APK that has another key. Verify that the journal opens with every entry after each.
- [ ] 5.3 Record the requests of the app in that emulator for an unlock, "Check now" and with the switch off. Verify that they go to the hosts in the plan and have nothing in them that the spec rules out.
- [ ] 5.4 Write what shows each scenario in `verification.md`, and run the README's required checks.

## Workflow follow-up

- Release 1.3.0 on an explicit request. What's new has to say first that the phone now looks on GitHub, and where to turn that off.
- The release after that is the first one that a phone can find by itself.
- Sync the specs and archive the change when its pull request is merged.
