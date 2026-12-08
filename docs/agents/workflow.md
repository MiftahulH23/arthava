# Workflow

## Sizing

| Size | Examples | Flow |
|---|---|---|
| Small | text, color, clear bug | test → change → verify; no spec or plan |
| Medium | one screen or provider | short design approved in chat, build inline |
| Large | many screens, new feature area | spec + plan + review |

Money, schema, RLS and auth changes are always Large. If work grows, stop,
say so and move up a size. A request to build something is not approval of
an unseen design for Medium and Large work.

## Superpowers

When installed, invoke the matching skill; the sizing above decides how much
of it to run. User instructions and this repo override the skills.

| Moment | Skill |
|---|---|
| New behavior (Medium, Large) | `brainstorming` + `arthava-feature-spec` |
| Bug or failing test | `systematic-debugging` |
| Any code with logic | `test-driven-development` |
| Large, after the spec is approved | `writing-plans` |
| Executing a plan | `executing-plans` (inline) by default |
| Before saying "done" | `verification-before-completion` |

Use `subagent-driven-development` only when the user chooses it.

Without the plugin, follow the same steps by hand: understand, agree on a
design, failing test, smallest change, verify, review.

### Install (once per machine and tool)

Superpowers isn't vendored here. Source and current instructions:
https://github.com/obra/superpowers. Install it from the plugin marketplace
of your tool; don't install two copies, they both cost context.

## Specs and plans

- Specs: `docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md`, in Bahasa
  Indonesia. Plans: `docs/superpowers/plans/YYYY-MM-DD-<topic>.md`.
- A plan is at most 15 KB (CI checks). It holds decisions, files, interfaces
  and acceptance tests, not full code. Exact SQL and fixed copy are fine.
- Split the plan if it doesn't fit.
- When the work is merged, move both to `docs/superpowers/archive/`. Archived
  documents are history; they may contradict the current code.

## Token habits

- Pass a subagent file paths and the decision it needs, not pasted files.
- Run the narrowest test while working, the full suite once at the end.
- On a long task, start a fresh session between plan tasks. The plan's
  checkboxes carry the state.
