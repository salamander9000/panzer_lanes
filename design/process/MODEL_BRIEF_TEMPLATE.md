# Model brief templates

Ready-to-fill orchestrator briefs for model work. General shape: [BRIEF_TEMPLATE.md](BRIEF_TEMPLATE.md). How a model
is built: [MODEL_GUIDE.md](MODEL_GUIDE.md); textures: [TEXTURE_GUIDE.md](TEXTURE_GUIDE.md); critic rounds:
[CRITIC_GUIDE.md](CRITIC_GUIDE.md). Fill every `<...>`; write "none" where it applies.

## A. Build tank X with variants Y (architect -> orchestrator)

```markdown
## Goal
Build `<id>` (<full name>, <nation>, tier <n>, role <role>) and its variants <ids> as a reference-driven model
(ADR 0017), wired into the game through data/view/models.json, ready for David's look approval.
Roadmap item: design/ROADMAP.md "5.1" (or "<item>").

## Worktree
tools/worktree.sh new model-<id>. All children work there.

## Context (read these)
- AGENTS.md, design/process/WORKFLOW.md, DEFINITION_OF_DONE.md
- design/process/MODEL_GUIDE.md (pipeline, round-1 rules, measurements, budgets, reuse), TEXTURE_GUIDE.md,
  CRITIC_GUIDE.md
- ADRs 0010, 0017 (+ designed parts amendment), 0030 (hit box insets), 0039 (baked textures)
- design/specs/art_style.md "As built"; data/README.md (`shape`, `model` keys); data/tanks/<id>.json
- Closest existing model to copy from: design/models/<parent>/README.md, assets/source/tanks/build_<parent>.py

## Ids and data
- Model id = the tank data file id: data/tanks/<nation>/<id>.json (roster family: data/rosters/<nation>.json "<family>").
  If the family has no tank file with `configurations` yet, say who writes it; until then the modeller checks
  against `data_proposal.tank` with `check_variants --proposal`.
- Configurations with a visible model change: <config -> gun / kit>; with no model change: <configs, or "none">.
  One gun and no kits: no `_variants.glb` needed.

## Real vs designed
- Real (from drawings / photos, no invented parts): <hull, turret, gun(s), running gear, the real variants>;
  the sub-variant / production period to model: <e.g. late, steel road wheels>
- Designed by the game (never existed; small, plausible, labelled in the README): <fits / conversions, or "none">
- Variants and how they must read apart at far zoom: <variant -> visible difference (gun length, muzzle brake,
  skirts, mantlet ...)>

## Files and boundaries
- Modeller may edit: assets/source/tanks/ (new build_<id>.py, specs/<id>.json + specs/<id>_variants.json,
  bake/<id>.json), assets/models/tanks/<id>.glb + <id>_variants.glb, design/models/<id>/, CREDITS.md
- data/: the modeller only reports the measured `shape` / `model` numbers (MODEL_GUIDE section 3) and the
  data/view/models.json entry; the orchestrator (or a coder) applies them to data/tanks/<nation>/<id>.json and
  models.json (rows for <ids> only)
- Must not touch: other tanks' builders and glbs, sim/, game/ (unless a hookup gap is found: report it), addons/
- Busy elsewhere: <parallel tasks and their files>. Live Blender: one modeller or artist at a time (shared with hotf);
  headless GPU renders and bakes: [TEXTURE_GUIDE "GPU lock"](TEXTURE_GUIDE.md#gpu-lock-bakes-and-previews).

## Rounds
- Modeller round 1 + <1> fix round. Critic: a NEW `critic` session per round, including the last one before David
  (CRITIC_GUIDE.md section 4).
- Fix-now findings go back to the same modeller session; taste findings and reversals of an earlier critic go to David.
- Stop at "ready for David" or when the rounds are used up; the rest becomes design/BUGS.md rows.

## Expected result
- glb(s) within the budget in MODEL_GUIDE.md "Budgets"; check_variants (--data) / check_weathering / check_textures
  green; texture baked (TEXTURE_GUIDE; the baked look is approved for rollout, A25); in-game shot at default and far
  zoom. "Ready" = the critic's verdict rules (CRITIC_GUIDE section 5).
- Skip MODEL_GUIDE section 7 (wave units / structures) for a tank.
- Measurements table (MODEL_GUIDE.md "Measurements") filled in the model README; data `shape` matches.

## Verification
- Level: Smoke + the model checks above; budget ~<3-5> h. One fix round; leftovers to BUGS.md.

## Commit
On task/model-<id>, explicit paths only (glbs are LFS). Finish as in WORKFLOW "Worktree per task", then
`godot --headless --path /data/panzer_lanes --import`.

## Docs to update (same commit)
design/models/<id>/README.md (references + licences, rounds, findings, measurements, leftovers); CREDITS.md;
art_style.md "As built" only if the recipe changed; ROADMAP 5.1; STATUS; APPROVALS pending row with the renders in
/data/panzer_lanes/review/models_<id>_<YYYY-MM-DD>/ (numbered) + review/README.md row; BUGS rows.

## Return
Commits; rounds run and each critic verdict; measurements vs data; budgets (tris, textures); open taste questions
for David with render paths; BUGS rows filed.
```

## B. Roll a look out to tanks Z (a recipe David approved on one tank)

```markdown
## Goal
Apply the approved <look / recipe> (APPROVALS <Annn>, ADR <nnnn>) to <ids>, unchanged in style, so all tanks match.
Roadmap item: design/ROADMAP.md "<item>".

## Worktree
tools/worktree.sh new <look>-rollout. All children work there.

## Context (read these)
- AGENTS.md, WORKFLOW.md, MODEL_GUIDE.md, TEXTURE_GUIDE.md (if a texture look), CRITIC_GUIDE.md
- The approval and its evidence: design/APPROVALS.md <Annn>, review/<folder>/; the recipe in art_style.md "As built"
- Per-tank READMEs of <ids> (their earlier findings and known leftovers)

## Files and boundaries
- May edit: <per-tank configs / builders of the listed ids>, their glbs, data/view/models.json rows, design/models/<ids>/
- Must not touch: the approved reference tank(s) <ids> unless the recipe changes; sim/, game/, addons/
- Recipe changes that would alter the approved look: stop and report options (David decides).

## Rules
- Same recipe, per-tank parameters only (paint tone per nation, camo, markings, band height per hull).
- Batch the tanks (one Blender / GPU job at a time); the modeller (geometry) or artist (textures) runs them, never both
  at once on Blender.

## Verification
- Per tank: the checks in MODEL_GUIDE.md / TEXTURE_GUIDE.md, one lineup sheet of all <ids> at one scale and one
  game-camera sheet (default + far).
- One `critic` session for the whole batch (the look is already approved); one fix round.
- Budget ~<2-4> h.

## Commit / Docs / Return
As template A; APPROVALS row only if David must look again (else "info only" in STATUS).
```
