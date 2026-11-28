# Orchestrator brief template

Subagents start with empty context. Copy this, fill every section ("none" where it applies).

```markdown
## Goal
<One paragraph: what David gets when this is done. Roadmap item: design/ROADMAP.md "<item>".>

## Worktree
<tools/worktree.sh new <task> | use /data/worktrees/pl-<task>/ | /data/panzer_lanes (doc-only)>. All children work there.

## Context (read these)
- AGENTS.md, design/process/WORKFLOW.md, design/process/DEFINITION_OF_DONE.md
- Specs: design/specs/<...>.md   ADRs: design/decisions/<NNNN-...>.md   GDD: design/GDD.md "<section>"
- data/README.md; relevant code: <paths>

## Files and boundaries
- May edit: <folders/files>
- Must not touch: <folders/files> (addons/; <other agent> is busy in <path>)
- Expected new files: <paths>

## Rules that apply
- sim/ deterministic (seeded RNG, fixed tick, no nodes/clock); rules only in sim/; numbers only in data/ with
  source/estimated; a GUT test per new rule.
- <Feature-specific rules from the spec/ADRs.>
- Stop and report options if <choices that would change how the game plays or looks>.

## Expected behaviour
<What the player sees; what the sim does; edge cases.>

## Verification
- Level: <Smoke | Feature check | Full>, budget <~10 min | ~20 min | as needed>. One fix round; leftovers to BUGS.md.
- <the sanity check: e.g. tools/batch.sh duel --runs 5, metric X in range; or scene boots + 1 screenshot>

## Commit
- <commit / don't commit>. On task/<task>, explicit paths only. Finish as in WORKFLOW "Worktree per task".

## Docs to update (same commit as the code)
- Spec "As built"; GDD if a player-facing rule changed; ADR if a decision was taken; ROADMAP; STATUS; APPROVALS
  (pending row with paths) if David must look; BUGS rows.

## Return
Commits with hashes; verification verdicts; assumptions; open questions; what David should play or look at.
```
