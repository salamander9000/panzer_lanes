# Artillery mode (Deploy)

- Status: **step 1 built** (`arty-core`, 2026-12-03, Brummbär only), **step 2 built** (`arty-match`, 2026-12-04: the other four carriers, bot reactions; see As built) (rules by David 2026-12-02 / 03, [ADR 0051](../decisions/0051-artillery-mode-on-howitzer-tanks.md)).
  **Every number here is a first guess**; once built, `data/` is the truth.
- Related: [tank_combat](tank_combat.md) (shells, HE), [crew_abilities](crew_abilities.md) (abilities, statuses),
  [controls_camera](controls_camera.md) (camera fit, aim leash), [call_ins](call_ins.md) (reuses the splash path later).

## Goal

A howitzer tank can stop, deploy and shell a point up to about 100 m away over houses and cliffs: to siege bunkers
and the HQ and to hit tanks camping behind cover. It pays for it: it cannot drive, every shot shows it to the enemy,
and the shell takes seconds to arrive.

## Rules

### Carriers

The E ability **Deploy** (`deploy`) on these configurations (all model parts exist; no new models):

| Tank | Configuration | Gun file | Tier | E before Deploy |
|---|---|---|---|---|
| StuG III | `stuh_42` | `stuh42_105` | 1 | Demolition shot (no effect in the sim) |
| Panzer IV | `howitzer_105` | `kwk_105_pz4` | 2 | Demolition shot (turret part missing, B065: stands in) |
| Brummbär | `howitzer_150` | `stuh43_150` | 2 | Demolition shot |
| Sherman | `howitzer_105` | `m4_105` | 2 | Demolition shot |
| Churchill | `cs_95` | `qf95_how` | 2 | Smoke Shell (replaced) |

`demo_shot` / `demolition_shot` is removed from the data. Deploy is usable from **crew level 1** (a per-ability
`unlock_level`; E is level 3 otherwise).

### Deploy and pack up

- **E** while standing still (the `stationary` rule of `data/abilities.json`) starts **deploying** (`deploy_s`); **E**
  again while deployed starts **packing up** (`pack_s`). No cooldown beyond these times.
- While deploying, deployed or packing: **no driving** (throttle ignored, speed 0). While deployed the hull may
  **pivot** at `deployed_turn_mult` of its turn rate (casemates aim with the hull); not while deploying or packing.
- The gun cannot fire while deploying or packing. A reload in progress carries over (as a fraction).
- Damage does not break the mode. Death ends it; a respawned tank is mobile. A tank change or gun change at the HQ
  is refused while not mobile (`deployed` reason), or packs up first: the builder picks the simpler one and says so.
- A deployed tank can still be pushed by a collision like any standing tank (no special rule).

### The deployed gun

The gun file carries an optional `deployed` block. While deployed the tank uses a **second composed definition**
(same tank, the gun built from the block), so everything that reads the gun (aim leash, reticle, shot preview, shell
range, bots, threat cue) follows without special cases. A shell keeps the gun it was fired with.

| Key (in `deployed`) | First guess | Meaning |
|---|---|---|
| `max_range_m` | 100 | reach (scaled by the range preset like every range) |
| `min_range_m` | 25 | closer aim points are clamped to it; the reticle shows it |
| `gravity_mult`, `max_elevation_deg` | per gun, so 100 m is reachable with a flight of 2-3 s | arc |
| `high_arc` | true | the steep solution is used (lands from above, clears 10-12 m cliffs at mid range) |
| `damage_mult` | 0.6 | of the gun's HE damage ("per-shell damage stays moderate") |
| `reload_mult` | 1.5 | slower than mobile |
| `splash_radius_m` | 6 | see Splash |
| `splash_damage_frac` | 0.5 | of the shell's damage at the centre, falling linearly to 0 at the radius |
| `dispersion_m_per_100m` | 4 | landing scatter (a radius at the target, from the match rng) |
| `reveal_s` | 5 | see Reveal |

- **Aim:** the shell is fired at the aimed **ground point** (clamped to min / max range and the gun arc); it does not
  snap to a tank near the cursor (`ShellAim` snapping is off for deployed shots, seen target or not).
