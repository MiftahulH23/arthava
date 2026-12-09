# Data

## Models, providers, services

- `lib/models/<name>_model.dart`: plain class, own `fromJson` with exact
  snake_case columns. No shared base class; check each model's keys.
- `lib/providers/<feature>_provider.dart`: Riverpod 2
  `NotifierProvider.autoDispose`. Providers own the Supabase queries.
- `Notifier.build()` must not touch `state` synchronously (it throws
  `uninitialized provider`). Defer the first fetch with `Future.microtask`.
- Refresh with `ref.invalidate(...)`, never by changing a `ValueKey`.
- Keep parallel fetches parallel (`Future.wait`). Handle query errors.
- Supabase returns at most 1000 rows per request, silently. Reads that can
  exceed that (transactions over a range) use `fetchAllPages`
  (`lib/services/supabase_paging.dart`), ordered by `date` then `id`, with the
  query rebuilt inside the page closure. A fetch that can be re-triggered while
  in flight ignores stale results (see `_fetchGen` in `stats_provider`).
- `lib/services/`: thin API wrappers, plus data/money logic pulled out so E2E
  can call it.

## Keys

Supabase URL, anon key and Gemini key come from `env.json` through
`lib/core/env.dart`. `env.example.json` shows the shape. Never commit a key;
never put `service_role` in the app.

## Schema and migrations

- `docs/database/schema.md` is the reference. The anon key can't read the
  schema; if a column is missing there, ask for a fresh export, don't guess.
- Never edit a merged migration. Add an idempotent
  `supabase/migrations/<YYYYMMDDHHMM>_<name>.sql`. The baseline is
  `supabase/migrations/202610100000_baseline.sql`; `supabase/archive/` is
  history.
- Every table needs RLS scoped to `auth.uid()`.
- Applying a migration changes the live database: get the user's approval
  first. The maintainer may have the git-ignored helper
  `.superpowers/sdd/tools/supa_sql.sh` (token outside the repo); otherwise
  the user pastes the SQL into the Supabase SQL Editor.
- Dart that depends on new SQL isn't merged until it is applied. Update
  models and `docs/database/schema.md` in the same change.

## Money

- Balance changes use atomic RPCs following `wallet_add` in the baseline.
  Never read a balance in the app and write it back.
- Multi-step writes (balance + transaction + related row) are one Postgres
  function: `security invoker`, checks `auth.uid()`, called with `rpc`.
- Money moves that aren't real income/expense carry a tag in `note`
  (`[SAVING_ID:x]`, `[DEBT_ID:x]`) and are excluded from totals everywhere.
  For a new tag, grep `SAVING_ID` and see `lib/core/transaction_tags.dart`.
- Run the E2E for the touched feature (`docs/agents/testing.md`).
