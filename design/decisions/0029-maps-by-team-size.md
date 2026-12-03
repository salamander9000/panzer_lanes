# 0029. Maps by team size: lanes_01 (5v5) and front_01 (8v8-10v10)
- Status: Accepted (first step; layouts will change after play)
- Date: 2026-11-30
- Decided by: David ("take the recommendations") + architect
- Area: game

## Context
David found the first two-route map fine for 5v5 but too small for 10v10: "it needs more lanes and more things to
do". Two proposals with schematics: [map_lanes_01](../proposals/map_lanes_01.md) and [map_sizes](../proposals/map_sizes.md).

## Decision
- **Separate maps by team size.**
  - **`lanes_01`** (600 x 300 m, 5v5): a main lane through a village and an S-shaped field route crossing at mid,
    two depots, HQs with AT bunkers.
  - **`front_01`** (900 x 600 m, 8v8-10v10): three lanes (north road, centre bridge, south hedgerow), a river with a
    bridge and two fords, and six lane depots.
- **Extra objectives first** (front_01): neutral pairs of
  - **supply dumps**: gold while held;
  - **repair yards**: heal, no respawn or shop;
  - **observation posts**: local team spotting, blocked by cover, no map-wide vision.
- **No forward respawn** at first.
- **HQ** can be attacked from any direction once one of its side's depots is lost (replaces the per-lane
  `hq_needs_depot` idea).
- Point-symmetric layouts. Shorten the approaches if travel drags (first guess: HQ to centre ~36 s on front_01).
- Not yet: neutral AT gun nests ("jungle camps") and repairable bridges. They are ideas for later.

## Consequences
- Phase 3 builds `lanes_01` first (3.1); `front_01` follows once the match loop works. The sim needs neutral
  capturable objectives (supply, repair, observation) and multi-lane waves.

## Amendment (2026-11-30, David): terrain for flanking
Maps need **cliffs, canyons, ridges**: impassable or sight-blocking terrain that lets tanks move unseen under the fog of
war and creates real flanking routes. Needs terrain in the sim (impassable / sight-blocking areas, maybe heights);
shaped with the Phase 3 map work.

## Amendment (2026-12-01, David): parallel lanes, lanes_02
David asked for **parallel lanes** like the Warcraft III mod *Battleships* (two lanes fought up and down, separated by
land) instead of lanes_01's road and S-field that cross at mid. New map **`lanes_02`** (600 x 300 m, 5v5, greybox,
`tools/maps/gen_maps.py` `build_lanes_02`): both lanes fork out of each HQ (a short diagonal, then straight along
z = -75 / +75) and meet only at the HQs; a 60 m **cliff ridge** (x -200..200, blocks movement and sight) separates
them, with **two 20 m gaps at x ≈ ±80** to switch lanes and gank; **one depot per lane per half** (x = ±130, four in
all, each with its pillbox), so super waves run per lane; one HQ AT bunker at each lane mouth of the fork. It is the
**Mode Match default** (first match map in the start panel list); `lanes_01` stays selectable and remains the map of
the tests, baselines and `tools/batch.sh match` default; `front_01` is unchanged until David has played lanes_02.
David chose 2 lanes (not 3), cliffs with gaps (not closed, not forest) and a new map (not replacing lanes_01). Bots
don't use the gaps yet (a later task). Pending David's play: [APPROVALS](../APPROVALS.md) (A30).

**Follow-up (2026-12-02, David):** "Inside island is not just one big cliff, there is basically another route, where
you can 'hide'." The solid ridge is replaced by **two 15 m cliff walls** (one along each lane, x -175..175) with a
**hidden inner route** ~40 m wide between them: not a wave lane (not in `lanes`, waves never use it), a slight S bend
(centre z +8 west, -8 east), a 60 m clearing at the centre with low cover and a ruined barn. Openings: 20 m in both
walls at x = ±80 (lane <-> route) and a 20 m throat at each HQ end (x = ±175), between the forks, so each team slips
in from home and the enemy can sneak up to your base. The walls end at ±175 rather than ±200 so the bots' assault
stand points round the HQ bunkers stay in open ground. No objective in the route yet (idea: a neutral supply dump,
[IDEAS](../IDEAS.md)).

## Amendment (2026-12-03, David): parallel lanes are the default again
"I want parallel lanes as default map now." `lanes_02` is the Mode Match default map again (ADR 0045 had moved the
3v3 test to `lanes_01`); `lanes_01` stays selectable. Balance and pacing batches run on the map David plays.