- **Flight:** the same ballistics and sweep as every shell: it can hit a high obstacle on the way up or down, a tank
  or unit it meets (roof from above), or the ground. No friendly fire, as for every shell.

### Splash

New, and **only for shells whose gun has `splash_radius_m`** (today: deployed shots).
- Where the shell ends (ground, obstacle, tank, unit, structure), every **enemy** tank, wave unit and structure
  within the radius of the impact point takes splash, except the target the shell hit directly (it takes the direct
  hit). Targets are processed in id order.
- Splash on a tank is an **HE hit on the roof plate** at angle 0 with `damage x splash_damage_frac x (1 - d / radius)`:
  the normal HE rule (never bounces, at least `he_min_mult`), no pen spread draw of its own. Wave units and structures
  take it on their plate as a direct hit would.
- Splash goes through **the same gates as a shell hit**: spawn protection, Brace, assists and bounty, crew XP (and
  tank XP once it exists), kill credit, wreck, ambush break. `shell_hit` stays the direct hit; splash emits
  `splash_hit` (owner, target, damage, hp, point, distance) so the view, the batch tools and the bots can tell them
  apart.

### Reveal

- Each deployed shot sets the shooter **revealed** for `reveal_s`. While revealed, every enemy of that team sees the
  tank whatever the range and line of sight: `Vision` returns it, so the world view, the minimap, edge arrows, the
  HUD and the bots all follow from one rule.
- The state is hashed only while set (old seeds and hashes stay valid).
- Ambush concealment does not hide a revealed tank.

### Range past sight

`gun range <= sight` stays the rule for every mobile gun. A `deployed.max_range_m` may exceed sight
([ADR 0016 amendment](../decisions/0016-fair-view-vision-range.md)): the validator checks the block separately, and
the range presets scale it with `range_mult`.

### Camera, aim, HUD

- While not mobile the camera's default zoom fits `max(sight, gun range)` and the far zoom its multiple; it returns
  when packed up. (Also fixes: the camera fit is set only at match start, not after a tank change.)
- The aim leash already follows the gun's range. The reticle shows the landing point, the splash radius, the minimum
  range ring and the flight time; enemies are still drawn only where the team sees (fog as today).
- E icon states (ready / deploying / deployed / packing), a "DEPLOYED" tag on the tank cluster, a mark on the minimap
  for a revealed enemy gun, the incoming shell is visible to everyone who sees that ground.
- Sound: reuses the howitzer shot; the other session owns audio (STATUS), so no new sounds in this task.

### Bots

- **Round 1:** no rule for `deploy` in `data/ai/abilities.json`, so bots never deploy (they keep buying the Brummbär
  and StuG and use them as mobile howitzers).
- **Round 2 (`arty-match`):** a bot that takes splash or a deployed shell near it, with no shooter in its fight
  range, **leaves the area** (moves a set distance away from the impact, along its lane or back to cover) and does
  not come back to the same spot for a while. A **revealed** deployed gun is a visible enemy, so the normal fight
  logic may engage it; in addition the nearest living light or medium bot of the shelled team **hunts** its last
  revealed position (a MatchBot mode with a time limit). Wave units and bunkers do not react.

## Not in this feature

Sight by role (parked, IDEAS; also a balance lever), a cap of deployed guns per team, an impact marker on the
ground (David: no), splash for mobile howitzers and call-ins, SPG tanks of their own in the support role, new models
or sounds, any balancing.

## Build order

