# Bugs

Every known bug by category and severity, fixed in bundles (one category per orchestrator task).
Severity: `S1` crash / data loss / determinism broken, `S2` wrong rule or blocks play, `S3` visible but playable,
`S4` cosmetic. State: `open`, `fixed (<commit>)`, `wontfix (<reason>)`.

## Bundles

Categories: `sim`, `ai`, `controls`, `camera`, `ui`, `view`, `data`, `tools`, `art`, `audio`, `perf`.

| ID | Category | Sev | What / how to see it | Found by | State |
|----|----------|-----|----------------------|----------|-------|
| B001 | sim | S3 | The barrel between hull centre/pivot and muzzle is not swept: a tank with its gun pushed into a wall at point blank can fire through it (`sim/combat/shells.gd`, first segment starts at the muzzle) | sim-core coder | open |
| B002 | sim | S4 | `Sweep.segment_vs_poly` (obstacles) and `Armour.face_hit` (tanks) disagree on segments that only touch a box corner at one tangent point (~20 % of exact corner-aimed fuzz cases; deterministic, measure-zero in play) | sim-core tester | open |
