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
| B014 | ai | S3 | Duel bot vs an idle/passive player parks at its engage range (~120 m head-on, ~85 m flank, easy ~67 m), fires once per reload and flickers engage/cover; never closes in or repositions, so levels feel alike in aggression (headless harness `/tmp/opencode/pl-bot-wiring/h.gd`, or start vs bot normal and don't move) | bot-wiring playtester | open |
| B015 | tools | S4 | godot MCP `run_project` times out waiting for the launch confirmation when no UI is attached, so the bot-wiring playtest could not drive the game live (F3 / R / pause-menu opponent switch checked by GUT tests and scripted shots only); likely fix `GODOT_MCP_DISABLE_ELICITATION=true` for the server in `opencode.json` | bot-wiring playtester | fixed (GODOT_MCP_DISABLE_ELICITATION=true in opencode.json, David 2026-11-29; needs an OpenCode restart) |
| B009 | sim | S4 | No sim `match_ended` event or range query: the HUD derives the end banner from alive state and the reticle colour from `GunDef.max_range_m` (needed as sim rules with Phase 2 win conditions) | duel-view reviewer | open |
| B010 | ai | S3 | Duel bot flanking rarely reaches a side or rear: the flank goal is relative to the enemy hull heading, so a heavy that turns keeps the point moving (M4 vs Tiger flank: 1-3 % side hits, 0 wins; `tools/batch.sh duel --a m4_75 --b tiger1 --start flank --runs 100 --seed 5001`). An orbit variant was tried and reverted | duel-bot balancer | open |
| B011 | ai | S3 | Bot stuck events: 29 in 100 M4 vs Tiger head-on runs, 15 in 200 Pz IV vs M4 flank runs; positions in the batch lines' `stuck_at` (`--a m4_75 --b tiger1 --start headon --runs 100 --seed 4001`) | duel-bot balancer | open |
| B012 | data | S3 | `duel_arena` seat bias: seat 0 (south) wins ~56-60 % head-on because of `wall_mid`; seat 1 wins ~60 % in `flank`. Batches alternate seats (`--swap on`); map fix proposed in the [first duel batch](reviews/2026-11-28_first_duel_batch/README.md) (B2, B3) | duel-bot balancer | head-on part fixed (fe3ea41, wall_mid removed); flank start bias (B3) open |
| B013 | tools | S4 | `tools/batch.sh duel --out <unwritable>` prints a Godot `Could not create directory` backtrace before the clean "cannot write" error (exit 1 is correct) | duel-bot tester | open |
| B016 | tools | S2 | `tools/play.sh` (David's launcher) went through `tools/godot.sh`, which adds `--audio-driver Dummy` for agent runs: David's game was silent | steam-launcher brief | fixed (e707cd3) |
| B017 | controls | S2 | Mouse aiming dead when David played remotely (00:51 run, launched from Steam over the RDP session): the duel hid and confined the cursor (`MOUSE_MODE_CONFINED_HIDDEN`), so remote absolute pointer motion never reached the turret | David | fixed (26a807c) |
| B018 | art | S4 | Pz IV H model turret (0.8 m ahead / 1.2 m behind the pivot, ring 6.7 cm left of the centreline as on the real tank) differs from the sim turret box in `data/tanks/germany/pz4h.json` (2.0 m centred on the pivot, centreline): hits on the rear turret overhang count as hull; align data or model | tank-model artist | open |
| B019 | art | S4 | Gun at -8 deg depression over the rear puts the muzzle level with the engine deck (Pz IV H model); a rear depression limit may be wanted when the model goes in game | tank-model artist | open |
| B020 | data | S2 | Same-tier Pz IV H beats M4 (75) 81-85 % head-on and flank since ADR 0015: M3 pen 68 mm at 100 m vs Pz IV hull front 81 mm effective, 73 % of M4 hits partial (`tools/batch.sh duel --a pz4h --b m4_75 --runs 200 --seed 1 --start headon --level normal`); proposals P2 / P7 in the [hull-target batch](reviews/2026-11-29_hull_target_batch/README.md) | hull-target balancer | open (architect) |
| B021 | data | S2 | `duel_arena` cover asymmetry: the north seat parks hull-down at `wall_ne`, the south seat has no wall within 40 m; m4 mirror `--swap off` seat 0 88 % (`--a m4_75 --b m4_75 --swap off --runs 100 --seed 6001`); proposal P3 (mirror wall) | hull-target balancer | open |
| B022 | ai | S3 | Duel bot: flank trigger ignores partial hits (M4 never flanks the Pz IV), angle search scales the angle by skill instead of the chance to angle; hull-down shows a turret no better than an angled hull so cover costs the tank that uses it (design, P7); proposals P4 / P5 in the [hull-target batch](reviews/2026-11-29_hull_target_batch/README.md) | hull-target balancer | open |
| B023 | ui | S4 | Duel end banner says "TARGET DESTROYED" after beating a bot (leftover of target practice); fight a bot to the end | hull-target playtester | open |
| B024 | ui | S4 | Hit markers say PEN / PARTIAL / CHIP / RICOCHET only, never hull or turret; part visible only by marker height | hull-target playtester | open |
| B025 | sim | S4 | Shell hit heights can be negative (seen down to -0.5 m at 100-117 m); the ground is not modelled and they count as hull hits (documented in tank_combat As built) | hull-target playtester | open |
| B026 | ai | S4 | The bot commands the lead point; on fast crossing targets it can be more than `shells.aim_snap_m` from the target, so the shot gets `default_aim_height_m` and no hull-down switch; batch counter `unsnapped` (0-0.3 % so far) | hull-target reviewer | open |
