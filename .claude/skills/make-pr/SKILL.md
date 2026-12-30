---
name: make-pr
description: Verify the current Privatium branch and open or reuse its GitHub pull request into main. Use when asked to make, create, or open a PR, not just to draft the PR description.
---

# Make PR

1. Require a clean worktree on the intended feature branch (not `main` or a detached HEAD). Verify that `origin` fetch and push URLs point to the intended Privatium repository. Fetch `origin`, inspect `origin/main...HEAD`, and stop if there are no commits to propose or if unrelated changes would be published. Don't commit pending edits or rewrite the branch to prepare the PR.
2. Check for a matching open PR using `gh pr list --repo <owner/repo> --base main --head <branch> --state open --json url,headRefOid,headRepository`. Verify its head repository and return its URL rather than opening a duplicate. If it doesn't contain the local commits, report that fact and ask before publishing an update.
3. Run every command in [the README's required checks](../../../README.md#run-the-required-checks), including the macOS build and `tool/check_identity.sh` after a change to the native projects. If an OpenSpec change is part of the diff, also run `openspec validate --all --strict`. For a diff that doesn't touch the app, tests or tooling, check the diff and links instead. Record checks run and any gaps. Stop on failing checks or missing prerequisites for an applicable check.
4. Draft a title and body from the verified commits. Say what changes for whoever uses the app, then list the checks with their results, and what wasn't tried. Use `Closes #<number>` only for an issue fully addressed by the PR, and `For #<number>` otherwise. Add **Needs a device check** only for what an emulator or a debug build on the Mac can't show, with short steps.
5. The repository is public. Before anything is pushed or posted, read the commits, messages, title and body as a stranger would: no secrets, and nothing about the user, their devices, or their journal.
6. An explicit request to open the PR authorizes the normal push needed to create it; a request to preview or draft it does not. Before pushing, recheck the branch, checked SHA, clean worktree, and target. Reject mirror remotes and accept only an unset upstream or `origin/<branch>` matching the local branch. Push to the explicit feature ref with `git push --no-follow-tags -u origin HEAD:refs/heads/<branch>` (omit `-u` if already tracking). If rejected, stop; never force-push.
7. Use `gh pr create --repo <owner/repo> --base main --head <branch> --title <title> --body-file <file>` to open a ready-for-review PR. If creation fails after pushing, check for the same PR before retrying. Report the URL, head SHA, and verification results. Do not merge or enable auto-merge.
