# 0067. Garage-only `gx_*` game-design models fill the T1-T3 garage slots

- Status: Accepted (David authorised the production on 2026-12-15; review in [APPROVALS](../APPROVALS.md) A65)
- Decided by: orchestrator (asset layout), David (that the missing T1-T3 visuals, early heavies included, are built)
- Amends [0065](0065-modular-visual-progression.md) ("the hull roster is a proposal, not approval to produce new vehicles"
  is lifted for the T1-T3 garage slots); builds on [0017](0017-reference-driven-tank-models.md) (designed parts) and
  [0066](0066-garage-visual-joins.md) (joins).

## Context

22 T1-T3 slots of the [modular garage](../specs/modular_garage.md) showed placeholders: repeated meshes, Tiger proxies and a
flat wedge for nine casemates. David asked for original cosmetic art for all of them, without match, sim or roster changes and
without touching the garage builder or the existing models.

## Decision

- Every new piece is a **garage-only model id `gx_<name>`** with the normal base-glb node contract (`Hull` > `Turret` > `Gun` >
  `Muzzle`, tracks, wheels) in `assets/models/tanks/gx_*.glb`, its own baked textures in `assets/textures/tanks/gx_*/` and a builder
  spec in `assets/source/tanks/specs/gx_*.json`, built with the existing builders (two thin garage-only modules,
  `build_gx_heavy.py`, `build_gx_uk_casemate.py`, wrap them without changing shared output). Extra guns are `Gun_*` parts of a
  `gx_*_variants.glb`. A casemate is a whole `gx_*_cm` model (its `Turret` is the fixed superstructure), so the garage's existing
  `{hull, turret}` casemate entry needs no code change. No existing model, texture or spec changed.
- The designs are **stylised fictional, period-inspired game art**, not replicas: generic names ending "(game design)" in
  `data/view/garage_playground.json` (tested), no real designations or specs for the fictional parts. Allied pieces are baked
  directly in the unified olive (no `allied_paint.ids` entry).
- No `data/tanks` file and no match use: the sim and the match never load `gx_*`. Kits for them are built into the meshes.
- T4-T5 stay placeholders (deferred).

## Consequences

- About 15 extra models to maintain; they copy their host specs, so a host model change does not propagate automatically.
- `assets/source/tanks/check_textures.gd` still expects a variants glb and a data file; the modellers ran a scratch copy
  (backlog row in [BUGS](../BUGS.md)).
