# 0020. Ballistic shells for every gun; arcing HEAT guns; roof hits
- Status: Accepted
- Date: 2026-11-30
- Decided by: David ("physics decides") + architect
- Area: game
- Amends: [ADR 0015](0015-hull-is-the-main-target.md) (hit height now comes from the trajectory); keeps ADR 0016 and
  ADR 0018

## Context
David wants slow, low-velocity guns (the Pz IV's 7.5 cm L/24 with HEAT) that "shoot in an arc so you can shoot
behind obstacles", and fast guns that fly flat. Shells used to fly flat with a per-shell hit height.

## Decision
- **Trajectory**: every shell follows a ballistic arc from the muzzle with gravity (`rules/sim.json`,
  first guess 9.81 m/s², possibly scaled for the arcade scale; built: 20 m/s² plus a per-gun `gravity_mult`, [ADR 0027](0027-arc-gravity-per-gun.md)). The gun elevates to the low-arc solution that passes
  through the **aim point** at the aimed height. The aimed height follows ADR 0015: the hull's centre of mass of the
  intended target, or its turret when it is hull-down. Fast guns barely drop, so for them nothing changes in feel.
- **Dispersion**: horizontal spread as before. The vertical spread is an elevation error (ADR 0015's vertical
  spread, ADR 0018's hull-down multiplier).
- **Obstacle heights**: obstacles get numeric heights (map `height_m`, defaults per `low` / `high` class). A shell
  hits whatever its path enters first in 3D (2.5D: footprint plus height). A shell that clears a wall or a house
  flies on.
- **Which part is hit**: from the shell's height and direction where it enters the tank's boxes:
  - **Side faces** (front, side, rear): as now, with the horizontal angle and the plate slope.
  - **Roof**: when the shell comes down through the top of the hull or turret box. Roof armour (`roof_mm`) with the
    impact angle from the roof's normal. So a steep arc can hit a hull-down tank in the roof.
- **HEAT ammo**: penetration does not change with distance (`pen_mm` flat), damage per gun data. HEAT keeps the
  ricochet rule, with its own threshold in data if needed.
- **Aiming**:
  - The player aims at the ground point under the cursor, as now. A tank under the cursor snaps the aim height as in
    ADR 0015.
  - The reticle shows the predicted **landing point** and, for arcing guns, a thin **arc preview**. These come from a
    pure sim helper, so the view and bots share one ballistic model.
  - Firing at a point you can't see is allowed (blind fire). Bots fire only at targets their team sees.
- **Range**: `max_range_m` stays the cap. Arcing guns may reach it only at high elevation (`max_elevation_deg` per
  gun).

## Alternatives
- Only over low cover (David chose physics).
- Keep flat shells plus a separate mortar mechanic: two models instead of one.

## Consequences
- Bigger sim change: shell height paths, 3D-ish entry tests, roof faces, numeric map heights.
- The hull-down counter is natural (lob onto the roof); houses can be shot over with team spotting, which rewards
  teamwork.
- Batches report roof hits and over-obstacle hits.

## Amendment (2026-11-30, David): howitzers fire HE
The 105 mm howitzers (Sherman, Pz IV game fit) fire **HE**, not HEAT: high damage, low penetration. On a non-pen the HE
still deals damage, reduced by the armour of the face hit (`rules/armour.json` HE keys). Their big pen HEAT rounds
are removed. The short 75 (L/24) keeps HEAT.

## Amendment (2026-11-30, later)
HE rounds always do damage, with a floor of 30 %; they never ricochet and never chip ([ADR 0032](0032-readable-damage-curve-no-hull-down.md)).
