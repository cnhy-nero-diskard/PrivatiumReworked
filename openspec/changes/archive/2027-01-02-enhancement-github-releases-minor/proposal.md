# Proposal

There is no source issue, and there are no prerequisite changes.

## Why

An update from inside the app has to be sent from the Mac first. Someone who only wants to install the new version on the phone has to go through that too, or find a cable. Version 1.2.0 was put on GitHub by hand, with its APK, and the phone's browser was enough to update from there. Every release should be there, and not depend on someone remembering how that was done.

## What Changes

- `tool/release.sh` also publishes. Once the release is kept and tagged, it asks whether to put it on GitHub. After a yes, it pushes the tag and makes a release with the kept APK, what's new, how to install it and its checksum. Then it downloads the APK without signing in, and compares it.
- Without a yes, it changes nothing but this Mac, as before.
- Running it again for a version that is tagged no longer stops. It builds nothing, and goes on with what isn't on GitHub yet.
- It no longer leaves pushing the tag to the owner. The steps that are left are updating the phone and replacing the app on the Mac.
- The README says how to update a phone from its browser, and that Privatium itself says nothing about a version that is only on GitHub.
- The `merge-pr` skill says who answers the new question.

**Not in this change**

- The app looking at GitHub. Its privacy rules only allow connections to Google, and the way through Google Drive stays as it is.
- The app for the Mac as a download. It is signed for the Mac that built it, and has the owner's Google client in it.
- Releases on GitHub for the versions before 1.2.0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app-releases`: the release command can put a release on GitHub, where anyone can download its APK, and can be run again to go on with that.

## Impact

- **Tools**: `tool/release.sh`. Publishing needs the GitHub CLI, signed in. Without it, the release is still made, and can be published later.
- **Tests**: `test/release_test.dart`, with a stand-in for GitHub.
- **Docs**: Release builds in `README.md`, and `.claude/skills/merge-pr/SKILL.md`.
- **App**: none. It doesn't need a new version.
