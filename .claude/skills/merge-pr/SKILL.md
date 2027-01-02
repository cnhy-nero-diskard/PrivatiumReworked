---
name: merge-pr
description: Verify and merge a Privatium GitHub pull request into main, and make a release only on an explicit request. Use whenever asked to merge a PR, including "merge PR 20" or "merge, no release", and for release requests such as "merge and release minor" or "release patch". Check OpenSpec implementation and verification before merging, even when CI is green.
license: MIT
compatibility: Requires Git, authenticated GitHub CLI, Flutter, and OpenSpec for associated changes.
---

# Merge PR

A merge does not authorize a release: release only when the user explicitly asks for one, following section 4. A yes covers this merge or this release only, not the next one.

A merge request does cover the routine work in this skill: running missing checks, updating the branch, syncing, archiving and waiting for CI. Do it without asking. Stop for the user only where a step says to.

`milestone-ship` merges its own milestone PRs under its own rules. Use this skill for one that it held once the user asks to merge it.

## 1. Identify the PR and read its scope

- Verify `origin` points to the intended Privatium repository. Use the PR number or URL the user gave; otherwise list open PRs targeting `main` and ask which one to merge. Never auto-select.
- Read the PR body, changed paths, state, draft status, base, head SHA, and reviews. Only merge an open, non-draft PR into `main`. If its base is another branch, get explicit confirmation of that destination first; do not retarget the PR. Report conflicts or blocking reviews instead of bypassing them. For a PR from a fork, read the whole diff before running any of its code on this computer.
- Match OpenSpec changes by the PR body, changed `openspec/changes/` paths, or head branch name. Look under `openspec/changes/archive/` too. Inspect the files at the PR head, not a possibly stale local branch. If the association is ambiguous, ask which changes apply.
- If no change is associated, read the diff. When app behavior stays the same (agent files, docs, CI, tests, dependency bumps), or the PR fixes a bug as its issue describes, continue without asking and say so in the final report. When it changes app behavior in another way, ask before merging.
- If `mergeStateStatus` is `BEHIND`, run `gh pr update-branch <number>` before the checks below, so they run on the code that will be merged. Do it again if the base moves before the merge. Stop on conflicts.

## 2. Gate on implementation and verification

- For each associated change, read `tasks.md`, `verification.md` if there is one, and the PR's verification notes. `openspec status --change <name> --json` checks planning artifacts; `isComplete: true` does **not** prove that implementation or verification is done. For active changes use `openspec instructions apply --change <name> --json` to cross-check task progress. Review archived checklists too.
- List the gaps: unchecked tasks, missing completion evidence, and checks that the PR or its tasks say weren't done. Green CI, a bare merge request and "no release" don't close a gap.
- **Close every gap you can yourself.** Never offer the user a check that you could run. Run it on the PR head; an earlier result still counts if no app or test code has changed since.
  - **Formatting, analysis, tests and builds:** follow the README's [required checks](../../../README.md#run-the-required-checks).
  - **What the app does on a device:** use a debug build in an emulator or on the Mac, with a made-up journal, following [`run-on-device`](../run-on-device/SKILL.md).
  - **An update over the last release:** rehearse it in an emulator, with made-up journals and a throwaway signing key. `tool/rehearsal/` puts a folder in the place of Google Drive.
- **Never check anything on the user's phone or in the Privatium that is installed on the Mac.** They can have a real journal in them. Don't open, replace, uninstall, screenshot or read either of them. A release build has the same bundle id as the real app, so don't start one on the Mac.
- If a check fails because of its environment, such as an emulator that didn't boot or a download that was refused, run it again. Otherwise see whether `main` fails the same way, then stop and report it.
- **Ask once about the rest.** Some gaps need the user: their phone, keys or accounts, a visual sign-off, a known bug, or a check that can't run before the merge. Changes to key handling, encryption, the database, the sync format or an importer also need their explicit yes to merging, unless they gave it knowing that. Start your own checks first. Then put everything that needs the user into one question, with short steps. Don't sync, archive, push or merge until your checks have passed and the user has answered. If nothing needs the user, skip the question.
- The answer covers the rest of this run. Ask again only about something they haven't seen, such as a failed check or a new bug. If the user says they did a check, count it as done and note which version it covered. If they accept unfinished tasks, leave those tasks open and the change unarchived.
- For a complete active change, sync delta specs using [`openspec-sync-specs`](../openspec-sync-specs/SKILL.md), then archive using [`openspec-archive-change`](../openspec-archive-change/SKILL.md), both on the PR branch. Skip sync if there are no deltas. If already archived and synced, don't edit anything. A change with tasks that can only be done after a release stays active, and is archived later in a docs PR of its own. An explicit request not to archive skips the sync/archive step, not the verification gate.
- Before any sync/archive edits, use a clean worktree for the PR head branch. Fetch and fast-forward only; verify the local SHA matches the inspected PR head. Stop if the branch diverged, is not writable, or the head changed. Commit and push sync and archive separately to the verified PR branch, without tags or force. Re-read the PR and recheck the new head after those pushes.

