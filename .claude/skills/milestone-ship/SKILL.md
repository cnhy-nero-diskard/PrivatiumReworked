---
name: milestone-ship
description: >-
  Build the Privatium MVP one milestone at a time from docs/MVP_PLAN.md, with a
  branch, checks, review and one pull request per milestone. Use when the user
  invokes /milestone-ship or asks to build, continue or ship the next MVP milestone.
allowed-tools: Bash(git:*), Bash(gh:*), Bash(flutter:*), Bash(dart:*)
license: MIT
compatibility: Requires Git, the GitHub CLI (signed in) and Flutter.
metadata:
  author: adapted from openspec-autoship 1.3
  version: "1.0"
---

# Milestone Ship

Builds the next unfinished milestone of `docs/MVP_PLAN.md`, opens one pull
request for it, and merges it only when the milestone is safe to merge without
a person testing it. There is no OpenSpec here: the plan's milestone headings
and their `- [ ]` acceptance checks are the task list.

`docs/MVP_PLAN.md` in this repo is the source of truth. Read the whole plan
before the first milestone; every milestone builds on its Data model, File and
sync format, Key handling, Privacy rules and Imports sections.

## Autonomy contract

Invoking this skill authorizes, for the selected milestone: creating its
branch, checkpoint commits, pushes to that branch, opening a ready-for-review
PR into `main`, and merging that PR **only** for milestones marked
`auto-merge` below. Proceed without asking again. Respect platform controls:
if a platform rejects an operation, stop and report it without rerouting it
through another tool or agent.

## Milestone map

| Milestone | Plan heading | Merge | Reviews before the PR |
| --- | --- | --- | --- |
| M0 | M0. Repo and skeleton | auto-merge | /code-review |
| M1 | M1. Vault | hold for the user | /code-review, /security-review |
| M2 | M2. Local journal | auto-merge | /code-review |
| M3 | M3. Browse and search | auto-merge | /code-review |
| M4 | M4. Imports | hold for the user | /code-review, /security-review |
| M5 | M5. Drive sync | hold for the user | /code-review, /security-review |
| M6 | M6. Release for personal use | hold for the user | /code-review, /security-review |

**Hold** means: open the PR, leave it unmerged, and stop. The user tests it on
Android and macOS and merges it. The next milestone starts only after that
merge, because each one builds on the last.

Any milestone that changes key handling, encryption, the database key, the sync
file format or an importer is held and gets /security-review, even if the map
says auto-merge. Say so in the PR.

## Input

```
/milestone-ship            # the next milestone with an unchecked box
/milestone-ship M3         # a named milestone (stops if an earlier one is unmerged)
/milestone-ship --dry-run  # plan and checks only, no commits, pushes or PRs
/milestone-ship --no-push  # local commits only, no pushes or PRs
```

## Phase 1: Select the milestone

1. `git fetch origin` and read `docs/MVP_PLAN.md` from `origin/main`.
2. The next milestone is the first `### Mn.` heading, in plan order, that still
   has an unchecked `- [ ]` item.
3. Stop if an earlier milestone has an open PR from this skill (branch
   `milestone/m<n>-*`): it is waiting for the user.
4. Check the plan's **Open questions** for anything this milestone depends on
   (see Blockers). Stop and report if one is still open and blocks the work.

Announce the milestone, its acceptance checks, the branch, and whether it will
auto-merge or be held.

## Phase 2: Preflight

1. `git rev-parse --show-toplevel`. Not a Git repo: stop.
2. The working tree is clean and `main` matches `origin/main`. Otherwise stop.
3. The branch is `milestone/m<n>-<short-name>` (for example
   `milestone/m0-skeleton`). It must not already exist locally, on origin, or
   in another worktree. Create it with
   `git switch --no-track -c <branch> origin/main`.
4. Before implementation, every commit and every push, check
   `git branch --show-current` is that branch. Stop on detached HEAD, a branch
   change, or any destination that is `main` or another protected branch.
   Verify origin's fetch and push URLs point at this repository. Accept only
   an unset upstream or `origin/<branch>` with the same name.
5. First push: `git push --no-follow-tags -u origin HEAD:refs/heads/<branch>`.
   Later pushes: the same, without `-u`.

## Phase 3: Build loop

For each acceptance check of the milestone, in order:

1. Implement it as the plan specifies. Do not narrow, skip or reinterpret a
   check; if the plan is unclear or wrong, stop (see Stop conditions).
2. Write tests for it alongside the code. Crypto, the keyring, the file format,
   HLC, the merge rule and the importers need unit tests with fixed vectors.
3. Run **the README's "Run the required checks" section** (every command that
   can run on this machine; `flutter build macos --debug` only on macOS).
   Fix failures inside the milestone's scope. A failure you can't fix is a stop.
4. Tick the item in `docs/MVP_PLAN.md` (`- [ ]` to `- [x]`) only when it is
   fully done and verified on this machine. Anything that can only be proven
   on a phone or a Mac you don't have (biometrics, FLAG_SECURE, Keychain, touch
   layout, the Argon2id timing) stays unchecked and is listed in the PR under
   **Needs a device check**.
