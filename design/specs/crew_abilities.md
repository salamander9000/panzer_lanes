# Crew levels and abilities

- Status: ready (Phase 2 sandbox: abilities and crew levels selectable in the duel; Phase 3: XP earned in matches)
- Decisions: [ADR 0021](../decisions/0021-crew-levels-abilities.md), [0016](../decisions/0016-fair-view-vision-range.md) (sight), [0019](../decisions/0019-progression-tiers-upgrades-caps.md)
- Numbers are first guesses for data (`"source": "estimated"`).

## Goal

Small, readable choices that make two tanks of the same type play differently, and abilities that use the sight
rules (smoke, blinding) rather than raw damage. Nothing to memorise: every effect shows on screen.

## Crew XP and levels

- **XP sources** (`data/crew.json` `xp`): damage dealt (per 100 HP), kills, assists, wave kills, depot captures,
  built emplacements' kills (support).
- **Levels 1-10.** The XP needed grows per level (`xp_per_level`). Crew level persists through tank purchases in a
  match and resets each match.
- **Level up**: the sim offers 2-3 skills (`offer_count`), drawn deterministically from the skills not yet maxed.
  The player picks one with a small panel (keys or click); bots pick from `data/ai/builds.json`. An open pick does
  not pause the game; after `pick_timeout_s` the first offer is taken.
- **Skills** (`data/crew.json` `skills`, each up to 3 ranks, each rank a small stat modifier):

| Crew member | Skill | Effect per rank (first guess) |
|---|---|---|
| Loader | Fast loader | -6 % reload |
| Gunner | Steady aim | -10 % dispersion, faster bloom recovery |
| Driver | Smooth driving | +5 % speed, +5 % turn rate |
| Commander | Eagle eye | +8 m sight |
| Radio operator | Relay | allies within 60 m share your sight; +1 s warning of call-ins (later) |
| Any | Repairs | +HP regen out of combat |

- Modifiers apply to the composed `TankDef` (tank + upgrades + crew). They are pure and deterministic.

## Abilities

- **Q = role ability, E = tank ability**, from `data/abilities.json`; roles and tanks reference ability ids.
  Unlocked by crew level (`unlock_level`: Q at 1, E at 3). Each has a cooldown, a duration and an optional charge
  time.
- **Command**: `use_ability {slot, target_point}`, validated by the sim (unlocked, off cooldown, alive).
- **First set**:

| Id | Slot | Who | Effect |
|---|---|---|---|
| `smoke_screen` | Q (medium), E (tanks with smoke launchers) | medium role; Nebelwurfgerät tanks | Smoke area (`radius_m`, `duration_s`) at or in front of the tank; blocks sight for everyone, shells pass through |
| `ambush` | Q | TD | While still for `arm_s`: enemies see you only within `ambush_sight_m` (e.g. 60 m) until you move or fire; the first shot from ambush has less dispersion |
| `brace` | Q | heavy | For `duration_s`: partial pens deal `partial_mult` less damage |
| `sprint` | Q | light | For `duration_s`: +speed, +acceleration, the turret can't fire |
| `repair_aura` | Q | support | Allies within `radius_m` regain HP per second for `duration_s` |
| `vision_port_shot` | E | tanks with good optics (data) | The next shot within `window_s` has less dispersion; if it hits the target's front faces (hull or turret front), the target is **blinded** for `blind_s` |
| `apcr_burst` | E | tanks whose guns have an `apcr` table | The next N shots use APCR (more pen near) |
| `stabilizer` | E | M4 (gyrostabilizer) | For `duration_s`: no movement dispersion and faster bloom recovery; fire on the move |

## Statuses