| Step | Task | What | David's check |
|---|---|---|---|
| 1 | `arty-core` | Deploy status and command path, deployed definition, high arc + minimum range, ground-point aim, splash, reveal, validator and ADR 0016 rule, camera / reticle / HUD states; **Brummbär only**; playable in the sandbox and a 1v1 match against a still target and bunkers | sandbox: deploy, shell a bunker and a tank behind a house |
| 2 | `arty-match` | The other four carriers; bot reactions (leave, hunt); minimap mark; leftovers from his check | a 3v3 match with an arty piece on each side (his and a bot's mobile one) |

Step 2 starts after David has tried step 1 and after the progression overhaul's data flip
([progression_overhaul](progression_overhaul.md) step 1), because both rewrite the tank and gun files.

## Tests (GUT)

- **Deploy:** refused while moving; phases and times; no driving in any phase; pivot only when deployed; no fire
  while deploying / packing; E packs up; death ends it; reload fraction carried; hash unchanged for a match where
  nobody deploys.
- **Deployed gun:** the composed definition has the block's values; a shell fired deployed keeps its range after the
  shooter packs up; aim clamped to min / max range; no snap to a tank near the aim point; the steep arc clears a 10 m
  obstacle that the flat arc hits; lands within the dispersion radius; same seed, same landing points.
- **Splash:** damage by distance (centre, half radius, edge, outside); roof plate and HE floor; the directly hit
  target takes no splash on top; no friendly splash; spawn protection; kill credit, bounty, assist and XP from a
  splash kill; several victims in id order; wave units and structures; mobile howitzers have no splash.
- **Reveal:** set by a deployed shot only; enemies see the tank through a house and past sight for `reveal_s`, then
  not; minimap and bot views follow; ambushed + revealed is seen.
- **Data:** validator errors for a bad `deployed` block (range below the mobile range, min >= max, unreachable with
  the gravity and elevation given, negative splash), `deployed` range may exceed sight, a mobile gun still may not.
- **Round 2:** a shelled bot leaves the radius within a set time; a hunter bot reaches a revealed still gun; bots
  never send Deploy.

## Code touchpoints

From the code map of 2026-12-03 (line numbers drift).
- **Abilities:** `data/abilities.json` (effects, `unlock_level` per slot, `stationary`), `sim/abilities/abilities.gd`
  (`refusal`, `request`, `step_statuses`, `on_shot`, `after_hit`, `on_death`), `ability_mods.gd` (per-tick mods read by
  `Movement.step` and `Gun.update`), `status_state.gd` (phase, hashed). **Ambush** is the closest template (status
  with phases, needs a still hull). Validator: `ABILITY_EFFECTS`, `_ABILITY_PARAMS` in `sim/data/data_db.gd`; HUD:
  `data/view/hud.json ability_ui.icons`, `game/ui/ability_icons.gd`, `ability_info.gd`. Bots use an ability only if
  `data/ai/abilities.json` has a rule for it.
- **Definition swap:** `TankDef.compose` (`sim/tank/tank_def.gd`), `Match.def_key` / `_recompose` / `_equip`
  (`sim/core/match.gd`), `GunDef.from_dict` (`sim/tank/gun_def.gd`). About 77 places read `def.gun`; none should need
  an `if deployed`.
- **Ballistics:** `sim/combat/ballistics.gd` `_solve_theta` returns the low root only (add the high root);
  `solve_elevation_flat`, `launch`; range cap in `Shells.segment_times` and `Ballistics.fly`. `Shells._advance` reads
  the range from the owner's current gun when `shell.gun` is null, and `_apply_hit` / `shooter_gun` read the live gun
  for tank shooters: set `shell.gun` for tank shells.
- **Aim:** `Gun.update` (`sim/tank/gun.gd`, two rng draws), `ShellAim.aim_at` / `intended_target` (snaps to any enemy
  within `aim_snap_m`, seen or not).
- **Damage gates:** `Shells._apply_hit`, `_damage_unit`, `_structure_hit` (`sim/combat/shells.gd`);
  `SpawnProtection.is_protected`; `Economy.on_hit`; `Crew.on_damage` / `on_kill`; `Abilities.modify_damage` /
  `after_hit`; kills resolved in `Shells.step_all`. The gun schema already accepts `ammo.he.splash_radius_m` (unread);
  the `GunDef` docstring about splash is stale.
- **Vision:** `sim/world/vision.gd` (`can_see`, `team_visible_enemies`, `visible_enemies_for`, `_unit_sees_tank`,
  `team_visible_units`), `sim/ai/bot_view_cache.gd` (reuses a picture for several ticks: a short reveal needs care),
  `game/view/sight_view.gd`, `game/ui/minimap.gd`.
- **Range rule:** `_check_gun_ranges_vs_sight` and `_check_ranges_rules` in `data_db.gd`; `data/rules/ranges.json`;
  tests `test_flat_pen.gd`, `test_range_presets.gd`.
- **Camera / aim:** `game/view/camera_rig.gd`, `CameraMath.rects_from_sight`, `duel.gd` (`set_sight` at match start
  only; `_on_tank_equipped`; `_leash_cursor`), `game/input/aim_leash.gd`, `hud.gd` reticle, `ShotPreview`.
- **Bots:** `sim/ai/duel_bot.gd` (`_observe`, `_track_calm`, `_think`; `_fire_range` caps at `fire_range_m`),
  `match_bot.gd` (`_think`, modes), `data/ai/match.json`.
- **Trying it:** `godot --path . -- --autostart --mode=match --map=lanes_02 --teams=1v1 --opponent=still --player=brummbaer`
  (`duel.gd` header lists the flags); GUT template for a tank against a bunker: `tests/sim/test_shot_preview_creeps.gd`.

## As built

### Step 1 `arty-core` (2026-12-03, Brummbär only)

**Data (all first guesses, `estimated`):** `data/abilities.json` `deploy` (slot E, effect `deploy`, `unlock_level` 1,
`deploy_s` 3, `pack_s` 2, `deployed_turn_mult` 0.35, `needs_stationary`; `cooldown_s` 0.1 only because the schema needs
a positive number). Brummbär `howitzer_150` E = `deploy` (the other four got it in `arty-match`, below). `data/guns/stuh43_150.json` `deployed`: `max_range_m` 100, `min_range_m` 25, `gravity_mult` **2.8**,
`max_elevation_deg` 85, `high_arc` true, `damage_mult` 0.6 (168), `reload_mult` 1.5 (10.5 s), `splash_radius_m` 6,
`splash_damage_frac` 0.5, `dispersion_m_per_100m` 4, `reveal_s` 5. Shell gravity is `rules/sim.json` 20 m/s² x
`gravity_mult` (not 9.81), so the mobile 5.9 would reach only ~54 m; with 2.8 at 80 m/s: 25 m 83.7° 2.87 s, 50 m 77.2°
2.81 s, 100 m 60.1° 2.50 s (tests assert 2-3 s at 25 / 50 / 75 / 100 m). Keys documented in [data/README.md](../../data/README.md).

**Deploy:** a `deploy` status with phases (Ambush pattern), hashed only while present. `Abilities.deploy_phase(t)`
(`""` / `deploying` / `deployed` / `packing`), `is_deployed`, `deploy_progress`; events `status_applied`,
`status_phase` (`deployed` / `packing`), `status_ended` (`packed` / `death`). The per-ability unlock is
`AbilityRules.unlock_of(id, slot)`. **HQ changes while not mobile are refused** (`deployed`) in `Match.step` before
`Shop.execute` (`Abilities.shop_refusal`; the shop's own `not_match` / `dead` / `out_of_range` come first): `buy_tank`, `switch_tank`, `equip_config`, `equip_gun` and buying a
configuration or gun; kits, engines and items stay allowed. The shop panel greys those buttons ("pack up first"). Splash belongs to **HE-kind rounds** only (`Shells._splashes`, progression overhaul `tu-sim` part B): a deployed gun with a HEAT / AP round loaded makes its direct hit and no blast.

**Deployed gun:** `TankDef.compose(..., deployed)` / `GunDef.from_dict_deployed` build the second definition;
`Match._sync_deploy_defs()` swaps it after the ability requests and the status step (reload carried as a fraction). `GunDef` fields `deployed`, `min_range_m`, `high_arc`, `splash_radius_m`,
`splash_damage_frac`, `reveal_s`, `landing_disp_m_per_100m`, `is_ground_aimed()`, `landing_radius_m(dist)`. Every
tank shell now carries `shell.gun`. A ground-aimed gun has no cone dispersion: the same two rng draws per shot become
a bearing and a radius (uniform disc of `landing_radius_m`). Range presets scale the deployed min and max range; the
deployed gun counts as arcing for the preset's arc gravity factor; splash radius and scatter are not scaled.
Validator: block range below the mobile range, min >= max, unreachable max range or high root at min range above
`max_elevation_deg`, negative splash, fractions outside 0-1, a Deploy configuration whose guns lack the block.

**Splash:** `Shells._hit_tank(..., splash_scale)` is the one damage path onto a tank (spawn protection, armour,
Brace, hp, event, `Economy.on_hit`, `after_hit` incl. ambush break, crew XP, kill); `_damage_unit` takes the same
scale for wave units and structures; kill XP, assists, wreck and bounty run after the phase as before. Impact =
ground, obstacle, tank, unit, structure or the `range` end (not `bounds`, not smoke shells). Distance is
**ground-plane to the nearest point of the target's footprint** (0 inside), no line-of-sight check (a house does not
stop the blast); `d >= radius` = nothing. Excluded: the directly hit tank / unit and the structure whose obstacle
stopped the shell; friendly and spawn-protected targets. Order: tanks by id, then units and structures by id. A
splash makes no rng draw. `splash_hit`: `shell, owner, target` (tank id or -1), `unit`, `target_kind`
(`tank` / `unit` / `structure`), `part, face, distance, result, damage, hp, point, hit_height, ammo`.

**Reveal:** `TankState.revealed_until_tick` (hashed only while non-zero; stays set after expiry until death),
written only by `Vision.reveal_shooter` after a deployed shot (`tick + 1 + round(reveal_s x tick_hz)`, event
`revealed`); read by `Vision.is_revealed` inside `can_see`, `team_visible_enemies`, `_unit_sees_tank` (bypasses range,
line of sight, smoke and Ambush); bots follow through `BotViewCache` (refresh every 2 ticks). Not in the fog shapes:
the view draws a revealed tank from the visible-id lists. A blinded player's own mask still applies.

**View:** the camera fits `CameraMath.fit_reach_m(sight, gun range, phase)` and eases to it, refreshed every frame
(so also after a tank change); the leash reaches 110 m deployed. Reticle of a ground-aimed gun: dashed minimum-range
ring round the muzzle, scatter and splash circles at the landing point, "68 m  2.7 s" text, out-of-range colour under
the minimum. E tile states ready / deploying / deployed ("PACK") / packing; a DEPLOYING / DEPLOYED / PACKING UP tag
over the tank cluster. Shell tracers now follow the shell's real height. A revealed enemy is drawn from the
visible-id lists like any seen tank; `FogView` lights a disc (`fog.json` `reveal_lit_m`) round it so it is not dimmed,
and the minimap rings its dot (`minimap.json` `reveal_ring_*`). Own splash damage shows as an amber "SPLASH n"
marker. `--tank=<family>` now works in a match autostart (the start panel used to reset it to tier 0).

**Not in step 1 / differs:** the other four carriers and the bot reactions (`arty-match`); the batch tools counted
only `shell_hit` ([B278](../BUGS.md)); the reticle text is small at 100 m (B279) (both fixed in step 2); `--player=` is ignored in match mode (use `--tank=`).

### Step 2 `arty-match` (2026-12-04)

**Carriers (data, all `estimated`):** E = `deploy` on StuG III `stuh_42`, Panzer IV `howitzer_105`, Sherman
`howitzer_105` and Churchill `cs_95` (it lost Smoke Shell; the Matilda CS keeps it). All four were still
configurations of their own after the data flip: no data restructuring. `deployed` blocks on `stuh42_105` and
`qf95_how` (95 m/s, `gravity_mult` 3.4: 25 m 84.6° 2.78 s, 100 m 65.6° 2.54 s) and `kwk_105_pz4` / `m4_105` (90 m/s,
`gravity_mult` 3.2: 25 m 84.3° 2.80 s, 100 m 63.9° 2.53 s); otherwise the Brummbär's values (range 25-100 m, elevation 85°,
high arc, `damage_mult` 0.6, `reload_mult` 1.5, splash fraction 0.5, scatter 4 m / 100 m, `reveal_s` 5) except
**`splash_radius_m` 5** (the 15 cm keeps 6). `demolition_shot` is gone from `abilities.json`, `ai/abilities.json`, its
`legacy_ids` spelling and the HUD icon / short name; the validator keeps its params line for the frozen test snapshot. The
planned roster entries that named `demo_shot` (E-50 105, Tiger II assault 105, E-100 150, Centurion CS 95) have no E now.
The tier 3 howitzer gun options (Panther 105, Pershing 105, Comet 95) are not carriers: they stay mobile howitzers.

