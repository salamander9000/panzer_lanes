# Crew levels and abilities

- Status: ready (Phase 2 sandbox: abilities and crew levels selectable in the duel; Phase 3: XP earned in matches)
- Decisions: [ADR 0021](../decisions/0021-crew-levels-abilities.md), [0016](../decisions/0016-fair-view-vision-range.md) (sight), [0019](../decisions/0019-progression-tiers-upgrades-caps.md)
- Numbers are first guesses for data (`"source": "estimated"`).

## Goal

Small, readable choices that make two tanks of the same type play differently, and abilities that use the sight
rules (smoke, blinding) rather than raw damage. Nothing to memorise: every effect shows on screen.

## Crew XP and levels

- **XP sources** (`data/crew.json` `xp`): damage dealt (per 100 HP), kills, assists, wave kills, depot captures,
  built emplacements' kills (support, later).
- **Levels 1-10.** The XP needed grows per level (`xp_to_next`). Crew level persists through tank purchases in a
  match and resets each match.
- **Level up**: the sim offers `offer_count` skills, drawn deterministically from the skills not yet maxed.
  The player picks one in the crew menu (**C**, then a click or a number key; [ADR 0048](../decisions/0048-hud-round-2-minimal-plates-alt-overlay-leashed-aim.md)); bots pick from `data/ai/builds.json` at once. **Picks wait for the player: no timeout, no auto-pick**; level-ups queue and each pick can be taken any time, in order. An open pick does not pause the game.
- **Skills**: one per crew member role (loader, gunner, driver, commander, radio operator), each up to 3 ranks, each
  rank a small stat modifier on the composed `TankDef` (tank + upgrades + crew), pure and deterministic. The list,
  the numbers and what is implemented: `data/crew.json` and the table in "As built" Part 2. Radio skills (Relay: allies
  share sight, a longer call-in warning; Signal Discipline) wait for the call-in / radio work (Phase 4).

## Abilities

- **Q = role ability, E = tank (configuration) ability**, from `data/abilities.json`; roles and configurations
  reference ability ids. Unlocked by crew level (`unlock_level`: Q at 1, E at 3). Each has a cooldown and a duration;
  some have a charge time (an arming phase). Lock groups share one cooldown (the two smoke abilities; Stabilizer and
  Moving Fire).
- **Command**: part of the per-tick command (`TankCommand.ability`, `"Q"` / `"E"`), validated by the sim (alive,
  implemented, unlocked, off cooldown, not already running, stationary where needed). Refusals cost nothing.
- **Roles' Q**: light = Sprint, medium = Smoke Screen, heavy = Brace, TD = Ambush, support = Repair Aura. E examples:
  Smoke Dischargers (Nebelwurfgeraet tanks), Vision Port Shot (good optics), HVAP (guns with an `apcr` table),
  Stabilizer / Moving Fire (gyrostabilised guns), Observe, Quick Lay, Precision Shot, Steady Advance,
  Fighting Withdrawal, Deploy (the five howitzer carriers, [artillery](artillery.md); Demolition Shot was removed by `arty-match`). The full set, every effect's numbers and which are implemented:
  `data/abilities.json` and "As built" Part 1.
- **Design intent**: abilities use the sight rules (smoke, blinding, ambush) or small timed handling changes rather
  than raw damage; Ambush is a TD's patience reward; Brace and Sprint trade a little for a little (Brace is now +25 ricochet points on front hits for 4 s).

## Statuses

