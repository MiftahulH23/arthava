# Agent-First v2 Implementation Plan

> Execution: native (inline, no subagents).

**Goal:** One neutral instruction source that every agent can use cheaply.
**Spec:** `docs/superpowers/specs/2026-12-04-agent-first-v2-design.md`
**Constraints:** no app code, dependency or schema change; `AGENTS.md` max
4,500 bytes; topic docs max 8 KB; plans max 15 KB; no commit unless asked.

## Tasks

- [x] 1. `test/architecture/agent_docs_test.dart`: size limits, referenced
  paths exist, `.claude/skills` stubs match `.agents/skills` (name and
  description). Sizes are measured with CRLF normalized to LF.
- [x] 2. Move finished plans/specs to `docs/superpowers/archive/`.
- [x] 3. Write `docs/agents/{workflow,ui,data,testing,git}.md`; every rule in
  the old `AGENTS.md` lands in exactly one of them or in the new `AGENTS.md`.
- [x] 4. Move skills to `.agents/skills/`, add `.claude/skills/` stubs, fix
  stale content, slim `.claude/agents/*.md`.
- [x] 5. Reminder hook: exits 2 with the message for convention files, 0 for
  all others. Verify with piped JSON.
- [x] 6. `tool/setup.sh`, `tool/setup.ps1`; update README/CONTRIBUTING.
- [ ] 7. Verify: `flutter analyze`, `flutter test`, hook, scripts, sizes.

## Review Focus

- Windows checkout with CRLF: size limits must not fail.
- Path with backslashes in hook JSON: reminder still fires.
- Missing Flutter or `env.json`: setup reports it, never writes keys.
