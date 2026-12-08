#!/bin/sh
# One-time setup per clone. Never creates or writes keys.
cd "$(dirname "$0")/.." || exit 1
git config core.hooksPath .githooks && echo "ok: git hooks enabled"
status=0
[ -f env.json ] && echo "ok: env.json" ||
  echo "note: env.json missing (copy env.example.json and fill it in; needed to run the app and E2E)"
if command -v flutter >/dev/null 2>&1; then
  flutter pub get || status=1
else
  echo "error: flutter is not in PATH (CI uses 3.38.5)" >&2
  status=1
fi
exit $status