Since [ADR 0026](../decisions/0026-roster-families-configurations.md): E is per configuration (vocabulary in
[ROSTER_PROPOSAL](../ROSTER_PROPOSAL.md#suggested-e-vocabulary)); **blinded is personal** (the blinded player
doesn't see distant enemies even when teammates spot them; teammates are unaffected).

- **Blinded**: from a Vision Port Shot front hit. The tank's own sight shrinks to the blind range for a few seconds;
  it can still move and fire; its team does not get its spotting; no re-blind during the recovery immunity. The view
  dims the player's screen with a cracked-periscope overlay and enemies vanish beyond the blind range. Bots follow the
  same rule. Numbers: `data/abilities.json` `statuses.blinded`.
- **Smoke area**: a circle that blocks line of sight through it (Vision). A tank inside sees and is seen only at very
  short range. It fades over time.
- **Ambushed**: while a TD sits in active ambush, enemies see it only within a capped range (Vision reads statuses).
- Statuses are sim state (`hash_into`), emit `status_applied` / `status_ended`, and are visible in the view.

## View

- **HUD**: Q/E icons with cooldown rings and lock levels; crew level and XP bar with a `+n [C]` marker for waiting picks; the crew menu (C: 2-3
  entries: name, crew member, rank, one line).
- Smoke clouds, the blinded overlay, an "ambush" shimmer on your own tank, and a brace icon.

## Sandbox (Phase 2)

In the duel start panel and pause menu:
- set the crew level and pick skills directly;
- enable the abilities.

Bots get their data builds. That lets David try every ability in a duel before the match loop exists.

As built (2.5): a loadout panel for the player and the opponent (family, configuration, gun, crew level, skill ranks; later hull step and round, the kit and engine rows were removed by `cleanup-old-paths`) plus
the switches abilities on / bot uses abilities / pen spread, in the start panel and the pause menu ("Apply" restarts the duel); details in
[controls_camera As built](controls_camera.md#as-built) "Tank sandbox panel". No XP in the sandbox (`crew_xp` off, levels are set directly).

## Tests

Where each rule is covered: `tests/sim/test_abilities.gd`, `test_statuses_vision.gd`, `test_crew.gd`,
`test_bot_abilities.gd`, `tests/unit/test_data_abilities.gd` (see the "Tests" lines of "As built"). Every rule above
has a happy-path and an edge-case test, plus a deterministic-duel test (abilities and crew XP on, same seed, same log
and state hash).

## As built

### Part 1: abilities, statuses, vision (roadmap 2.4)

Code: `sim/abilities/` (`abilities.gd` rules, `ability_mods.gd` derived modifiers, `ability_rules.gd` typed data, `status_state.gd`,
`smoke_area.gd`), `sim/crew/crew_state.gd`; hooks in `Movement`, `Gun`, `Shells`, `Vision`, `Match.step`. Data:
[`data/abilities.json`](../../data/abilities.json), [README](../../data/README.md#abilitiesjson-crewjson-aiabilitiesjson-aibuildsjson).
Numbers are first guesses; every number is in data. E comes from the **active configuration** (ADR 0026, 0028):
`TankDef.compose` reads `configurations[].abilities.E` of the configuration in the seat loadout (the stock one when it names none;
an implicit `stock` configuration carries the tank's top-level `abilities.E`), mapped through `legacy_ids` (`apcr_burst` -> `hvap`;
the old `demo_shot` -> `demolition_shot` went with the ability, `arty-match`) by `AbilityRules.e_for_config`; a configuration without an E gets none (the family's own
`abilities`, when a tank file still has them, is the fallback). Q is the role's, the role also that of the configuration. The def cache key
of a seat includes the configuration, and a crew skill pick recomposes with the same configuration / loadout. The validator checks every
configuration's E (planned ones too) against `abilities.json`. Built-in E ids not yet implemented (`rapid_construction`,
`recovery_assist`) are refused `not_implemented` when used. `--loadout-a configuration=...` and `--crew-level` use the configuration's role.

- **Use**: `TankCommand.ability = "Q" | "E"`, handled in tick step 1b by tank id. Refusals cost nothing and send
  `ability_refused` with a reason, checked in this order: `dead`, `disabled`, `no_ability`, `not_implemented`, `locked` (crew
  level below `unlock_level`), `active` (same status running), `prepared` (another prepared shot pending), `cooldown` (lock
  group included), `moving` (Ambush / Observe need a stationary hull: speed <= 0.2 m/s and commanded turn <= 1 deg/s),
  `no_ammo` (HVAP, gun without `ammo.apcr`; the stock `m3_75` has none, `m1a1_76` does).
- **Timing**: an ability used in tick T with duration D ticks is in effect for ticks T .. T+D-1 and expires at the status step of
  tick T+D-1; the cooldown starts at use. A status applied by a **hit** (blinded, applied in the shell step 6 of tick T) lasts
  the same D whole ticks, the ticks T+1 .. T+D: `end_tick = T+1+D`, it expires at the status step of tick T+D (tick T's own
  step was already done). Either way a status acts on exactly D ticks. Statuses never stack or refresh; death clears them
  (`status_ended death`), cooldowns keep running.
- **Effects** (`AbilityMods` from the statuses; strongest-of rules inside): Sprint (+25 % speed both ways, +40 % accel, no fire),
  Fighting Withdrawal (reverse x1.5 capped at the forward top speed, reverse accel x1.5; with Sprint the larger reverse mult),
  Brace (**changed 2026-12-03**: +25 ricochet points for 4 s, `AbilityMods.ricochet_add`, params `{duration_s 4, ricochet_add 0.25}`, see
  [progression_overhaul](progression_overhaul.md#brace); the old `partial` hits x0.75 path was removed by `cleanup-old-paths`, `partial_damage_mult` is a validator error), Smoke Screen / Dischargers (a `SmokeArea` at the tank), Ambush (`arming` for `arm_s`,
  `active` for `duration_s`; breaks on hull move / turn (`moved`), firing (`fired`), damage (`damaged`); the first shot from
  active ambush has x0.8 dispersion), Repair Aura (strongest heal per tank, LOS blocked by high obstacles / wrecks / smoke, no
  overheal, `tank_healed` at most once a second), Observe (+25 m sight, ends on movement), Stabilizer / Moving Fire (movement
  dispersion x0.25, recovery time x0.75), Quick Lay (recovery time x0.5; total with crew Snap Lay floored at
  `recovery_mult_floor` 0.40), Steady Advance (movement dispersion x0.35 while |speed| <= 0.4 x forward top), the prepared shots
  Vision Port Shot / Precision Shot (cone x0.8 / x0.6) / HVAP (apcr ammo, 2 charges) (Demolition Shot, consumed with no effect on
  tanks, was removed by `arty-match` 2026-12-04: the howitzers got Deploy). A prepared shot is consumed by the next shell fired (a miss too); `ShellState.prep` and `shot_fired.prep` record it.
  Movement dispersion takes the smallest of `TankDef.crew_moving_disp_mult`, Stabilizer and Steady Advance.
- **Blinded**: a Vision Port Shot shell that hits `front` (hull or turret) with `pen` / `partial` blinds the target (if it
  survives) for 3 s; not on side / rear / chip / ricochet; `status_resisted {reason active | immune}`; immunity 6 s from the end.
- **Vision**: range = `vision_m` + Observe, `min` with the blind range when the viewer is blinded, `min` with the ambush cap
  (60 m) when the target is in active ambush. A line touching a formed smoke circle is blocked unless both end points are in
  that cloud and within 6 m. The 6 m allowance is **per sight line** and the lines include the hull-corner ones, so two tanks
  facing each other in one cloud see each other up to about 9 m centre to centre. `visible_enemies_for(state, viewer)` is the
  personal view (see architecture): under a blinded viewer's mask the near enemies still come from the team union (normal team
  vision, no extra line check from the blinded tank). Observe's sight bonus is read from the status by `Vision`
  (`Abilities.sight_add`), not from `AbilityMods`.
- **Not built**: `implemented: false` abilities (rapid_construction, recovery_assist, secondary_gun) and skills
  (relay, signal_discipline). Crew: see Part 2.
- **Tests**: `tests/sim/test_abilities.gd`, `tests/sim/test_statuses_vision.gd`, `tests/unit/test_data_abilities.gd`.

### Part 2: crew XP, levels, picks, skills (roadmap 2.4)

Code: `sim/crew/crew.gd` (static rules), `crew_rules.gd` (typed `crew.json`, `MatchState.crew_rules`), `crew_state.gd`
(`tank.crew`, hashed: `level`, `xp`, `ranks`, `offers`, `pending_levels`, `damagers`); hooks in
`Shells._apply_hit` (damage / kill XP), `Match.step` (1b picks, 6b `Crew.step`), `TankDef.compose` / `apply_crew`
(skills -> def). Data: [`data/crew.json`](../../data/crew.json), all numbers first guesses.

- **XP** (only when `MatchSetup.crew_xp` is on): damage dealt = the HP actually removed (a clamped last hit pays only what was
  left) x `damage_per_100` / 100, fractional XP is kept as a float; kill = `kill` (also for a tank that died the same tick);
  assist = `assist` for every other enemy tank that damaged the victim within `assist_window_s` (inclusive) before the kill
  (the victim's `crew.damagers`, attacker id -> last damage tick, is hashed and cleared on death); no XP for hits on a teammate.
  Every enemy hit with damage > 0 on a tank that was alive at the start of the shell phase enters the record, also one that
  lands on a victim another shell took to 0 earlier in the same tick, and kill / assist XP is paid after the whole phase
  (`Shells.step_all`), so assists do not depend on the shell-id order; damage XP is for the HP actually removed.
  `Crew.add_xp(state, tank, kind, events, scale)` is the one entry (`damage` / `kill` / `assist` / `wave_kill` / `depot_capture`):
  in match mode (match-economy, [ADR 0036](../decisions/0036-match-economy-and-shop.md)) `wave_kill` goes to the tank that
  destroyed a wave vehicle or structure (`Units`), `depot_capture` to the capturing team's living tanks inside the ring when it
  flips (`Depots`); the game turns `crew_xp` on in match mode. Each award sends `crew_xp {tank, amount, reason, xp, level}`.
- **Levels**: `Crew.step` (6b, tanks in id order) raises the level while `xp >= xp_to_next[level-1]`, the rest carries over; at
  `max_level` the XP is dropped and no more is earned. The level (so the E unlock) rises at once; the offer follows.
- **Offers**: `offer_count` ids drawn without replacement from the sorted implemented skills below max rank, `randi_range` on
  the remaining list, from the match rng (a match with `crew_xp` off never draws). Event `crew_level_up {tank, level, offers}`
  when the offer opens (`level` = the level that earned it); empty `offers` when nothing is eligible (nothing opens). One open
  offer per tank; further level-ups queue in `pending_levels` and open one per step after the open one is resolved.
- **Picks**: `TankCommand.crew_pick` (step 1b, a dead tank's too) naming an offered skill: rank + 1, `crew_skill_picked {tank, skill,
  rank}`, offer closed, def composed again with the match's `AbilityRules` (`hp` and `max_hp` unchanged, the other tanks' defs untouched, also those that shared the old def). `DuelBot` notices the new `me.def` and rebinds its driver and its self ghost.
  Else `crew_pick_refused {tank, skill, reason}`, reasons `no_offer` / `not_offered`; the offer stays open.
- **No timeout (ADR 0048)**: the offer is drawn once when it opens and stored in `crew.offers`, unchanged until a pick resolves it; there is no
  deadline, `pick_timeout_s` and `offer_deadline_tick` are gone (also from the state hash), `crew_skill_picked` has no `timeout` field, and
  `Crew.step` never picks. Several level-ups can wait (`offers` + `pending_levels`); each pick resolves the open offer, the next opens in the same
  step and is as stable. `DuelBot` sends its pick every tick an offer is open, **also while its tank is dead** (the sim takes a dead tank's pick),
  so no bot path waits for a timeout (match, skirmish and duel bots all go through `DuelBot.command_for_tick`). Tests: `test_crew.gd`
  (`test_an_open_offer_is_never_taken_for_the_player`, `test_pending_picks_wait_and_are_taken_later_in_order`, ...), `test_bot_abilities.gd`.
- **Skills in the def**: `TankDef.compose(..., crew_ranks)` applies `TankDef.apply_crew` last; rank values are totals per rank (not
  compounding). Seat ranks of `set_seat_crew` apply at match start; the match's def cache key includes the ranks.
  Smooth Driving and Snap Lay are *not* baked into the gun: they set `TankDef.crew_moving_disp_mult` / `crew_recovery_mult`, which
  the ability mods combine (strongest-of with Stabilizer / Steady Advance, 0.40 floor with Quick Lay). Field Repairs sets
  `regen_frac_s`, healed out of combat by the heal step (no damage dealt or taken for `field_repairs_delay_s`, strongest source
  with Repair Aura, never both). Drill fills `TankDef.prep_add_s` (ability id -> seconds), read by `Abilities.prep_bonus_s`.

| Skill (member) | Per rank (1 / 2 / 3, totals) | Where it lands | Implemented |
|---|---|---|---|
| fast_loader (loader) | reload x0.96 / 0.92 / 0.88 | `gun.reload_s` | yes |
| drill (loader) | +1 / 2 / 3 s | `prep_add_s` of Quick Lay (duration) and Precision Shot (window) | yes |
| steady_aim (gunner) | base dispersion x0.95 / 0.90 / 0.85 | `gun.base_disp_rad` | yes |
| snap_lay (gunner) | recovery time x0.92 / 0.84 / 0.76 | `crew_recovery_mult` | yes |
| smooth_driving (driver) | movement dispersion x0.95 / 0.90 / 0.85 | `crew_moving_disp_mult` | yes |
| mobility (driver) | top speed (fwd + rev) x1.02 / 1.04 / 1.06, both turn rates x1.03 / 1.06 / 1.09 | `max_fwd_mps`, `max_rev_mps`, `turn_*` | yes |
| eagle_eye (commander) | +4 / 8 / 12 m sight | `vision_m` | yes |
| field_repairs (commander) | +0.15 / 0.30 / 0.45 % max HP per second out of combat | `regen_frac_s` | yes |
| relay, signal_discipline (radio) | request delay / silence cap | not applied | no (Phase 4) |

- **Tests**: `tests/sim/test_crew.gd`.

### Part 3: the view (roadmap 2.5)

What the player sees, all read from the sim (no rule in `game/`): details, files and tests in
[controls_camera as built](controls_camera.md#as-built) ("Abilities, crew, blinded view, smoke").

- **Input**: Q / E (`controls.json abilities.keys`) -> `TankCommand.ability` with the cursor's ground point as `ability_target`, once per press;
  C opens the crew menu, then 1-3 or a click pick an entry (`crew_pick`); the number keys pick only while the menu is open.
- **HUD**: Q and E circles at the HP bar with cooldown / active rings and seconds, "Lv 3" while locked, OFF with abilities off; refusal flashes
  ("Cooldown 12 s", "Locked: level 3", "Must stand still", "No HVAP ammo"); status icon row with timers (brace, sprint, withdrawal,
  stabilizer, moving fire, quick lay, observe, steady advance, a pending prepared shot with its charges); "AMBUSH (arming)" / "AMBUSH 9.6 s" label and the
  model shimmer while the ambush is active; crew level, and with `crew_xp` on an XP bar to the next level; the crew menu (C) and the `+n [C]` pending marker (view, [controls_camera](controls_camera.md#as-built)).
- **Blinded**: the player's screen dims with a cracked-periscope vignette and "BLINDED n s"; enemies beyond the blind range vanish because the view
  draws `Vision.visible_enemies_for` (personal) instead of the team union; a blinded enemy shows "BLINDED n" over its bar.
- **Smoke**: soft puff clouds inside each `SmokeArea` circle, forming until the sim's form tick and fading before its end; world, so both sides see it.
- **Sandbox defaults** (`data/view/sandbox.json`): abilities on, bot abilities on, crew XP off, crew level 1; the duel's CLI and the loadout panel (start panel and pause menu, `SandboxSettings`; see [controls_camera](controls_camera.md#as-built)) change them, the crew level per seat and the skill ranks (capped at level - 1, the `check_setup` rule) in the panel.
- **Tests**: `tests/unit/test_ability_hud.gd`, `test_data_db.gd` (view schemas).

### Engagement-range presets (ADR 0043)

The data is written at the game scale (ADR 0045: sight 50 m): `smoke_shell.range_m` 32 m (the gun's own range caps it), `observe.sight_add_m` 12 m, `blinded.blind_sight_m` 10 m, `ambushed.sight_cap_m` 30 m,
the crew skill **Eagle Eye** `sight_add_m` 2 / 4 / 6 m per rank and the binoculars item +15 m. `AbilityRules.from_db(db, hz, range_scale, sight_scale)` multiplies the distances listed in `rules/ranges.json` `ability_scaled`
by the match's range multiplier and those of `sight_scaled` (and `TankDef.apply_crew`, `ItemDef`) by its sight multiplier; both are 1.0 at the default `short` preset, 1.4 at medium, 2.0 at long (comparison only). **Not scaled**: smoke cloud radii (`smoke_screen` 12 m, `smoke_dischargers` 9 m, `smoke_shell` 10 m), `repair_aura.radius_m` 18 m, `smoke.inside_sight_m`
(6 m): a tank and a cloud do not shrink. The bots' ability rules scale with the bands (`ai/abilities.json` `precision_shot.min_range_m`, the `min_goal_m` keys). The ability / skill readouts of the loadout panel (cards, tooltips) follow the Range preset (`SandboxSettings`, B190). Tests `tests/sim/test_range_presets.gd`.

### Smoke Shell (content-data-t0-2)

`smoke_shell` (E, params `range_m` 70, `radius_m` 10, `form_s` 0.5, `duration_s` 6, cooldown 32, no lock group) is built.
`Abilities._launch_smoke_shell`: a `ShellState` with `smoke` = the ability id leaves the muzzle along the **turret yaw**, elevated by the
gun's own ballistics ([`Ballistics.launch`](../../sim/combat/ballistics.gd)) to come down on the ground at the distance from the
muzzle to the command's `ability_target` (the aim point), limited to `range_m` and to the gun's `max_range_m`. `Shells` flies it like any shell and, when it lands on
the ground, an obstacle or a tank, ends it with `shell_expired` reason `smoke` and `Abilities.land_smoke_shell` forms the
`SmokeArea` (event `smoke_spawned`, formed after `form_s`) at that point; at the range cap or the map bounds (a shell leaving the map) it just expires. No
damage, no rng draw, no `shot_fired`, the gun's reload is untouched (usable while reloading). Bot: condition `screening`
(`data/ai/abilities.json`): an enemy in sight and retreating / hp below `hp_frac`, or hit within `recent_s` with more than
`reload_min_s` of reload left; `BotAbilities.target_for` aims `place_frac` of the way to the enemy, `DuelBot` sends it as
`ability_target`. The game sends the cursor ground point as `ability_target` already; the view's cloud reacts to `smoke_spawned`
(no shell tracer is drawn: tracers follow `shot_fired`). Tests: `tests/sim/test_smoke_shell.gd`.

### Deploy (arty-core, [ADR 0051](../decisions/0051-artillery-mode-on-howitzer-tanks.md))

E `deploy` (effect `deploy`, a status with phases deploying / deployed / packing like Ambush) on the Brummbär; the
first ability with its own `unlock_level` (1) overriding the slot's. While deployed the tank uses the gun's
`deployed` block as a second composed definition; each deployed shot reveals the tank (`Vision.is_revealed`), past
range, cover, smoke and Ambush. Details: [artillery As built](artillery.md#as-built).