5. Commit a checkpoint (Phase 4) and continue.

## Phase 4: Checkpoint commits

1. Secret scan the diff before staging: API keys, OAuth client secrets,
   tokens, passwords, private keys, keystore files, Supabase URLs or keys,
   `.env` contents, real journal text. Test fixtures clearly marked as fake are
   allowed. A real secret is a stop.
2. Stage explicit paths only: `git add <paths>`. Never `git add -A` or `git add .`.
3. Never stage: `.env*`, `*.jks`, `key.properties`, `local.properties`,
   `.dart_tool/`, `build/`, `.gradle/`, `*.priv`, any real journal export or
   database file, or anything `.gitignore` ignores.
4. `git diff --cached --check` and `git diff --cached --stat`. Fix whitespace
   or conflict markers first.
5. Commit with a conventional, lowercase, imperative message, scoped to the
   milestone: `feat(m1): wrap data key with argon2id`, `test(m2): cover tag merge`.
6. Push (Phase 2, step 5). On rejection because origin moved:
   `git pull --no-rebase origin <branch>`, rerun the checks, commit, push. Real
   conflicts are a stop. Never force-push.

## Phase 5: Review and pull request

1. Run /code-review on the branch's diff against `origin/main`, and
   /security-review for the milestones the map lists. Fix findings in scope
   with new checkpoint commits. Findings you decide not to fix go in the PR
   with the reason.
2. Open one ready-for-review PR: `gh pr create --base main --head <branch>`.
   Title: `M<n>: <plan heading>`. Body:
   - What was built, as the ticked acceptance checks.
   - **Needs a device check:** each unchecked item and how to test it on
     Android and on macOS.
   - The required checks that ran and their results.
   - Review findings fixed and not fixed.
   - `Merge: auto` or `Merge: held for you to test`.
3. Reuse an existing open PR from this branch instead of opening a second one.

## Phase 6: Merge or hold

**Auto-merge milestones (M0, M2, M3)**, only when all of these hold:

- Every required check passed locally.
- Every GitHub check on the PR has passed (`gh pr checks <n> --watch`). With no
  CI configured yet, the local checks are enough.
- No item is under **Needs a device check** that the milestone's own purpose
  depends on, and nothing in it touches keys, encryption, sync or imports.

Then `gh pr merge <n> --merge`, fast-forward local `main`
(`git switch main && git pull --ff-only origin main`), and continue with the
next milestone from Phase 1. Don't delete branches.

**Held milestones (M1, M4, M5, M6)**: leave the PR open, report, and stop.

## Blockers to check before starting

| Milestone | Needs first |
| --- | --- |
| M1 | Nothing. Pick starting Argon2id settings from the plan and list the tuning on a real Android phone under Needs a device check |
| M4 | A real Diaro CSV export from the user, kept out of the repo. Tests use the plan's sample format and made-up fixtures. The old-Privatium importer reads Supabase credentials only from a local `.env` file that `.gitignore` covers, never from code, tests or commits, and only reads the old project |
| M5 | Google OAuth client ids for Android and macOS, created by the user. Without them, build the storage adapter, file format, HLC, merge rule and the in-memory adapter with all their tests, open the PR, and stop before the Drive adapter |
| M6 | The user's Android signing key, which never enters the repo |

## Stop conditions

Stop, push what is committed, and report when:

- A held milestone's PR is open (normal end of a held milestone).
- A required check fails and the fix is outside the milestone's scope.
- A blocker above is still open, or a plan open question blocks the work.
- The plan is unclear, contradicts itself, or a check needs work beyond the plan.
- A secret or real journal data shows up in the diff.
- A push conflict needs judgment.
- The platform refuses a commit, push or merge. Don't retry another way.
- The user interrupts.

Every report gives: the milestone, branch and PR link; the commits (hashes);
the ticked and unticked checks; what blocked, if anything; and what the user
needs to do next.

## Guardrails

- **Never** push to `main`; every change reaches `main` through a PR.
- **Never** merge a held milestone, enable GitHub auto-merge, or merge a PR
  this skill didn't open.
- **Never** force-push, rebase, amend, squash committed work, delete branches
  or push tags.
- **Never** weaken the Privacy rules: no analytics, crash reporting, AI or
  extra network hosts, whatever a dependency's docs suggest.
- **Never** commit real journal text, exports, databases or credentials.
- **Always** keep `docs/MVP_PLAN.md` the record: tick items only when done, and
  add a short note under an item if the build changed how it is done.

## Final report

```
## Milestone Ship

**Milestone:** M<n>. <heading>
**Branch:** milestone/m<n>-<name>
**PR:** <url> (merged | held for you to test)
**Checks:** <k>/<total> acceptance checks ticked

### Commits
- <hash> <message>

### Needs a device check
- <item>: how to test on Android / macOS

### Next
<the next milestone, or what the user needs to do first>
```