## 3. Merge the verified head

- Review `gh pr checks <number>` and confirm that `check` and `android` from `ci.yml` have passed for the current head. For queued or pending checks, run `gh pr checks <number> --watch` and continue automatically when they pass. After a push, allow time for checks to register. If the head changed, repeat verification for the new head. If a check failed only because of the network or GitHub itself, such as a refused download (`429`) or no runner, rerun it once with `gh run rerun <run-id> --failed`. Stop on any other failure, on a second one, or on persistently missing results, and report the run links. A test that failed is never rerun until it passes. Do not enable auto-merge or bypass the rules on `main`.
- `build` from `macos.yml` only runs for PRs that can break the Mac app, and GitHub cancels it when it has no Mac to spare. If it was cancelled or is stuck in the queue, run `flutter build macos --debug` and `tool/check_identity.sh debug` on the PR head on this Mac instead, and say so. If it failed, stop.
- Reconfirm the PR is open, ready, and still targeting the verified base. Merge using the verified head SHA:

  ```bash
  gh pr merge <number> --merge --match-head-commit <verified-head-sha>
  ```

  Use squash or rebase only if requested. Do not delete branches. If GitHub rejects the merge, report the blocker rather than retrying with weaker checks.
- Verify GitHub reports `MERGED`. Report the merge SHA, the checks you ran, what was synced or archived, and any explicitly accepted gaps. Do not bump a version, tag or build a release as part of a merge. If the user explicitly asked for a release, continue with section 4.

## 4. Release on an explicit request

A request like "release patch" or "release 1.2.0" starts here. Never guess the bump or version. Follow [Release builds](../../../README.md#release-builds) in the README; it is the source of truth.

1. **Set the version through a pull request.** If `pubspec.yaml` on `origin/main` already has the intended version and no tag `v<version>` exists, skip this step. Otherwise, from `origin/main`, create the branch `release/<version>`, raise the version and the build number, and add a section to `CHANGELOG.md` as [Change the version](../../../README.md#change-the-version) describes. Show the user the changelog text, as the app shows it to whoever uses it. Commit, push without tags, open a PR into `main`, and merge it with section 3.
2. **Wait for CI on main.** Fetch, record the full SHA of `origin/main`, and watch the `CI` run for it with `gh run watch <run-id> --exit-status`. Stop if it fails.
3. **Build and tag.** On a clean `main` that matches `origin/main`, run `tool/release.sh < /dev/null` in the main checkout, as a worktree doesn't have the signing key. It runs the required checks, builds both apps, compares the signing key with the last release, keeps the APK outside the repository, and tags the commit locally. Without an answer, it then publishes nothing. If it stops, report its message and stop too. Never work around it, tag by hand, answer its question about the signing key for the user, or print anything from `android/key.properties`, `.env.google` or the key's folder.
4. **Put it on GitHub.** Whether to do that is the user's to answer, as anyone can download the APK from then on, phones with 1.3.0 or later offer it by themselves, and nobody can take that back. If they haven't said in this request that this version should go on GitHub, ask them now. After their yes, and only if step 3 has kept and tagged the release, run `printf 'yes\n' | tool/release.sh`. It builds nothing this time, pushes the tag, makes the release with the kept APK and its note, and checks both as anyone gets them. If it fails, report its message. The same yes covers running it again to go on. Never push the tag or make the release by hand, and never delete a release on GitHub without the user's yes.
5. **Hand over the rest.** Updating the phone and replacing the app on the Mac are the user's, in that order. Give them the steps that `tool/release.sh` printed, with the link to the release, which they can open in the phone's browser. Say that a phone with 1.3.0 or later finds a release on GitHub within a day, or at once with "Check now" on the page of the update, and that an older one only hears of an update that was sent from the Mac. Replace the Mac app only if they ask for it, after they have quit it, and don't open it.

Never move, delete or reuse a tag. **Never use `flutter install` or `flutter run --release` for a phone, and never uninstall the app:** each can delete the journal on it. If an update by cable is asked for, it is `adb -s <serial> install -r <apk>` and nothing else, and a refusal is a stop.
