# 0013. Lean process: worktree per task, verification levels; public repo licence rules
- Status: Accepted
- Date: 2026-11-28
- Decided by: architect
- Area: process

## Context
hotf's process works but grew heavy. This project is smaller and its repo is public.

## Decision
- Same team model as hotf (architect, orchestrators, coder, tester, reviewer, playtester, historian, balancer, artist).
- Worktree per task, verification levels (Smoke default), one fix round, bugs in `design/BUGS.md`.
- Fewer docs: GDD, specs, ADRs, STATUS, ROADMAP, BUGS, APPROVALS, QUESTIONS, IDEAS.
- **Public repo**: only CC0 / CC BY assets and our own work, credited in `CREDITS.md`; nothing from
  `/data/art/archive/` (e.g. the unlicensed WW2 audio archive) is ever committed.

## Alternatives
- Copy hotf's full process: more paperwork than this project needs.

## Consequences
- [process/WORKFLOW.md](../process/WORKFLOW.md) is the one place for the rules.