**Pivot:** the casemates (StuG, Brummbär) aim deployed by pivoting the hull at `deployed_turn_mult`; the turreted carriers
(Pz IV, Sherman, Churchill) traverse the turret as usual while deployed and may pivot the hull at the same rate (the rule
stays as it is: no driving, a slow hull pivot; the turret just makes the pivot rarely needed). Tested.

**Bots react** (`sim/ai/bot_arty.gd` `BotArty`, `sim/ai/arty_hunts.gd` `ArtyHunts`, modes `evade` and `hunt` in
`match_bot.gd`; keys in `data/ai/match.json` `brain`, optional all-or-none, absent = inert: the frozen snapshot has none):
- **Impact:** each tick a bot tracks the enemy team's ground-aimed shells in `state.shells` (not smoke); when a tracked
  shell is gone, its last position is the impact. Within `arty_near_m` 12 of the bot it is remembered for `arty_avoid_s`
  20 (newest `arty_keep_n` 3) and a leave is armed. No shells = no work, no state.
- **Leave (`evade`):** started by the think only below recall, the shop visit, FIGHT, the hunt and a shop trip (a bot in a
  fight keeps fighting; an armed leave lapses after `arty_leave_max_s` 6). Goal: the lane point `arty_leave_m` 25 back
  toward home at the bot's lateral offset when it lies outside `arty_avoid_radius_m` 20 of the impact, else 25 m straight
  away (clamped to the map). Ends past the radius or after 6 s.
