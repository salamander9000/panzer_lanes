# 0066: Modular garage parts are joined by mesh contact; overwide mantlets are narrowed

- Status: Accepted
- Date: 2026-12-15
- Decided by: orchestrator (task `garage-seams`, on David's report of visible gaps)

## Context

The modular garage ([spec](../specs/modular_garage.md), [ADR 0065](0065-modular-visual-progression.md)) mounts each part at
another model's pivot. Meshes differ in how far they extend from their pivot, so guns floated in front of turrets (up to 16 cm on
compatible pairs, ~60 cm for some free-mix pairs) and big mantlets hung past small turrets (B383).

## Decision

- After mounting, the view layer measures actual triangle contact (`GarageFit`) and moves a part only when it does not touch:
  turrets drop onto the hull (never raised), guns slide back onto the turret / casemate face, each ending 1 cm inside.
- An overwide mantlet is fixed by narrowing only its side wings (piecewise x-compression beyond the barrel radius, floor 0.5) on a
  duplicated mesh. No part is ever scaled uniformly: tiny turrets on big hulls and long guns keep their size contrast.
- Data-driven tests check contact for every combination the view data allows, so new variants are covered without code changes.

## Alternatives

- Per-pair offsets in `data/view/garage_playground.json`: hand work for every new variant, owned by another team.
- Uniform scaling of the gun to fit the turret: breaks the intended size contrast.
- Generated adapter plates between gun and turret: new geometry and paint to design; sliding is enough.

## Consequences

Garage only (match models untouched). Narrowing floored at 0.5 can leave a small overhang on extreme pairs (B386).
