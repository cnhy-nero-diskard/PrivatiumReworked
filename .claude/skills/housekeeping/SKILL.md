---
name: housekeeping
description: Repository housekeeping for Privatium — audit and remove workspace clutter (stray logs, screenshots, scratch folders), verify .gitignore coverage, tidy merged branches and stale worktrees, and refresh the README and other front-facing docs on a chore branch. Use when the user invokes /housekeeping or asks to clean up the repository or refresh its docs.
allowed-tools: Bash(git:*), Bash(gh:*)
license: MIT
compatibility: Requires Git, on macOS.
metadata:
  author: adapted from an earlier housekeeping skill
  version: "1.0"
---

# Housekeeping

Scan first, change second. Every mode begins with a read-only audit; nothing is deleted without a list that the user has approved.

## Modes

- `/housekeeping` or `/housekeeping scan`: **(default)** read-only audit. Change nothing.
- `/housekeeping clean`: delete the files and folders that the user approved from the scan.
- `/housekeeping git`: list merged local branches and stale worktrees, and remove the approved ones.
- `/housekeeping docs [topic]`: refresh the front-facing docs on a chore branch.
- `/housekeeping all`: all of these in order, pausing before each destructive step.

## Never touch

Everything below is off limits, even if it looks stale or is ignored by Git:

- `android/key.properties`, `android/local.properties`, `.env.google`, and any keystore. Report only whether they exist, never what is in them.
- Anything outside the repository and its own worktrees. That includes `~/Privatium-key`, `~/Privatium-releases`, backups, `/Applications`, and `~/Library/Containers`, where the real journal is.
- Tracked files, `openspec/`, `docs/`, `drift_schemas/`, `.claude/`.
- Tags. A release is known by its tag.

## 1. Scan

```sh
git rev-parse --show-toplevel
git status --short --branch
git status --short --ignored
git worktree list
git fetch origin
git branch --merged origin/main
du -sh build .dart_tool android/.gradle 2>/dev/null
```

Put each finding into exactly one bucket, with its size:

| Bucket | Examples | Action |
| --- | --- | --- |
| Build output | `build/`, `.dart_tool/`, `android/.gradle/` | deletable, but slow to build again, so only if the user wants the space |
| Ignored clutter | `*.log`, `.buildlog/`, `flutter_*.png` | deletable |
| Untracked clutter | screenshots, scratch folders | deletable if truly transient |
| Gitignore gap | a pattern that keeps coming back and isn't ignored (`git check-ignore -v <path>`) | propose a line for `.gitignore` |
| Tracked file | anything in `git ls-files` | never touched |

If something looks like a journal, an export or a backup, don't open it. Name it, and leave it to the user.

## 2. Clean

1. Show the full list with sizes and get explicit approval.
2. Confirm that each target isn't tracked: `git ls-files --error-unmatch <path>` has to fail.
3. Delete each one by its complete, literal path. No variables, no patterns, and never `git clean`.
4. Before deleting `build/`, make sure that no app is running from it.
5. Run `git status --short` again and report that nothing tracked has changed.

## 3. Git

1. Stop on a detached HEAD or a Git operation in progress.
2. List the local branches that are merged into `origin/main`, without `main`, the current branch, and any that is checked out in a worktree.
3. After approval, delete them with `git branch -d`. Never use `-D`. Leave the branches on GitHub alone unless the user names them.
4. For worktrees, flag those whose folder is missing or whose branch is merged. After approval, use `git worktree remove <path>`, without `--force`. A worktree that isn't clean stays.

## 4. Docs

Makes the facts in `README.md` and other front-facing Markdown match the repository: commands, paths, package table, versions, and what the specs in `openspec/specs/` say.

1. The working tree has to be clean. Fetch, and create `chore/<topic>-<n>` from `origin/main`, with `docs-refresh` as the default topic and the next free number.
2. Correct what is wrong, and leave the tone and structure alone. Check each statement against the code before changing it. Some tests read the README: `test/dependencies_test.dart` compares the package table, and `test/release_test.dart` the required checks.
3. Don't tick anything in `docs/MVP_PLAN.md`, and don't change specs. Those have their own skills.
4. Run [the required checks](../../../README.md#run-the-required-checks) that apply, and commit only those files, as `docs: ...`.
5. Push or open a PR only if asked, with [`make-pr`](../make-pr/SKILL.md). The repository is public, so nothing about the user, their devices, or their journal belongs in it.

## Report

Finish with what was scanned, what was changed, what was skipped and why, and the name of the chore branch, if there is one. When unsure what something is, leave it and mark it "needs a look".
