# One-time setup per clone. Never creates or writes keys.
Set-Location (Join-Path $PSScriptRoot '..')
git config core.hooksPath .githooks
if ($LASTEXITCODE -eq 0) { Write-Output 'ok: git hooks enabled' }
if (Test-Path env.json) { Write-Output 'ok: env.json' }
else { Write-Output 'note: env.json missing (copy env.example.json and fill it in; needed to run the app and E2E)' }
if (Get-Command flutter -ErrorAction SilentlyContinue) {
  flutter pub get
  exit $LASTEXITCODE
}
Write-Output 'error: flutter is not in PATH (CI uses 3.38.5)'
exit 1
