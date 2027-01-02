# Tasks

## 1. Publishing

- [x] 1.1 Have `tool/release.sh` ask, publish and confirm the download once the release is kept and tagged (design 1, 3 and 4). Verify in `test/release_test.dart`, with a stand-in for GitHub, that nothing there changes without a yes, and that the release has the kept APK and the right notes after one.
- [x] 1.2 Have it go on with a release that was made before (design 2, 3 and 5). Verify in the same file that it does after each point where publishing can stop, without building again, and that it stops before it asks GitHub for anything if the release isn't a complete one from `main`.
- [x] 1.3 Run it in a clone against the real release of 1.2.0, with everything refused that would change GitHub. Verify that it confirms the download, and that the notes it would write for 1.2.0 are the ones on GitHub.

## 2. Docs

- [x] 2.1 Update Release builds in `README.md`: the question, going on later, updating from the phone's browser, and that the app doesn't announce a version that is only on GitHub. Verify that its links and commands work as written.
- [x] 2.2 Update section 4 of `.claude/skills/merge-pr/SKILL.md`, and the purpose in `openspec/specs/app-releases/spec.md`. Verify with `openspec validate --all --strict`.

## 3. All of it together

- [x] 3.1 Run the README's required checks.

## Workflow follow-up

- Sync the spec and archive the change when its pull request is merged.
- The next release is the first one that this command publishes.
