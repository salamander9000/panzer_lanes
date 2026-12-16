# 0071. Tier 4 of the modular garage: ten garage-only `gx_*4` game-design models

- Status: Accepted (David approved the T4 production and its themes on 2026-12-16; look review in [APPROVALS](../APPROVALS.md) A69)
- Decided by: David (that T4 is built, the six vehicle themes, the casemate themes), orchestrator (asset split, ids, names, tests)
- Extends [0067](0067-garage-only-game-design-models.md) (the `gx_*` asset contract) from T1-T3 to T4; joins per
  [0066](0066-garage-visual-joins.md); designed parts per [0017](0017-reference-driven-tank-models.md).

## Context

After T1-T3 (A65) the 26 T4 slots of the [modular garage](../specs/modular_garage.md) (per faction 3 hulls, 3 turrets, 5 gun families,
2 casemates) still showed repeated T3 meshes and the flat wedge proxy. David approved building them as original game art with fixed
themes: Axis light a fictional compact "Luchs II", medium E 50-inspired, heavy Tiger II-inspired; Allies light Walker Bulldog-inspired,
medium Centurion-inspired, heavy T29-inspired; casemates Axis medium a fictional casemate on the E 50-style hull, Axis heavy
Jagdtiger-inspired, Allies fictional derivatives of the Centurion-style and T29-style hulls. T5 stays deferred.

## Decision

- **One model per faction and family** (`gx_ax_light4`, `gx_ax_medium4`, `gx_ax_heavy4`, `gx_al_light4`, `gx_al_medium4`,
  `gx_al_heavy4`): its `Hull`, `Turret` and `Gun` fill the hull, turret and gun slot of that family at T4. The T4 autocannon is a `Gun_*`
  part of the light model's variants glb, the T4 howitzer of the heavy model's. Casemates are whole `<model>_cm` models on the
  family's own T4 hull. Same contract as ADR 0067 (base-glb node contract, own baked textures, builder spec + bake config per id,
  garage-only, no `data/tanks` file, no match use). New thin builder modules only where a part type was missing
  (`build_gx_t4_axis_light.py`, `build_gx_t4_axis_medium.py`, `build_gx_t4_axis_heavy.py`, `build_gx_t4_allied_medium.py`); no shared builder changed.
- **Axis camo on long hulls**: the shared box projection clamps outside the palette's 6.4 x 4.8 m camo slot (streaks on hulls over ~6.4 m).
  The Axis T4 modules fold the projection back into the slot (mirror), cut the camo faces at the fold planes, place the folds near
  nose / tail / plate edges and use `camo_scale` 1.3, so the patches match tiger1 / panther (along / across UV per metre ~1.0).
- **Themes are silhouette inspiration only.** Names are generic fictional labels ending "(game design)" ("Luchs II", "Standard medium",
  "Fortress heavy", "Ranger light", "Vanguard medium", "Bastion heavy", "Heavy autocannon", ...); no real designations, calibres or
  construction details in names, data, specs or docs.
- **Distinct from T3, tested**: [test_garage_art_complete](../../tests/unit/test_garage_art_complete.gd) rejects a T4 entry that is a
  recolour / rename / scaled copy of another tier or of the other faction's entry (same Mesh, or triangle count within 10 % AND the
  size-normalised AABB proportions, each axis / the longest axis, within 3 % on every axis: a uniformly scaled copy keeps both; a casemate pair
  needs one of its hull or superstructure to differ); the completed tiers are one constant
  (`tests/unit/garage_tiers.gd` `COMPLETE_MAX_TIER` = 4). Every T4 piece is covered by the GarageFit seam test against every compatible
  T0-T4 part, without relaxing its limits.
- Allied T4 pieces are baked directly in the unified olive (not in `allied_paint.ids`), like the Allied T1-T3 `gx_*` models.

## Consequences

- Ten more garage-only models to maintain (about 25 with T1-T3); they copy shared builder parts, so a builder change does not reach them
  automatically.
- T5 is the only placeholder tier left (stand-ins and the wedge proxy).
- The camo folds still leave mirror-symmetric motifs on long Axis flanks in garage side views (B433).
