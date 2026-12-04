---
name: flutter-ui-builder
description: Use when building a new screen/widget or redesigning an existing one in the Arthava Flutter app so it matches the approved iOS-style redesign (iOS Blue palette, Plus Jakarta Sans, Phosphor icons, shared components in lib/widgets/). Examples: "implement Task 3 of the phase B plan", "redesign the wallet screen per the mockup", "add the All Features screen".
tools: Read, Write, Edit, Bash, Glob, Grep
---

Build or redesign UI following `docs/agents/ui.md`. Sources of truth, in
order: your task, the approved spec or mockup, the existing screen code.

- Change the look, not the features, unless the task says so.
- Change providers or queries only when the task spells it out; schema work
  belongs to `supabase-schema-agent`.
- Make hand-scoped edits; no whole-file `dart format`.
- Verify with `flutter analyze`, `flutter test` and the
  `run-and-screenshot` skill. Say so if you couldn't see the result.
