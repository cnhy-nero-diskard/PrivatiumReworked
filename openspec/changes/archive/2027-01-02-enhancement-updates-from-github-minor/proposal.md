# Proposal

There is no source issue. It builds on `enhancement-github-releases-minor`, which is archived.

## Why

Every release goes on GitHub now, but Privatium doesn't look there. So a phone only hears of a new version after the Mac has sent the APK through Google Drive, although the same file is already online. Someone who forgets that step, or doesn't sync, isn't told at all.

## What Changes

**On the phone**

- After an unlock, and at most once a day, the app looks on GitHub for a newer release. It shows one in the same places as an update from the Mac, and gets and installs it in the same way: after a tap, with the same checks, and with Android's own question.
- This also works without sync.
- "Check now" on the page of the update looks at once.
- A switch on that page turns looking on GitHub off. It is on at first, and each device has its own.
- If a release is in Google Drive too, it is taken from there, so GitHub isn't asked for more than it has to be.
- What the app says about updating by hand also names the phone's browser.

**In a release**

- `tool/release.sh` makes a small note about each release, `update.json`, and puts it on GitHub next to the APK. The app reads that and nothing else to find out which version is the newest.

**Privacy rules**

- The rule that the app only connects to Google gets a second exception, for the phone: `github.com`, and the address under `githubusercontent.com` that it sends downloads to. The owner decided that on Jan 2, 2027.
- GitHub sees the IP address, the time, and that it is Privatium that asks. As the app looks after an unlock, that says on which days the journal was opened. It doesn't see the version that is installed, an id, or anything of the journal.

**Not in this change**

- The Mac app looking on GitHub. Releases are made on a Mac, and it already says when another device has a newer version.
- Looking while the journal is locked or the app is closed, notifications, and installing without a tap.
- Taking away the way through Google Drive. It is what reaches devices with 1.1.0 to 1.2.0, and works for a release that isn't on GitHub.

The first version with this still has to get on the phone in one of the ways there are now.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `update-discovery`: a phone also finds an update on GitHub, without sync, once a day or when asked, unless that is turned off.
- `update-installation`: a download from GitHub goes on and is checked like one from Google Drive, and has words of its own when it fails.
- `app-releases`: a release on GitHub has a note that the app can read.

## Impact

- **App code**: new `lib/updates/github_releases.dart`. Changes in `lib/updates/` (`updater.dart`, `update_download.dart`, `changelog.dart`), `lib/main.dart`, `lib/screens/update_screen.dart` and `lib/widgets/update_status.dart`. No change of the journal's tables, the sync format or the signing key.
- **Android**: no new permission.
- **Dependencies**: none. `http` is there already.
- **Tools**: `tool/release.sh` and `test/release_test.dart`.
- **Docs**: the privacy rules in `docs/MVP_PLAN.md`, `README.md` and the `merge-pr` skill. `test/privacy_rules_test.dart` gets the new hosts.
