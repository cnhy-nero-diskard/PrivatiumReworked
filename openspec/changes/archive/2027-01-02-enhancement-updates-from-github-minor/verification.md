# What shows that the specs are met

Each scenario of this change, and the test that shows it. Every journal in here is made up. "Rehearsed" and "recorded" are about the two sections at the end. Names of tests are cut to their file:

| Short | File |
| --- | --- |
| release | `test/release_test.dart` |
| github_releases, updater | `test/updates/` |
| update page, settings page, unlock page, small windows | `test/screens/` |
| privacy_rules | `test/privacy_rules_test.dart` |

## app-releases

| Scenario | Shown by |
| --- | --- |
| Publishing a release | release: "a release has the APK that was kept, and what is new" |
| Another file arrives | release: "it is only fine if the APK arrives as it was kept" |
| The download doesn't work | release: "it is only fine if the APK arrives as it was kept" |
| The note isn't where the app looks | release: "it is only fine if the note is where the app looks" |
| A required note was lost | release: "a missing note for a release phones can find stops before publishing" |
| A release predates phone update discovery | release: "a release from before there were notes has none" |
| Making a release | release: "a release has the APK that was kept, and what is new". The notes of the rehearsal were made by the same lines of `tool/release.sh`, from real APKs, and the app could read them |
| Going on with it later | release: "a release can wait, and is then what it was when it was made", "it goes on if the files were cut off" and "a release without one of the files gets it" |

## update-discovery

| Scenario | Shown by |
| --- | --- |
| Which hosts are used | github_releases: "its APK arrives, from wherever it is asked for" and "it is not sent on to anywhere else"; privacy_rules: "only one file has a way to GitHub"; update page: "only exists on a phone" and "and not in a debug build". Recorded |
| An update is available | update page: "leads to a release that nobody has sent" |
| Sync is off | settings page and update page: "Not looking for updates, as sync is off"; update page: "can turn it off, and then says so" |
| Only GitHub is asked | update page: "looks at once, and says what came of it" and "is never up to date without an answer" |
| An older app on the phone | unlock page, with the browser and the cable; update page: "by hand, a phone has a browser and a cable" |
| A newer release | updater: "a newer release is found without sync" and "it is found the next day, and asked no more than that" |
| Looked already | updater: "it is found the next day, and asked no more than that". Rehearsed |
| No connection | updater: "without a connection, the next unlock tries again". Recorded, as GitHub has no note for 1.2.0 |
| The clock was wrong | updater: "a clock that was wrong does not stop it for years" |
| Right after a release | updater: "someone can look at any time"; update page: "looks at once, and says what came of it". Rehearsed |
| It doesn't work | updater: "and hears if that did not work"; update page: "is never up to date without an answer". Rehearsed |
| Turned off | updater: "nothing connects to it on any later day"; update page: "can turn it off, and then says so", "can not change that before the journal says what it is" and "says if the journal can not keep that". Recorded |
| Turned off with an update from there | updater: "a download from there ends, and leaves nothing"; update page: "can turn it off, and then says so" |
| Two phones look | github_releases: "every request is the same, whoever asks" and "a real connection adds nothing that says more". Recorded |
| GitHub is ahead | updater: "the higher build number counts" |
| The same in both | updater: "the one from Google Drive does if they are the same" |
| "Later" counts for both | updater: '"Later" is about both' |
| A release without a note | github_releases: "without a release or its files, there is nothing" and "what is not a note is no answer"; updater: "a response without a note counts for timing, not as an answer" and "a bad answer leaves what was known". Also with the real 1.2.0, see below |
| A note with more in it | github_releases: "a note with more in it is fine" |

## update-installation

| Scenario | Shown by |
| --- | --- |
| The connection is lost | updater: "goes on when someone tries again, and not before"; github_releases: "a lost connection is one, also halfway". Also with the real 1.2.0 |
| The journal locks | updater: "goes on after the next unlock, without looking first". Rehearsed, after a lost connection |
| The APK is gone from the folder | Unchanged, and still shown by the tests for an update from the Mac |
| A newer update in the meantime | updater: "ends if there is an even newer release" and "a download from there is not lost to an older release" |
| A look during install preparation | updater: "a look during prepare keeps the APK until install is taken back" |
| The Mac sends it in the meantime | updater: "the rest of a download can come from there" and "also if it is still going on" |
| Another signing key | updater: "with another key is deleted before Android sees it"; update page: "leads to a release that nobody has sent" and "never leads to uninstalling the app". Rehearsed |
| A damaged APK | updater: "of something else is deleted, and can be tried again" |
| The release is gone | updater: "of a release that is gone asks for another one" |

