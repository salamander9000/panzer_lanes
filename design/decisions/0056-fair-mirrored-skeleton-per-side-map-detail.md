# 0056. Maps: a fair mirrored skeleton, per-side detail allowed

- Status: Accepted
- Date: 2026-12-03
- Decided by: orchestrator (from David's "make it a little bit asymmetrical", [ADR 0055](0055-heal-point-behind-hq-kick-from-tanks-lanes-rework.md) amendments)
- Area: tools / game
- Amends: [ADR 0031](0031-map-terrain-objectives-schema.md) ("maps are generated point-symmetric")

## Context
Under ADR 0031 every map is generated point-symmetric: `tools/maps/gen_maps.py` authors the west half and mirrors it.
For the parallel-lanes rework David asked for a map that is "a little bit asymmetrical", inspired by Battleships,
while both teams must still get the same game. `lanes_03` (option A of the [proposal](../proposals/map_lanes_rework.md))
is the first map built this way.

## Decision
- A generated map has a **mirrored skeleton** that stays point-symmetric:
  - the wave lanes;
  - the HQs, spawns and start places;
  - the heal points;
  - the HQ AT bunkers;
  - the depots with their buildings and pillboxes;
  - the approach cover before each depot.
- **Per-side detail** may differ between the halves: the inner area, where the side routes run, their openings, and
  the dressing. In the generator these items go in a `with b.asym():` block; only their ids are taken out of the
  point-symmetry check. Every other check still applies to them.
- The generator runs a **fairness check** that fails the build when the two teams differ by more than 10 % in any of:
  - drive distances spawn -> depots -> centre;
  - distance to the heal point;
  - lane-to-lane crossing times (best and mean);
  - openings per lane;
  - high cover at the depots;
  - the nearest enemy-reachable point to the heal point.
- A GUT test keeps the skeleton symmetric and the drive distances fair on the live data.
- Maps without asymmetric items (lanes_01, lanes_02, front_01, skirmish_01) stay exactly as they are.

## Alternatives
- Fully point-symmetric maps: fair by construction, but they read as a mirrored diagram, which David does not want.
- Free asymmetry with balance batches as the only fairness check: slower to iterate, and bot batches are too noisy to
  catch a 10 % route difference.

## Consequences
- Map builders have two lists: the skeleton (mirrored) and the per-side detail (authored for both halves).
- Fairness is a set of measured numbers in the generator output, not a guarantee of equal play. The bot batches and
  David's play remain the judge.
