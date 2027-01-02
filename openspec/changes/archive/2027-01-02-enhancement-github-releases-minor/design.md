# Design

## Context

See proposal.md for why, and the spec for what it has to do. `tool/release.sh` confirms both apps, keeps the APK in `~/Privatium-releases` and tags the commit. Until now it changed nothing but this Mac. The release of 1.2.0 on GitHub was made by hand, and is the model for the others.

## Goals / Non-Goals

**Goals:**

- Nothing becomes public by accident, or before all of it was confirmed.
- Whatever goes wrong halfway, running the command again is the way on.

**Non-Goals:**

- Publishing any other version than the one in `pubspec.yaml`. If that was raised before a release was published, the older one stays on this Mac.
- Building in CI. That would need the signing key on GitHub, next to a public repository.

## Decisions

### 1. One command, with a question

The owner decided this on Jan 2, 2027. A second command that `tool/release.sh` would name as its next step was the alternative. It would have kept the old requirement as it was, but one command has fewer steps to remember. The question comes once the release is kept and tagged, so a no loses nothing, and there is time to try the APK first. Only "yes" counts, as for the question about the signing key. Both are read separately, so one yes never answers the two.

### 2. The tag and the kept APK say that a release was made

The command first looks for the tag of the version. If it is there with the same build number, and its APK was kept, there is nothing to build, and no build number to compare. The changelog is read from the tag, since a pull request can have been merged in between. A resumed run needs neither the signing key nor `.env.google`. The rules about `main` still come first, so the version is always the one that was merged.

### 3. GitHub says how far it got

Nothing about the progress is kept on this Mac, as it could be wrong. Each run asks GitHub:

| GitHub has | What the command does after a yes |
| --- | --- |
| No release | Pushes the tag, which changes nothing if it is there, and makes the release |
| A draft | Sends the APK again and publishes the draft |
| A release without the APK | Sends the APK |
| A release with the APK | Asks nothing, and only compares the download |

`gh release create` with a file makes a draft, sends the file and only then publishes it. It removes the draft if that fails, but not if it is killed, which is where a draft comes from. `--verify-tag` keeps it from making a tag by itself. If the question to GitHub fails, it looks like there is no release. Then `gh release create` refuses to make a second one.

### 4. The download is checked with `curl`

`gh release download` is signed in, and would also work if the repository was private. `curl` gets what the browser of a phone gets. The file is compared byte by byte with the kept one.

### 5. The step for the Mac looks at the build folder

The steps that are left end with deleting the old app and copying the new one. When the command is run again later, the build folder can be empty or have another version. Then it says how to build that version again first, so that nobody deletes the old app with nothing to replace it.

## Risks / Trade-offs

- [A published APK can't be taken back from whoever has it] → It is the file that was just confirmed: signed with the same key, the right app and version. Nothing from `.env.google` is in it, as only the build for the Mac gets that.
- [A draft that someone wrote by hand is published with their notes] → Only the owner can write one, and it takes a yes.
- [Someone updates the phone from GitHub and waits for the app to announce the next version] → The command and the README say that only an update sent from the Mac is announced.
