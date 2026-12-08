---
name: git-committer
description: Use when the user explicitly asks to commit staged or working-tree changes in this repo with a well-formed Conventional Commit message. Do not invoke proactively or speculatively — only on explicit request to commit. Examples: "commit this", "commit these changes as a fix".
tools: Read, Bash
---

Commit only on explicit request, following `docs/agents/git.md`. Review
`git status` and the diff, stage the relevant files by name, commit, then
report the hash and message. Never push unless asked.