That no text about a release asks for anything from the Mac or Google Drive is shown by update page: "never needs anything from the Mac or Google Drive", for every problem that there is. The page is usable on the smallest screen and with the largest text: update page: "fits on a small screen with large text"; small windows: "the page of the update fits on a phone".

## Pictures

The page before and after, drawn from a made-up journal. On the left is 1.2.0 without sync, then the same with an answer from GitHub, and then with a newer release.

![In light](pictures/update-page-light.png)

![In dark](pictures/update-page-dark.png)

## With the real release 1.2.0

Read once with the client of the app on 2027-01-02, without publishing or changing anything.

- The address of the note answers with 404, which the client takes for "missing". So nothing is offered for a release from before this change.
- The download of the APK was cut off after 10,006,627 of 29,096,888 bytes. It went on from there with a second request, which GitHub answered with just the missing part. The whole file has the SHA-256 that GitHub shows for it.

## Rehearsed

On 2027-01-02, in an emulator with Android 17, with release builds that had a package name and a signing key made up for it. `tool/rehearsal/github.dart` was in the place of GitHub. Sync was never turned on, and the journal had two entries.

| What was tried | What came of it |
| --- | --- |
| An unlock while there is no release | Nothing gets in the way, and Settings says "No answer from GitHub yet" |
| "Check now" without a connection | It says that GitHub can't be reached, and not "Up to date" |
| "Check now" with a newer release | 1.3.0 is offered with what's new, and nothing is downloaded yet |
| The connection is lost halfway | It says so, and keeps what has arrived |
| Locking and unlocking after that | It goes on by itself from the same byte, and doesn't look for a release again |
| Installing 1.3.0 over 1.2.0 | Android asks, and the journal opens with both entries |
| 1.4.0, signed with another key | It is deleted before Android sees it, and the journal is still open with both entries |
| 1.4.0 with the right key | Android asks, and the journal opens with both entries |

Play Protect didn't know this made-up app, and asked each time whether to send it to Google. It was installed without that.

The review then changed the updater and `tool/release.sh`. So all of this but turning on the permission to install was done again on the same day, with new builds of the reviewed code, and came out the same. Two more things were tried:

| What was tried | What came of it |
| --- | --- |
| Two unlocks after GitHub had answered that there is no note | It isn't asked again |
| Going back to the app while Android asks, and unlocking | The install is taken back, the journal stays open with both entries, and 1.3.0 can still be installed |

## Recorded

- **What is in a request.** The stand-in wrote down all 19 requests of the rehearsal. Besides the address, they only have `user-agent: Privatium`, `accept-encoding: identity`, and where a download goes on. The addresses are those of the newest note, and of the note and the APK of a release.
- **Where the app connects to.** For this, the app as it is, without the stand-in and only with another made-up package name, looked at the real GitHub. While it ran, the emulator's list of connections was read many times a second, for this app alone. This finds every connection that is open for a moment, but not what is in it.

| When | Connections |
| --- | --- |
| The first unlock | `github.com`, and the name server |
| An unlock without an earlier answer | `github.com`, and the name server |
| "Check now" | `github.com` |
| Turning the switch off, two unlocks after that, and the page of the update | None |

As the real 1.2.0 has no note, the app had nothing to download there. That its files come from `release-assets.githubusercontent.com` was seen with the client, as above.

## The checks from the README

Run on 2027-01-02 on the reviewed code.

| Check | Result |
| --- | --- |
| `dart format --output=none --set-exit-if-changed .` | passed |
| `flutter analyze` | no issues |
| `flutter test` | 1,724 passed, 1 skipped |
| `flutter build apk --debug` | built, and `tool/check_identity.sh` found the debug id |
| `flutter build macos --debug` | built, and `tool/check_identity.sh` found the debug id |
