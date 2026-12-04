# AGENTS.md — Arthava

Canonical instructions for every coding agent. Keep this file a short map:
put detail in `docs/agents/`, and read only the topic your task needs.

Arthava is a personal finance app: Flutter + Riverpod 2 + Supabase, with
Gemini for AI features. UI text is Bahasa Indonesia (`id_ID`, Rupiah).

## Read on demand

| Task touches | Read |
|---|---|
| Any non-trivial task, specs, plans | `docs/agents/workflow.md` |
| Screens, widgets, theme, modals | `docs/agents/ui.md` |
| Models, providers, Supabase, money | `docs/agents/data.md` |
| Tests, E2E, visual checks | `docs/agents/testing.md` |
| Commits, branches, PRs | `docs/agents/git.md` |
| Table columns | `docs/database/schema.md` (grep the table) |

Skills: `.agents/skills/` (`add-feature`, `arthava-feature-spec`,
`run-and-screenshot`, `supabase-schema-change`). If your tool doesn't
discover them, open the matching `SKILL.md`.

## Map

- `lib/main.dart`: entry point and initial route
- `lib/core/`: colors, env, formatters, money rules
- `lib/models/`: one data class per table, own `fromJson`
- `lib/providers/`: Riverpod state and Supabase queries, one per feature
- `lib/screens/<feature>/`: screens; `lib/widgets/`: shared UI
- `lib/services/`: external APIs and testable data/money logic
- `test/` mirrors `lib/`; `test/e2e/` hits the real backend
- `supabase/migrations/`: SQL

## Workflow

Use Superpowers when available. This repo's sizing overrides its defaults:

- **Small** (text, color, clear bug): test → change → verify. No spec or plan.
- **Medium** (one screen/provider): short design approved, build inline.
- **Large** (schema, RLS, auth, money, many screens): spec + plan + review.

Money, schema, RLS and auth are always Large.

## Save tokens

- Grep first, then read the lines you need.
- Don't read `docs/superpowers/archive/`, `docs/design/` (a 69 KB mockup) or
  generated platform folders unless the task needs them.
- Subagents only for Large work or a review. Keep reports short.
- Filter long command output. Don't reread unchanged files.

## Hard rules

- Never commit keys or `env.json`; never use `service_role` in the app.
- Balances change through atomic RPCs, never read-then-write.
- Shared widgets, `AppColors` and `AppTextStyles` only; no raw modals.
- No whole-file `dart format`. Keep diffs proportional.
- `Notifier.build()` must not touch `state` synchronously.
- Check `mounted` after every `await` before `context`, `ref`, `setState`.
- Ask before adding or swapping a dependency. Agree on a mockup before a
  visual redesign.
- Commit, push or open PRs only when the user asks. Never bypass hooks.
- Changing a documented convention? Update its doc in the same change.
- No "done" without fresh verification output. Say what you couldn't run.

## Commands

```
flutter pub get
flutter analyze --no-fatal-infos
flutter test [path]
flutter run -d chrome --dart-define-from-file=env.json
```

First time on a machine: `tool/setup.sh` or `tool/setup.ps1`.
