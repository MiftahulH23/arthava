# Testing

```
flutter analyze --no-fatal-infos   # no errors or warnings
flutter test test/path_test.dart   # while working
flutter test                       # once, before reporting done
```

- Tests mirror `lib/`. Write the failing test first for logic and bug fixes.
- Screens: `pumpApp` (`test/helpers/pump_app.dart`) with fake notifiers whose
  `build()` returns fixed state. No network calls.
- Font download errors are handled in `test/flutter_test_config.dart`; no
  per-test workarounds.
- `test/conventions_test.dart` and `test/architecture/` enforce colors, fonts,
  modals and agent docs. Fix the cause, don't loosen the test.
- Don't change `lib/` just to make a test pass unless it found a real bug;
  say so when it did.

## E2E (real Supabase, test account)

Required for every change to the backend features it covers, before merge.
Credentials only through env vars; temporary data is cleaned up. Tests skip
without credentials, and a skip is not a pass.

```
E2E_EMAIL=… E2E_PASSWORD=… flutter test test/e2e/
E2E_EMAIL=… E2E_PASSWORD=… dart run tool/e2e/debt_rpc_e2e.dart
```

## Visual check

UI changes are checked with the `run-and-screenshot` skill. If you couldn't
see the rendered result, say so.
