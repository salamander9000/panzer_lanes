# 0014. Low cover depth and same-tick shell resolution
- Status: Accepted; the low-cover part is superseded by [0032](0032-readable-damage-curve-no-hull-down.md) (low walls block movement only)
- Date: 2026-11-28
- Decided by: orchestrator (sim-core); David can overrule
- Area: sim

## Context
[tank_combat](../specs/tank_combat.md#shells-simcombatshellsgd) says shells fly flat at muzzle height and `low` obstacles block hull
shots but not turret shots, so a tank behind a low wall is hull-down. Taken literally, any low wall anywhere on the
shell's path would block every hull hit behind it, including the shooter's own wall: a hull-down tank could then
never hit an enemy hull. Also, with several shells landing in one tick, applying them one by one made outcomes depend
on shell id order (a lower id kills first, the next shell hits a fresh wreck).

## Decision
- A low obstacle never stops a shell by itself and never blocks a turret hit. It blocks a **hull** hit only if the
  shell's path left that low obstacle at most `rules/sim.json` `shells.low_cover_m` (first guess 12 m, inclusive)
  of travelled distance before the hull entry point. The shell then stops at the wall (`shell_expired`, reason
  `low_cover`). A tank close behind a wall is hull-down; a shooter firing over its own wall can still hit distant
  hulls.
- All shells of one tick are resolved against the state at the start of the shell phase; results are applied in
  shell id order, every hit counts (HP clamps at 0), kill credit goes to the shell that took HP to 0, and wrecks of
  tanks killed this tick appear after the shell phase.

## Consequences
- One more tunable number (`shells.low_cover_m`); David judges hull-down feel when he plays the duel arena.
- Mutual and multi-tank kills are order-independent; needed for waves and call-ins later.

## Amendment (2026-11-29, orchestrator duel-bot)
Hull vs turret was decided per tick segment: a segment that ended between the hull front and the turret face (a 200
m/s shell moves 6.7 m per tick) counted as a hull hit although the flight line continues into the turret, so ~a quarter
of frontal shots (all of them against a stationary target, where the phase repeats) depended on the tick phase. Now,
when a segment enters a hull box, the turret box is also tested along the continued flight line (one hull diagonal,
clamped to the remaining max range); a crossing makes it a turret hit, never low-cover blocked. Ordering among
targets still uses the hull entry. This is the rule the spec intended ("shells fly flat at muzzle height").
Consequence: frontal shots that cross the turret width are turret hits, so hull angling rarely matters in the
duel (see [first duel batch](../reviews/2026-11-28_first_duel_batch/README.md)); open for the architect.
