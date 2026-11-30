# 0018. Hull-down means a smaller target, not stronger armour
- Status: Superseded by [0032](0032-readable-damage-curve-no-hull-down.md) (hull-down removed, David 2026-11-30)
- Date: 2026-11-30
- Decided by: David (option "smaller target", no armour memorising) + architect
- Area: game

## Context
Under [ADR 0015](0015-hull-is-the-main-target.md), a tank close behind a low wall can only be hit in the turret. But
the turret front is often no stronger than an angled hull, so going hull-down gained little or even cost the tank
(first hull-target batch, P7). David did not want a fix that makes players memorise armour values per tank.

## Decision
- A hull-down tank is a **smaller target**. Shots at it get extra vertical spread, from rules/sim.json
  `shells.hull_down_vertical_mult` (first guess about 2x). More shells fly over the turret or hit the wall, more so
  at range and while the shooter moves or turns its turret. A shell below the turret's bottom edge is stopped by the
  wall (ADR 0014); a shell above the turret top flies over.
- The rule is the same for every tank; no armour numbers change.
- The view marks a hull-down target with a small "HULL-DOWN" tag in the reticle or over the target, so it is always
  visible why shots miss.
- Bots know it too: they prefer hull-down spots when reloading or damaged, and they close in or flank a hull-down
  enemy instead of trading at range.

## Alternatives
- Stronger turret fronts in data: tank-specific and something players must learn.
- Less damage on every turret hit: simple but arbitrary.

## Consequences
- Hull-down is worth seeking, and angling stays the open-ground skill. One new tunable key. Batches report the hit
  rate against hull-down targets.