- **Keep out:** for `arty_avoid_s` a DEFEND / objective / lane / unit goal inside an impact circle moves to its edge on the
  bot's side (`impact + dir(bot - impact) x (radius + goal_arrive_m)`): a depot under fire is held at the edge, the capture
  resumes after. Recall, heal, shop and trip goals are not moved.
- **Hunt (`hunt`):** per revealed (`Vision.is_revealed`) deployed enemy gun in the team view, `ArtyHunts` (shared per match
  in `state.bot_scratch`, not hashed) picks the nearest living bot (every `MatchBot` registers its seat, so a human seat is
  never picked) whose tank role is in `arty_hunt_roles` (`light`, `medium`) and whose hp is at or above the recall
  fraction; ties by seat. The pick is stamped with the gun's `revealed_until_tick`, so every new shot re-picks and the old
  hunter stops: one hunter per gun. It drives to the last seen position; FIGHT takes over in fight range. Gives up after
  `arty_hunt_max_s` 45, at `arty_hunt_arrive_m` 8 without seeing the gun, when the gun dies or is seen packed up, or below
  the recall fraction.
- **Order of a think:** recall > shop visit > trip start > FIGHT > hunt > trip drive > evade > defend > objectives >
  advance / units. Counters `arty_leaves`, `arty_hunts` per seat in the match batch lines.
- **Still not:** bots never deploy (no `deploy` rule in `ai/abilities.json`; a bot in a carrier fights it as a mobile
  howitzer), they do not dodge a shell in flight, a goal beyond an impact circle may still lead a bot through it, the
  hunter pick uses the picking bot's recall fraction for the whole team (exact when the team shares one level). Wave
  units and bunkers do not react.

**Follow-ups:** a `splash_hit` on the own tank kicks the camera, `effects.json shake.own_hit_source_mult.splash` 0.6 x the
tank kick (`unit` for a unit owner). The batch tools count splash separately (`splash_hits`, `splash_damage`; the damage
goes into `damage_dealt` / `damage_units`, the direct-hit statistics stay direct hits only; B278). The ground-aimed
reticle text uses `hud.json reticle.range_text_size_deployed` 20 (B279).
