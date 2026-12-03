# 0021. Crew levels with skill picks; abilities per role and per tank; vision statuses
- Status: Accepted
- Date: 2026-11-30
- Decided by: David + architect
- Area: game

## Context
David: "you would level up and that would give your crew upgrades", "all tanks would have some abilities ... utilize
vision, like smoke screen or special ability to shoot vision port and the tank would be blind (can shoot, but cannot
see any enemy)". He chose "pick 1 of 2-3 each level" and "one ability per role + one per tank".

## Decision
- **Crew XP and levels**:
  - XP (separate from gold) comes from damage dealt, kills, assists, wave kills and depot captures.
  - At each level the player **picks 1 of 2-3 crew skills**: loader (reload), gunner (accuracy, aim time), driver
    (speed, turning), commander (sight range, spotting), radio operator (shares sight with the team, warnings).
  - The crew keeps its level and skills across tank purchases. Bots pick from data builds.
- **Abilities**, cooldown-based:
  - **Q = role ability**. Examples: medium smoke screen, TD ambush (camouflage while still), heavy brace (less
    damage from partials for a few seconds), light sprint, support repair aura.
  - **E = tank ability**, from the tank's history. Examples: the vision-port shot on tanks with good optics, smoke
    launchers (Nebelwurfgerät), APCR burst.
  - Both are unlocked by crew level (first guesses: Q at level 1, E at level 3).
- **Vision statuses** (sim rules, using [ADR 0016](0016-fair-view-vision-range.md) sight):
  - **Blinded**: the target's sight drops to `blind_sight_m` (~20 m) for a few seconds. It can still shoot and
    move, but sees no enemies beyond that range. Its team loses its spotting. The player's screen dims.
  - **Smoke**: smoke areas block line of sight for everyone, and shells fly through them.
- Shop items stay generic (repair kit, mines, later call-ins). Smoke moves from items to abilities.

## Alternatives
- Automatic crew bonuses: nothing to decide. Abilities bought as items: less tank identity.

## Consequences
- New sim pieces: XP and levels, skill modifiers on tank stats, an ability framework (`use_ability` command,
  cooldowns, status effects), smoke areas in Vision.
- The HUD gets Q/E with cooldowns, a level-up pick panel and the blinded overlay. Spec:
  [crew_abilities](../specs/crew_abilities.md).

## Amendment (2026-11-30, David)
Q stays shared per role. **E is per configuration** (from the E vocabulary in [ROSTER_PROPOSAL](../ROSTER_PROPOSAL.md)).
**Blinded is personal**: the blinded player can't see distant enemies even when teammates spot them, and its own
spotting contribution drops; teammates are unaffected. The Relay crew skill is to be redefined
([ADR 0026](0026-roster-families-configurations.md)).

## Status note (2026-12-03)
Brace changed: no longer "less damage from partials", it is now **+25 ricochet points on front hits for 4 s** (David; [ADR 0050](0050-progression-overhaul.md),
[progression_overhaul §7](../specs/progression_overhaul.md#7-abilities), as built: [Brace](../specs/progression_overhaul.md#brace)).