Since [ADR 0026](../decisions/0026-roster-families-configurations.md): E is per configuration (vocabulary in
[ROSTER_PROPOSAL](../ROSTER_PROPOSAL.md#suggested-e-vocabulary)); **blinded is personal** (the blinded player
doesn't see distant enemies even when teammates spot them; teammates are unaffected); Relay gets redefined.

- **Blinded**:
  - the tank's sight is `blind_sight_m` (~20 m) for `blind_s` (~4 s);
  - it can still move and fire;
  - its team does not get its spotting.
  - The view dims the player's screen and shows a cracked-periscope overlay, and enemies vanish except within 20 m.
  - Bots blinded: same sight rule.
  - Diminishing return: no re-blind within `blind_immunity_s`.
- **Smoke area**: a circle that blocks line of sight through it (Vision). A tank inside sees and is seen only within
  `inside_sight_m`. It fades over time.
- **Ambushed**: the sight rule for enemies is reduced as above (Vision reads statuses).
- Statuses are sim state (`hash_into`), emit `status_applied` / `status_ended`, and are visible in the view.

## View

- **HUD**: Q/E icons with cooldown rings and lock levels; crew level and XP bar; the level-up pick panel (2-3
  cards: name, crew member, one line).
- Smoke clouds, the blinded overlay, an "ambush" shimmer on your own tank, and a brace icon.

## Sandbox (Phase 2)

In the duel start panel and pause menu:
- set the crew level and pick skills directly;
- enable the abilities.

Bots get their data builds. That lets David try every ability in a duel before the match loop exists.

## Tests

- **XP and levels**: XP thresholds, deterministic offers, the pick timeout.
- **Skills**: modifiers stack per rank and cap.
- **Abilities**: refused when locked or on cooldown.
- **Smoke**: blocks sight through it.
- **Blind**: applies only on front-face hits within the window; the sight drops and recovers; the immunity holds.
- **Ambush**: breaks on move or fire.
- **Determinism**: a duel with abilities, twice, gives identical results.

## As built

### Part 1: abilities, statuses, vision (roadmap 2.4)

Code: `sim/abilities/` (`abilities.gd` rules, `ability_mods.gd` derived modifiers, `ability_rules.gd` typed data, `status_state.gd`,
`smoke_area.gd`), `sim/crew/crew_state.gd`; hooks in `Movement`, `Gun`, `Shells`, `Vision`, `Match.step`. Data:
[`data/abilities.json`](../../data/abilities.json), [README](../../data/README.md#abilitiesjson-crewjson-aiabilitiesjson-aibuildsjson).
Numbers are first guesses; every number is in data. E comes from the **active configuration** (ADR 0026, 0028):
`TankDef.compose` reads `configurations[].abilities.E` of the configuration in the seat loadout (the stock one when it names none;
an implicit `stock` configuration carries the tank's top-level `abilities.E`), mapped through `legacy_ids` (`apcr_burst` -> `hvap`,
`demo_shot` -> `demolition_shot`) by `AbilityRules.e_for_config`; a configuration without an E gets none (the family's own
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
  tick T+D-1; the cooldown starts at use. Statuses never stack or refresh; death clears them (`status_ended death`), cooldowns
  keep running.
- **Effects** (`AbilityMods` from the statuses; strongest-of rules inside): Sprint (+25 % speed both ways, +40 % accel, no fire),
  Fighting Withdrawal (reverse x1.5 capped at the forward top speed, reverse accel x1.5; with Sprint the larger reverse mult),
  Brace (`partial` hits x0.75, `roundi`), Smoke Screen / Dischargers (a `SmokeArea` at the tank), Ambush (`arming` for `arm_s`,
  `active` for `duration_s`; breaks on hull move / turn (`moved`), firing (`fired`), damage (`damaged`); the first shot from
  active ambush has x0.8 dispersion), Repair Aura (strongest heal per tank, LOS blocked by high obstacles / wrecks / smoke, no
  overheal, `tank_healed` at most once a second), Observe (+25 m sight, ends on movement), Stabilizer / Moving Fire (movement
  dispersion x0.25, recovery time x0.75), Quick Lay (recovery time x0.5; total with crew Snap Lay floored at
  `recovery_mult_floor` 0.40), Steady Advance (movement dispersion x0.35 while |speed| <= 0.4 x forward top), the prepared shots
  Vision Port Shot / Precision Shot (cone x0.8 / x0.6) / HVAP (apcr ammo, 2 charges) / Demolition Shot (consumed, no effect on
  tanks). A prepared shot is consumed by the next shell fired (a miss too); `ShellState.prep` and `shot_fired.prep` record it.
  Movement dispersion takes the smallest of `TankDef.crew_moving_disp_mult`, Stabilizer and Steady Advance.
- **Blinded**: a Vision Port Shot shell that hits `front` (hull or turret) with `pen` / `partial` blinds the target (if it
  survives) for 3 s; not on side / rear / chip / ricochet; `status_resisted {reason active | immune}`; immunity 6 s from the end.
- **Vision**: range = `vision_m` + Observe, `min` with the blind range when the viewer is blinded, `min` with the ambush cap
  (60 m) when the target is in active ambush. A line touching a formed smoke circle is blocked unless both end points are in
  that cloud and within 6 m. `visible_enemies_for(state, viewer)` is the personal view (see architecture).
- **Not built**: `implemented: false` abilities (smoke_shell, rapid_construction, recovery_assist, secondary_gun) and skills
  (relay, signal_discipline). Crew: see Part 2.
- **Tests**: `tests/sim/test_abilities.gd`, `tests/sim/test_statuses_vision.gd`, `tests/unit/test_data_abilities.gd`.

### Part 2: crew XP, levels, picks, skills (roadmap 2.4)

Code: `sim/crew/crew.gd` (static rules), `crew_rules.gd` (typed `crew.json`, `MatchState.crew_rules`), `crew_state.gd`
(`tank.crew`, hashed: `level`, `xp`, `ranks`, `offers`, `offer_deadline_tick`, `pending_levels`, `damagers`); hooks in
`Shells._apply_hit` (damage / kill XP), `Match.step` (1b picks, 6b `Crew.step`), `TankDef.compose` / `apply_crew`
(skills -> def). Data: [`data/crew.json`](../../data/crew.json), all numbers first guesses.

- **XP** (only when `MatchSetup.crew_xp` is on): damage dealt = the HP actually removed (a clamped last hit pays only what was
  left) x `damage_per_100` / 100, fractional XP is kept as a float; kill = `kill` (also for a tank that died the same tick);
  assist = `assist` for every other enemy tank that damaged the victim within `assist_window_s` (inclusive) before the kill
  (the victim's `crew.damagers`, attacker id -> last damage tick, is hashed and cleared on death); no XP for hits on a teammate.
  `Crew.add_xp(state, tank, kind, events, scale)` is the one entry (`damage` / `kill` / `assist` / `wave_kill` / `depot_capture`):
  the wave and depot hooks exist, nothing calls them yet. Each award sends `crew_xp {tank, amount, reason, xp, level}`.
- **Levels**: `Crew.step` (6b, tanks in id order) raises the level while `xp >= xp_to_next[level-1]`, the rest carries over; at
  `max_level` the XP is dropped and no more is earned. The level (so the E unlock) rises at once; the offer follows.
- **Offers**: `offer_count` ids drawn without replacement from the sorted implemented skills below max rank, `randi_range` on
  the remaining list, from the match rng (a match with `crew_xp` off never draws). Event `crew_level_up {tank, level, offers}`
  when the offer opens (`level` = the level that earned it); empty `offers` when nothing is eligible (nothing opens). One open
  offer per tank; further level-ups queue in `pending_levels` and open one per step after the open one is resolved.
- **Picks**: `TankCommand.crew_pick` (step 1b, a dead tank's too) naming an offered skill: rank + 1, `crew_skill_picked {tank, skill,
  rank, timeout: false}`, offer closed, def composed again (`hp` and `max_hp` unchanged, the other tanks' defs untouched).
  Else `crew_pick_refused {tank, skill, reason}`, reasons `no_offer` / `not_offered`; the offer stays open. `pick_timeout_s` after the
  offer opened the first offered skill is taken at the crew step (`timeout: true`).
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
