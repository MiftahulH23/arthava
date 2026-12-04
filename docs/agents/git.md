# Git

- Commit, push or open a PR only when the user asks. `main` is protected:
  branch first (`feat/…`, `fix/…`, `docs/…`); only the maintainer merges.
- Stage files by name after checking for secrets; no `git add -A`.
- Conventional Commits, enforced by `.githooks/commit-msg`:
  `type(scope): summary`, types `feat fix chore docs refactor test style perf
  build ci`, scope lowercase without commas, summary under 72 characters.
  Add a body only when the why isn't obvious.
- Add an attribution trailer only if your session gives one.
- New commits only; no `--amend` unless asked, never `--no-verify`.
- Hook setup per clone: `git config core.hooksPath .githooks` (done by
  `tool/setup.sh` and `tool/setup.ps1`).
- CI (`.github/workflows/ci.yml`) runs analyze and test on every PR.
- `flutter run` may rewrite platform plugin registrants. Check the diff and
  restore them only if line endings are all that changed.
