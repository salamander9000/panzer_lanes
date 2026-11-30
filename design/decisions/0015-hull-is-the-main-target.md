# 0015. The hull is the main target: per-shell hit height
- Status: Accepted (amended by 0020: hit height from the trajectory)
- Date: 2026-11-29
- Decided by: David (option "hull is the main target") + architect (rule details)
- Area: game

## Context
Shells flew flat at muzzle height, and a hit was a turret hit whenever the flight line crossed the turret box. The
turret always faces the shooter, so 72-97 % of frontal hits in the first duel batch were `turret_front`. Hull
angling, ricochets (2-7 % of hits) and flanking barely mattered ([first duel batch](../reviews/2026-11-28_first_duel_batch/README.md)).
Phase 1 must end with angling visibly mattering.

## Decision
- Every shell gets a **hit height** when fired; shells still fly flat in 2D, and the height decides only which part
  they hit.
- The aimed height is the **hull's centre of mass** of the intended target (`shells.aim_hull_frac` x hull height),
  where the intended target is the enemy tank at or nearest the aim point within `shells.aim_snap_m`. With no tank
  there, it is `shells.default_aim_height_m`.
- **Hull-down**: if the intended target's hull is covered from the shooter by a low obstacle (the
  [ADR 0014](0014-low-cover-and-shell-resolution.md) rule), the shooter aims at the turret centre instead. You aim
  at what you see.
- **Vertical spread**: hit height = aimed height + distance x tan(v). The angle `v` comes from the same dispersion
  cone as the horizontal spread (x `shells.vertical_dispersion_mult`) and is drawn from the match rng right after the
  horizontal one. So high shots, and turret hits, grow with range, movement and fast turret turns.
- **Which part is hit**:
  - At or below hull height: the hull, unless low cover blocks it (ADR 0014).
  - Above hull height and the line crosses the turret box, up to the turret top: the turret.
  - Otherwise the shell passes over the tank.
  - Casemates: everything up to the superstructure height is the hull.
- The player does not choose the part. Aiming at a tank means aiming at its hull.

## Alternatives
- Aim at a part under the cursor (World of Tanks style): more skill, more to learn; weak turrets get farmed and hull
  angling matters only against hull aimers.
- Keep the turret rule and balance through turret armour: angling stays minor.

## Consequences
- Hull angling and flanking become the core skill; the hull outline matters. A low wall makes a tank hull-down for
  real: only turret hits get through.
- New keys in `rules/sim.json` `shells`. Bots and the HUD keep using the sim's armour queries, which now weight hull
  vs turret by this rule.
- Balance targets for **same tier only** until Phase 2 progression (David, 2026-11-29: upgrades such as the M4's
  76 mm gun will change cross-tier fights, so 1v1 duels across tiers are not tuned now).

## Amendment (2026-11-30)
The "aim at the turret when the target is hull-down" rule is gone, because hull-down is removed ([ADR 0032](0032-readable-damage-curve-no-hull-down.md)).
