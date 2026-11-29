# 0023. One armour set per tank (front, side, rear, roof)
- Status: Accepted
- Date: 2026-11-30
- Decided by: David + architect
- Area: game
- Amends: [ADR 0006](0006-armour-faces-damage-curve.md) (hull and turret armour), [0015](0015-hull-is-the-main-target.md)

## Context
Since the hull is the main target ([ADR 0015](0015-hull-is-the-main-target.md)), turret hits are rare: hull-down
targets ([0018](0018-hull-down-smaller-target.md)), high shots and arcs onto the roof ([0020](0020-ballistic-shells-heat.md)).
Separate turret armour is extra detail that players rarely see and agents must tune. David: "we have to count it
into the frontal / side armour, so we have a justification for that armour to be bigger or lesser than in real
life."

## Decision
- Each tank has **one armour set**: `front`, `side`, `rear` (each `{mm, slope_deg}`) and `roof_mm`.
- It applies to the hull and the turret alike. A turret hit uses the same face values, with the face chosen by the
  turret's own facing (a shot at the turret's side uses `side`, wherever the hull points).
- The value is a game blend of hull and turret: it may be higher or lower than the real hull plate
  ([ADR 0003](0003-numbers-in-data-history-then-fun.md) amendment). The real hull and turret values stay under
  `historical`.
- Armour kits ([ADR 0019](0019-progression-tiers-upgrades-caps.md)) add mm to `front` or `side` of the whole tank.
- Hit boxes stay separate (hull box, turret box): they decide where a shell can hit (hull-down, roof, passing
  over), not which numbers apply.

## Alternatives
- Keep hull and turret armour separate: more detail, more to tune, little visible difference since ADR 0015.

## Consequences
- Data migration: `armour.hull` / `armour.turret` become one `armour` block. The ballistics task (2.2) migrates the
  data, the validator, `Armour` and its tests together. The HUD outline shows one colour per face of the tank.
- One armour model for bots and HUD stays true; fewer numbers to balance.
