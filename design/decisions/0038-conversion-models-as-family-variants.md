# 0038. Conversion models ship as variant parts of their family's glb
- Status: Accepted
- Date: 2026-12-01
- Decided by: orchestrator (models-t2 task)
- Area: art
- Builds on: [ADR 0025](0025-model-variants-parts-glb.md), [ADR 0026](0026-roster-families-configurations.md),
  [ADR 0037](0037-casemate-model-gun-mount-as-turret.md)

## Context
Tier 2 has three conversions inside existing families: Jagdpanzer IV and Brummbär (casemates on the Pz IV chassis)
and the M10 (open turret on the Sherman chassis). They keep the family's running gear and tracks but have their own
upper hull, turret or gun mount and gun (B065). Two ways to deliver them: a separate glb per configuration (named by
the configuration's `model` key), or `Hull_` + `Turret_` variant parts in the family's `<id>_variants.glb`.

The view picks one scene per tank id (`data/view/models.json`) and already swaps `Hull_<model.hull>` and
`Turret_<model.turret>` from the variants glb (ADR 0025); `TankView.config_needs_greybox` already lets a casemate or
hull-shape configuration draw a model once it names its own `model.hull`. A separate glb per configuration would need
a new scene lookup in the view.

## Decision
- A conversion is a variant set in the family's variants glb: `Hull_<config id>` (the whole upper hull incl. casemate),
  `Turret_<config id>` (the turret; on a casemate the gun mount, ADR 0037) and its guns; the configuration's data gets
  `"model": {"hull": "<config id>", "turret": "<config id>"}`. The base glb stays unchanged.
- A gun id the base turret already uses (Jagdpanzer IV: `kwk40_l48`) gets a second part posed for the variant:
  `Gun_<gun id>_<turret variant>` with extras `turret` = the variant. `VariantAssembly` and `check_variants.gd` take the
  gun part posed for the turret in use first, then `Gun_<gun id>`, then the closest barrel (as before).
- `check_variants.gd` checks a configuration with `casemate: true` in casemate mode (muzzle from the hull centre) even
  when its family has a turret.

## Amendment 2026-12-22 (orchestrator, opus56-panther task)
When a family's base tank gets a new model and its conversion is not rebuilt on it, the former files are renamed to the
conversion's id and stay whole: the Jagdpanther now draws `jagdpanther.glb` + `jagdpanther_variants.glb` (the former Panther
family, meshes byte-identical), the Panther its own new `panther.glb`. The part names inside stay as above. Cost: one more
2048 atlas (16 MB VRAM) until the Jagdpanther is rebuilt on the new hull, which David has not asked for.

## Consequences
No new scene lookup; conversions get kits through the same `for` = hull variant rule. The family's variants glb grows
(one extra hull, mount and gun per conversion). The sim's hit box still comes from the configuration's `shape`.
