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
| B003 | controls | S2 | No control after pause-menu Restart / Back to start / reverse-steer toggle (player controller stayed disabled) | duel-view playtester + reviewer | fixed (edba5a7) |
| B004 | camera | S3 | Look-ahead fed back on itself with the cursor in a corner (+RMB) and pushed the own tank off screen; now screen-space look-ahead with a safe margin, not re-playtested | duel-view playtester | fixed (edba5a7), check in A2 |
| B005 | camera | S4 | Third-person test camera: own hull fills the lower screen and looks detached from the turret (tune `camera.json` `third_person.back_m` / `up_m`) | duel-view playtester | open |
| B006 | view | S4 | Barrel reads as a short stub from the elevated camera; idle target turret never turns (only commands set aim) | duel-view playtester | open |
| B007 | audio | S3 | Cue wiring and mix never heard (agent runs are silent): levels, engine crossfade/pitch need David's ear in A2 | duel-view orchestrator | open |
| B008 | tools | S4 | `--demo`/`--ff` screenshot modes: tracers look detached and fast-forwarded hit markers stack; Godot prints "ObjectDB instances leaked" at `--quit-after` (audio still playing) | duel-view playtester | open |
| B009 | sim | S4 | No sim `match_ended` event or range query: the HUD derives the end banner from alive state and the reticle colour from `GunDef.max_range_m` (needed as sim rules with Phase 2 win conditions) | duel-view reviewer | open |
