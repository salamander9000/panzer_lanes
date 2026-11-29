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

(filled in by the implementing orchestrator)
