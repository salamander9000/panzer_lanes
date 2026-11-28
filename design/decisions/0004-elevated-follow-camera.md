# 0004. Elevated follow camera, fixed north-up
- Status: Accepted
- Date: 2026-11-28
- Decided by: David + architect
- Area: game

## Context
Angling and flanking need you to see your hull, your flanks and where shots come from. Options: high RTS camera,
elevated follow camera, third person.

## Decision
- Elevated camera (~50-60 deg down) following the player's tank, fixed north-up, small look-ahead toward the
  cursor, small zoom range.
- Phase 1 tries a third-person camera once for comparison; only one camera ships (both would be unfair in PvP).

## Alternatives
- High RTS camera: best overview, tanks feel small. - Third person: best immersion, blind flanks, camera collisions.

## Consequences
- Map, ranges and fog are designed for this view. Combat geometry is 2D from the side, so viewing from above does
  not make shots hit roofs.
